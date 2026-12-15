import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../patients/domain/patient_models.dart' show relationTypeLabels;
import '../../../../ui/design_system/design_system.dart';
import '../../../patients/infrastructure/patients_repository.dart';
import '../../../patients/presentation/components/represented_widgets.dart';
import '../../../payments/presentation/components/payment_widgets.dart'
    show startAppointmentPayment;
import '../../../telemedicine/infrastructure/telemedicine_repository.dart';
import '../../../telemedicine/presentation/components/video_room_widgets.dart'
    show isJoinableVideo, joinVideoRoom;
import '../../domain/scheduling_models.dart';
import '../../infrastructure/scheduling_repository.dart';
import '../components/appointment_widgets.dart';

enum _Tab { upcoming, past }

/// Una cita con de quién es y qué se puede hacer con ella.
class _Entry {
  const _Entry(this.appointment, {this.patientId, this.patientName, this.canManage = true});

  final Appointment appointment;
  final String? patientId;
  final String? patientName;
  final bool canManage;
}

/// Citas del paciente y de quienes representa (HU-025..HU-027, HU-030..HU-032).
///
/// Cada cita con su fecha en bloque y una sola acción, la que toca (pagar o entrar a la
/// sala); lo demás en el detalle: subpantalla en el teléfono, panel a la derecha en la
/// ventana ancha. El tutor ve las de cada representado con `viewAppointments` y las
/// gestiona con `manageAppointments`.
class MyAppointmentsPage extends StatefulWidget {
  const MyAppointmentsPage({super.key, this.now});

  final DateTime? now;

  @override
  State<MyAppointmentsPage> createState() => _MyAppointmentsPageState();
}

class _MyAppointmentsPageState extends State<MyAppointmentsPage> {
  final _repo = serviceLocator<SchedulingRepository>();
  _Tab _tab = _Tab.upcoming;
  bool _loading = true;
  AppResult<SubjectAppointments>? _own;
  List<RepresentedAppointments> _groups = const [];
  String? _groupsError;
  Map<String, String> _prices = const {};
  String? _selected;

  bool _loadingPast = false;
  List<Appointment> _ownPast = const [];
  Map<String, List<Appointment>> _groupsPast = const {};

  DateTime get _now => widget.now ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final (own, groups) = await (_repo.subjectAppointments(), _repo.guardianAgenda()).wait;
    if (!mounted) return;
    setState(() {
      _loading = false;
      _own = own;
      switch (groups) {
        case Success(value: final g):
          _groups = g;
          _groupsError = null;
        case FailureResult(failure: final f):
          _groups = const [];
          _groupsError = f.message;
      }
      final entries = _upcoming;
      if (!entries.any((e) => e.appointment.appointmentId == _selected)) {
        _selected = entries.firstOrNull?.appointment.appointmentId;
      }
    });
    final unpaid = [
      for (final e in _upcoming)
        if (e.appointment.status == 'PENDING_PAYMENT') (e.appointment, e.patientId),
    ];
    if (unpaid.isEmpty) return;
    final prices = await loadServicePrices(unpaid);
    if (mounted) setState(() => _prices = prices);
  }

  Future<void> _loadPast() async {
    setState(() => _loadingPast = true);
    final own = await _repo.subjectAppointments(past: true);
    final groups = await Future.wait([
      for (final g in _groups) _repo.subjectAppointments(patientId: g.patientId, past: true),
    ]);
    if (!mounted) return;
    setState(() {
      _loadingPast = false;
      _ownPast = switch (own) {
        Success(value: final p) => p.appointments,
        FailureResult() => const [],
      };
      _groupsPast = {
        for (final (i, g) in _groups.indexed)
          g.patientId: switch (groups[i]) {
            Success(value: final p) => p.appointments,
            FailureResult() => const <Appointment>[],
          },
      };
    });
  }

  SubjectAppointments? get _ownPage => switch (_own) {
    Success(value: final p) => p,
    _ => null,
  };

  List<_Entry> get _upcoming => _sorted([
    for (final a in _ownPage?.appointments ?? const <Appointment>[]) _Entry(a),
    for (final g in _groups)
      for (final a in g.appointments)
        _Entry(a, patientId: g.patientId, patientName: g.patientName, canManage: g.canManage),
  ]);

  /// Por fecha y hora; el historial, de la más reciente a la más vieja.
  static List<_Entry> _sorted(List<_Entry> entries, {bool newestFirst = false}) {
    String key(_Entry e) => '${e.appointment.date} ${e.appointment.time}';
    return entries
      ..sort((a, b) => newestFirst ? key(b).compareTo(key(a)) : key(a).compareTo(key(b)));
  }

  /// «Para Ana» sólo cuando la lista mezcla personas.
  String? _forName(_Entry e) {
    if (_groups.isEmpty) return null;
    final name = e.patientName;
    if (e.patientId == null) return 'ti';
    return name == null || name.isEmpty ? 'tu representado' : firstNameOf(name);
  }

  bool get _canBook =>
      (_ownPage?.organizations.isNotEmpty ?? false) || _groups.any((g) => g.canManage);

  Future<void> _book({String? patientId}) async {
    var who = patientId;
    if (who == null && _groups.isNotEmpty) {
      final picked = await _pickWho();
      if (picked == null || !mounted) return;
      who = picked.id;
    }
    await context.push(
      Uri(path: '/citas/agendar', queryParameters: who == null ? null : {'para': who}).toString(),
    );
    if (mounted) await _load();
  }

  /// «¿Para quién es la cita?»: quien no se puede agendar sale apagado y dice por qué.
  Future<({String? id})?> _pickWho() async {
    final own = _ownPage?.organizations.isNotEmpty ?? false;
    final relations = switch (await serviceLocator<PatientsRepository>().represented()) {
      Success(value: final list) => {
        for (final g in list) g.patientId: relationTypeLabels[g.relationType] ?? '',
      },
      FailureResult() => const <String, String>{},
    };
    if (!mounted) return null;
    final people = <PersonChoice>[
      if (own) (id: null, name: 'Para mí', detail: 'Tu propia cita', reason: null),
      for (final g in _groups)
        (
          id: g.patientId,
          name: g.patientName.isNotEmpty ? g.patientName : 'Representado',
          detail: relations[g.patientId] ?? '',
          reason: g.canManage ? null : 'Sólo puedes ver sus citas',
        ),
    ];
    final open = people.where((p) => p.reason == null).toList();
    if (open.length == 1 && open.length == people.length) return (id: open.first.id);
    return pickPerson(
      context,
      title: '¿Para quién es la cita?',
      people: people,
      footnote: people.any((p) => p.reason != null)
          ? 'Para agendarle a alguien más, pide a su clínica el permiso de gestionar sus citas.'
          : null,
    );
  }

  SubjectAppointmentArgs _args(_Entry e) => SubjectAppointmentArgs(
    appointment: e.appointment,
    patientId: e.patientId,
    patientName: e.patientName,
    canManage: e.canManage,
    price: _prices[e.appointment.appointmentId],
  );

  Future<void> _open(_Entry e, {required bool inPanel}) async {
    if (inPanel) {
      setState(() => _selected = e.appointment.appointmentId);
      return;
    }
    await context.push(
      subjectAppointmentPath(e.appointment.appointmentId, patientId: e.patientId),
      extra: _args(e),
    );
    if (mounted) {
      await _load();
      if (mounted && _tab == _Tab.past) await _loadPast();
    }
  }

  /// La acción que toca en la lista: pagar o, el mismo día, entrar a la sala.
  Widget? _action(_Entry e) {
    final a = e.appointment;
    if (!e.canManage) return null;
    if (a.status == 'PENDING_PAYMENT') {
      return UiButton(
        label: payLabel(_prices[a.appointmentId]),
        icon: Icons.credit_card_rounded,
        size: UiButtonSize.sm,
        onPressed: () => startAppointmentPayment(context, a, patientId: e.patientId),
      );
    }
    final day = DateTime.tryParse(a.date);
    if (isJoinableVideo(a) && day != null && DateUtils.isSameDay(day, _now)) {
      return UiButton(
        label: 'Entrar a la sala',
        icon: Icons.videocam_outlined,
        variant: UiButtonVariant.primary,
        size: UiButtonSize.sm,
        onPressed: () => joinVideoRoom(
          context,
          serviceLocator<TelemedicineRepository>().joinAsSubject(
            a.appointmentId,
            patientId: e.patientId,
          ),
        ),
      );
    }
    return null;
  }

  Widget _list(List<_Entry> entries, {required bool panel, bool actions = true}) {
    final orgs = {
      for (final e in [..._upcoming, for (final a in _ownPast) _Entry(a)])
        e.appointment.organizationId,
    };
    final c = context.ui.colors;
    return UiCard(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, e) in entries.indexed) ...[
            if (i > 0) Container(height: 1, color: uiSubtleBorder(c)),
            AppointmentRow(
              appointment: e.appointment,
              forOther: e.patientId != null,
              forName: _forName(e),
              showOrganization: orgs.length > 1,
              selected: panel && e.appointment.appointmentId == _selected,
              action: actions ? _action(e) : null,
              onTap: () => _open(e, inPanel: panel),
            ),
          ],
        ],
      ),
    );
  }

  Widget _gap(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, child) in children.indexed) ...[if (i > 0) const SizedBox(height: 24), child],
    ],
  );

  Widget _ownEmpty(SubjectAppointments own) {
    if (own.organizations.isEmpty) {
      return UiCard(
        child: UiEmptyState(
          icon: Icons.apartment_rounded,
          title: 'Aún no te atiende ninguna clínica',
          body: 'Busca tu clínica y pide que te den de alta para poder agendar.',
          action: UiButton(
            label: 'Buscar clínica',
            icon: Icons.travel_explore_rounded,
            variant: UiButtonVariant.soft,
            size: UiButtonSize.sm,
            onPressed: () => context.go('/directorio'),
          ),
        ),
      );
    }
    final org = own.organizations.length == 1 ? own.organizations.first.$2 : '';
    return UiCard(
      child: UiEmptyState(
        icon: Icons.event_outlined,
        title: 'No tienes citas próximas',
        body: org.isEmpty
            ? 'Agenda con tu médico cuando lo necesites.'
            : 'Agenda con tu médico en $org.',
        action: UiButton(
          label: 'Agendar cita',
          icon: Icons.edit_calendar_outlined,
          variant: UiButtonVariant.soft,
          size: UiButtonSize.sm,
          onPressed: _book,
        ),
      ),
    );
  }

  /// Quienes pueden ver sus citas pero no tienen próximas: una línea, no un bloque cada uno.
  Widget? _withoutAppointments() {
    final names = [
      for (final g in _groups)
        if (g.appointments.isEmpty) g.patientName.isNotEmpty ? g.patientName : 'Representado',
    ];
    if (names.isEmpty) return null;
    final ui = context.ui;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(Icons.event_outlined, size: 16, color: ui.colors.textSecondary),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(withoutAppointmentsText(names), style: ui.text.meta)),
      ],
    );
  }

  Widget _upcomingBody({required bool panel}) {
    final own = _ownPage;
    final entries = _upcoming;
    if (own == null && _groups.isEmpty) {
      final f = switch (_own) {
        FailureResult(failure: final f) => f.message,
        _ => null,
      };
      return UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar tus citas',
        body: _groupsError ?? f,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.text,
          size: UiButtonSize.sm,
          onPressed: _load,
        ),
      );
    }
    final without = _withoutAppointments();
    final Widget main;
    if (entries.isNotEmpty) {
      main = _list(entries, panel: panel);
    } else if (own != null) {
      main = _ownEmpty(own);
    } else {
      main = UiCard(
        child: UiEmptyState(
          icon: Icons.event_outlined,
          title: 'Nadie tiene citas próximas',
          body: _canBook
              ? 'Agenda para quien puedas, o pídeselo a su clínica.'
              : 'Cuando su clínica les agende una cita, la verás aquí.',
          action: _canBook
              ? UiButton(
                  label: 'Agendar cita',
                  icon: Icons.edit_calendar_outlined,
                  variant: UiButtonVariant.soft,
                  size: UiButtonSize.sm,
                  onPressed: _book,
                )
              : null,
        ),
      );
      return main;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        main,
        if (without != null) ...[const SizedBox(height: 12), without],
      ],
    );
  }

  Widget _pastBody() {
    if (_loadingPast) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final sections = <Widget>[];
    final byMonth = <String, List<_Entry>>{};
    final past = _sorted([
      for (final a in _ownPast) _Entry(a),
      for (final g in _groups)
        for (final a in _groupsPast[g.patientId] ?? const <Appointment>[])
          _Entry(a, patientId: g.patientId, patientName: g.patientName, canManage: g.canManage),
    ], newestFirst: true);
    for (final e in past) {
      final d = DateTime.tryParse(e.appointment.date);
      byMonth.putIfAbsent(d == null ? 'Antes' : monthTitle(d), () => []).add(e);
    }
    for (final MapEntry(key: month, value: entries) in byMonth.entries) {
      sections.add(
        UiSection(title: month, bare: true, child: _list(entries, panel: false, actions: false)),
      );
    }
    if (sections.isEmpty) {
      return const UiCard(
        child: UiEmptyState(
          icon: Icons.history_rounded,
          title: 'Sin citas pasadas',
          body: 'Aquí verás las citas atendidas, canceladas o a las que no se asistió.',
        ),
      );
    }
    return _gap(sections);
  }

  Widget _panel() {
    final entry = _upcoming.where((e) => e.appointment.appointmentId == _selected).firstOrNull;
    if (entry == null) return const SizedBox.shrink();
    return UiCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppointmentHeading(appointment: entry.appointment, forName: entry.patientName),
          const SizedBox(height: 20),
          SubjectAppointmentDetail(
            key: ValueKey(entry.appointment.appointmentId),
            args: _args(entry),
            now: widget.now,
            onChanged: (_) => _load(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final count = _upcoming.length;
    final Widget body;
    if (_loading) {
      body = const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_tab == _Tab.past) {
      body = ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: _pastBody());
    } else if (wide && count > 0) {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _upcomingBody(panel: true)),
          const SizedBox(width: 32),
          Expanded(child: _panel()),
        ],
      );
    } else {
      body = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wide ? 760 : double.infinity),
        child: _upcomingBody(panel: false),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _tab == _Tab.past ? _loadPast() : _load(),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          UiScreenHeader(
            title: 'Citas',
            subtitle: _groups.isEmpty
                ? 'Tus citas en cada clínica.'
                : _ownPage == null
                ? 'De quienes representas.'
                : 'Las tuyas y las de quienes representas.',
            titleSize: wide ? 28 : 24,
            actions: [
              if (_canBook)
                UiButton(
                  label: 'Agendar',
                  icon: Icons.edit_calendar_outlined,
                  size: wide ? UiButtonSize.md : UiButtonSize.sm,
                  onPressed: _book,
                ),
            ],
          ),
          UiTabs<_Tab>(
            tabs: [
              UiTabItem(id: _Tab.upcoming, label: 'Próximas', count: count == 0 ? null : count),
              const UiTabItem(id: _Tab.past, label: 'Historial'),
            ],
            active: _tab,
            onChanged: (t) {
              setState(() => _tab = t);
              if (t == _Tab.past) _loadPast();
            },
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 18, pad, 0),
            child: Align(alignment: Alignment.topLeft, child: body),
          ),
        ],
      ),
    );
  }
}
