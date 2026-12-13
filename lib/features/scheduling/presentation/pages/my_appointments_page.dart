import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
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

  List<_Entry> get _upcoming => [
    for (final a in _ownPage?.appointments ?? const <Appointment>[]) _Entry(a),
    for (final g in _groups)
      for (final a in g.appointments)
        _Entry(a, patientId: g.patientId, patientName: g.patientName, canManage: g.canManage),
  ];

  bool get _canBook =>
      (_ownPage?.organizations.isNotEmpty ?? false) || _groups.any((g) => g.canManage);

  Future<void> _book({String? patientId}) async {
    await context.push(
      Uri(
        path: '/citas/agendar',
        queryParameters: patientId == null ? null : {'para': patientId},
      ).toString(),
    );
    if (mounted) await _load();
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

  Widget _upcomingBody({required bool panel}) {
    final ui = context.ui;
    final own = _ownPage;
    final sections = <Widget>[];
    if (own != null) {
      final mine = [for (final a in own.appointments) _Entry(a)];
      final content = mine.isEmpty ? _ownEmpty(own) : _list(mine, panel: panel);
      sections.add(
        _groups.isEmpty ? content : UiSection(title: 'Tuyas', bare: true, child: content),
      );
    } else if (_groups.isEmpty) {
      final f = switch (_own) {
        FailureResult(failure: final f) => f.message,
        _ => null,
      };
      sections.add(
        UiNotice(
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
        ),
      );
    }
    for (final g in _groups) {
      final entries = [
        for (final a in g.appointments)
          _Entry(a, patientId: g.patientId, patientName: g.patientName, canManage: g.canManage),
      ];
      sections.add(
        UiSection(
          title: g.patientName.isNotEmpty ? g.patientName : 'Representado',
          bare: true,
          action: g.canManage
              ? UiButton(
                  label: 'Agendar',
                  icon: Icons.edit_calendar_outlined,
                  variant: UiButtonVariant.text,
                  size: UiButtonSize.sm,
                  onPressed: () => _book(patientId: g.patientId),
                )
              : null,
          child: entries.isEmpty
              ? UiCard(
                  padding: const EdgeInsets.all(16),
                  child: Text('Sin citas próximas.', style: ui.text.support),
                )
              : _list(entries, panel: panel),
        ),
      );
    }
    return _gap(sections);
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
    for (final a in _ownPast) {
      final d = DateTime.tryParse(a.date);
      byMonth.putIfAbsent(d == null ? 'Antes' : monthTitle(d), () => []).add(_Entry(a));
    }
    for (final MapEntry(key: month, value: entries) in byMonth.entries) {
      sections.add(
        UiSection(title: month, bare: true, child: _list(entries, panel: false, actions: false)),
      );
    }
    for (final g in _groups) {
      final past = _groupsPast[g.patientId] ?? const [];
      if (past.isEmpty) continue;
      sections.add(
        UiSection(
          title: g.patientName.isNotEmpty ? g.patientName : 'Representado',
          bare: true,
          child: _list(
            [
              for (final a in past)
                _Entry(
                  a,
                  patientId: g.patientId,
                  patientName: g.patientName,
                  canManage: g.canManage,
                ),
            ],
            panel: false,
            actions: false,
          ),
        ),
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
