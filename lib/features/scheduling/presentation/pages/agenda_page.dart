import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/infrastructure/patients_repository.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../../telemedicine/infrastructure/telemedicine_repository.dart';
import '../../../telemedicine/presentation/components/video_room_widgets.dart'
    show VideoLinkAgendaTag, isJoinableVideo, joinVideoRoom;
import '../../domain/scheduling_models.dart';
import '../../infrastructure/scheduling_repository.dart';
import '../components/appointment_detail.dart';
import '../components/availability_sheets.dart'
    show diasPlural, fechaEnFrase, fechaLarga, mesAnio, nombreZona;
import '../components/scheduling_widgets.dart';

/// Quién soy en la organización activa, para la agenda (§9.14).
class StaffScope {
  const StaffScope({
    required this.userId,
    required this.isDoctor,
    required this.manages,
    required this.isAdmin,
  });

  final String userId;
  final bool isDoctor;
  final bool manages;
  final bool isAdmin;

  bool get hasAgenda => isDoctor || manages;

  AppointmentPermissions permissionsFor(Appointment a) =>
      AppointmentPermissions(manages: manages, isOwnDoctor: isDoctor && a.doctorUserId == userId);

  static StaffScope? of(BuildContext context, String org) {
    final auth = context.read<AuthCubit>().state;
    if (auth is! Authenticated) return null;
    final m = auth.profile.memberships
        .where((m) => m.organizationId == org && m.status == 'ACTIVE')
        .firstOrNull;
    if (m == null) return null;
    final caps = m.effectiveCapabilities;
    return StaffScope(
      userId: auth.profile.id,
      isDoctor: m.operationalRole == 'DOCTOR',
      manages: caps.contains(SchedulingCaps.manage),
      isAdmin: caps.contains(SchedulingCaps.orgAdmin),
    );
  }
}

/// Busca pacientes de la organización por nombre, para agendar.
PatientFinder patientFinder(String org) => (query) async {
  final result = await serviceLocator<PatientsRepository>().list(org, query: query);
  return switch (result) {
    Success(value: final page) => [for (final p in page.items) (p.patientId, p.fullName)],
    FailureResult() => const <(String, String)>[],
  };
};

/// Lo que viaja a la subpantalla de la cita; sin esto (enlace directo) se pide al servidor.
class AppointmentRouteArgs {
  const AppointmentRouteArgs({required this.appointment, this.catalog, this.backLabel, this.now});

  final Appointment appointment;
  final SchedulingCatalog? catalog;
  final String? backLabel;

  /// Para pruebas: la hora «actual».
  final DateTime Function()? now;
}

/// Abre la cita en su subpantalla. Devuelve true si cambió algo.
Future<bool> openAppointment(
  BuildContext context, {
  required String org,
  required Appointment appointment,
  required StaffScope scope,
  required SchedulingCatalog? catalog,
  String backLabel = 'Agenda',
  DateTime Function()? now,
}) async {
  final changed = await context.push<bool>(
    '/agenda/cita/${appointment.appointmentId}',
    extra: AppointmentRouteArgs(
      appointment: appointment,
      catalog: catalog,
      backLabel: backLabel,
      now: now,
    ),
  );
  return changed ?? false;
}

/// Pendientes de atender: lo que cuenta el encabezado y los puntos de la semana.
const _openStatuses = {'PENDING_PAYMENT', 'SCHEDULED', 'CONFIRMED', 'IN_ROOM'};

/// Ya pasó: se atenúa en la lista.
const _doneStatuses = {'ATTENDED', 'NO_SHOW', 'CANCELLED'};

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime _monday(DateTime d) => _dateOnly(d).subtract(Duration(days: d.weekday - 1));

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// «09:00 – 14:00 · 15:00 – 19:00».
String _windowsText(List<(String, String)> windows) =>
    windows.map((w) => '${w.$1} – ${w.$2}').join(' · ');

/// Agenda de un médico (HU-029, HU-033): la semana en una tira, el día como lista con la
/// línea de «ahora» y el paso del momento en cada cita.
///
/// El médico ve la suya; quien gestiona, la de cualquiera y agenda por ellos. En ventana
/// ancha la cita elegida se abre al lado; en el teléfono, en su subpantalla.
class AgendaPage extends StatefulWidget {
  const AgendaPage({super.key, this.now});

  /// Para pruebas: la hora «actual».
  final DateTime Function()? now;

  @override
  State<AgendaPage> createState() => _AgendaPageState();
}

class _AgendaPageState extends State<AgendaPage> {
  final _repo = serviceLocator<SchedulingRepository>();
  String? _org;
  StaffScope? _scope;
  SchedulingCatalog? _catalog;
  String? _catalogError;
  String? _doctor;
  late DateTime _day = _dateOnly(_now());
  DateTime? _week;
  Future<AppResult<Agenda>>? _agenda;
  Agenda? _shown;
  int? _todayOpen;
  String? _selected;
  String? _busy;
  int _roomsRevision = 0;

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  Future<void> _init(String org) async {
    _org = org;
    _scope = StaffScope.of(context, org);
    _catalog = null;
    _catalogError = null;
    _agenda = null;
    _selected = null;
    final result = await _repo.catalog(org);
    if (!mounted || _org != org) return;
    setState(() {
      switch (result) {
        case Success(value: final c):
          _catalog = c;
          final scope = _scope;
          if (scope != null && scope.isDoctor && (!scope.manages || _doctor == null)) {
            _doctor = scope.userId;
          }
          if (_doctor == null || !c.doctors.any((d) => d.userId == _doctor)) {
            _doctor = c.doctors.firstOrNull?.userId;
          }
        case FailureResult(failure: final f):
          _catalogError = f.message;
      }
      _loadWeek(force: true);
    });
  }

  /// Pide la semana del día elegido (una sola consulta trae los puntos de la tira y el día).
  void _loadWeek({bool force = false}) {
    final org = _org, doctor = _doctor;
    if (org == null || doctor == null || !(_scope?.hasAgenda ?? false)) return;
    final week = _monday(_day);
    if (!force && week == _week && _agenda != null) return;
    _week = week;
    final future = _repo.agenda(
      org,
      doctor,
      isoDay(week),
      isoDay(week.add(const Duration(days: 6))),
    );
    _agenda = future;
    future.then((r) {
      if (!mounted || _agenda != future) return;
      if (r case Success(value: final agenda)) {
        final today = isoDay(_now());
        final day = agenda.days.where((d) => d.date == today).firstOrNull;
        setState(() {
          _shown = agenda;
          if (day != null) {
            _todayOpen = day.appointments.where((a) => _openStatuses.contains(a.status)).length;
          }
        });
      }
    });
  }

  void _reload() => setState(() => _loadWeek(force: true));

  void _pick(DateTime day) => setState(() {
    _day = _dateOnly(day);
    _selected = null;
    _loadWeek();
  });

  Future<void> _chooseDoctor() async {
    final catalog = _catalog;
    if (catalog == null) return;
    final picked = await showUiSheet<String>(
      context: context,
      isScrollControlled: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (context) => UiSheet(
        title: 'Agenda de',
        child: UiItemList(
          children: [
            for (final d in catalog.doctors)
              UiListItem(
                leading: const UiIconBox(icon: Icons.medical_services_outlined, size: 36),
                title: d.label,
                trailing: d.userId == _doctor
                    ? Icon(Icons.check_rounded, color: context.ui.colors.primary)
                    : null,
                onTap: () => Navigator.of(context).pop(d.userId),
              ),
          ],
        ),
      ),
    );
    if (picked == null || picked == _doctor || !mounted) return;
    setState(() {
      _doctor = picked;
      _selected = null;
      _todayOpen = null;
      _shown = null;
      _loadWeek(force: true);
    });
  }

  Future<void> _openSchedule() async {
    await context.push('/agenda/disponibilidad?doctor=$_doctor');
    if (mounted) _reload();
  }

  Future<void> _book() async {
    final org = _org, catalog = _catalog, scope = _scope;
    if (org == null || catalog == null || scope == null) return;
    final visible = scope.manages
        ? catalog
        : SchedulingCatalog(
            organizationId: catalog.organizationId,
            organizationName: catalog.organizationName,
            timezone: catalog.timezone,
            confirmation: catalog.confirmation,
            services: catalog.services,
            doctors: catalog.doctors.where((d) => d.userId == scope.userId).toList(),
          );
    final input = await BookingScreen.show(
      context,
      catalog: visible,
      doctorUserId: _doctor,
      findPatients: patientFinder(org),
      loadSlots: (doctor, date, service) => _repo.slots(org, doctor, date, service),
    );
    if (input == null || !mounted) return;
    final result = await _repo.book(
      org,
      patientId: input.patientId!,
      doctorUserId: input.doctorUserId,
      serviceId: input.serviceId,
      date: input.date,
      time: input.time,
      reason: input.reason,
      modality: input.modality,
      idempotencyKey: IdempotencyKey.generate(),
    );
    if (!mounted) return;
    switch (result) {
      case Success(value: final a):
        showUiToast(
          context,
          'Cita agendada',
          subtitle: bookedMessage(a),
          icon: Icons.event_available_outlined,
        );
        setState(() {
          _doctor = a.doctorUserId;
          _day = DateTime.tryParse(a.date) ?? _day;
          _loadWeek(force: true);
        });
      case FailureResult(failure: final f):
        showUiToast(
          context,
          'No se agendó la cita',
          subtitle: f.message,
          icon: Icons.error_outline_rounded,
          tone: UiTone.error,
        );
    }
  }

  Future<void> _open(Appointment a) async {
    final org = _org, scope = _scope;
    if (org == null || scope == null) return;
    if (context.uiWide) {
      setState(() => _selected = a.appointmentId);
      return;
    }
    final changed = await openAppointment(
      context,
      org: org,
      appointment: a,
      scope: scope,
      catalog: _catalog,
      now: widget.now,
    );
    if (!mounted) return;
    if (changed) {
      _reload();
    } else if (isVideo(a)) {
      // Pudo registrarse el enlace de Meet sin cambiar la cita.
      setState(() => _roomsRevision++);
    }
  }

  /// El paso del momento desde la fila (pasar a sala, marcar atendida).
  Future<void> _quick(Appointment a, AppointmentStep step) async {
    final org = _org;
    if (org == null) return;
    setState(() => _busy = a.appointmentId);
    final result = await _repo.changeStatus(org, a.appointmentId, step.action);
    if (!mounted) return;
    setState(() => _busy = null);
    switch (result) {
      case Success(value: final updated):
        showUiToast(
          context,
          stepDoneMessage(step.action, updated),
          icon: stepDoneIcon(step.action),
        );
        _reload();
      case FailureResult(failure: final f):
        showAppointmentError(context, f.message);
    }
  }

  void _join(Appointment a) {
    final org = _org;
    if (org == null) return;
    joinVideoRoom(
      context,
      serviceLocator<TelemedicineRepository>().joinAsStaff(org, a.appointmentId),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        if (org != _org) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _init(org));
          _org = org;
        }
        final wide = context.uiWide;
        final pad = context.uiPagePad;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(pad, wide ? 18 : 10, pad, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(context, wide),
              SizedBox(height: wide ? 24 : 20),
              _body(context, org, wide),
            ],
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, bool wide) {
    final text = context.ui.text;
    final scope = _scope, catalog = _catalog;
    final operates = (scope?.hasAgenda ?? false) && catalog != null && _doctor != null;
    final mine = (scope?.isDoctor ?? false) && _doctor == scope?.userId;
    final open = _todayOpen;
    final parts = [
      if (operates && open != null)
        open == 0
            ? 'Sin citas por atender hoy'
            : '$open ${open == 1 ? 'cita por atender' : 'citas por atender'} hoy',
      if (catalog != null && (wide || !operates || open == null)) nombreZona(catalog.timezone),
    ];
    final subtitle = parts.where((p) => p.isNotEmpty).join(' · ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Agenda', style: text.screen.copyWith(fontSize: wide ? 28 : 24)),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('${subtitle[0].toUpperCase()}${subtitle.substring(1)}', style: text.support),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          children: [
            if (scope?.isAdmin ?? false)
              wide
                  ? UiButton(
                      label: 'Servicios',
                      icon: Icons.tune_rounded,
                      variant: UiButtonVariant.secondary,
                      onPressed: () => context.push('/agenda/servicios'),
                    )
                  : _IconAction(
                      icon: Icons.tune_rounded,
                      label: 'Servicios',
                      onTap: () => context.push('/agenda/servicios'),
                    ),
            if (operates && wide)
              UiButton(
                label: mine ? 'Tu horario' : 'Horario',
                icon: Icons.schedule_rounded,
                variant: UiButtonVariant.secondary,
                onPressed: _openSchedule,
              ),
            if (operates)
              UiButton(
                label: 'Nueva cita',
                icon: Icons.add_rounded,
                size: wide ? UiButtonSize.md : UiButtonSize.sm,
                onPressed: _book,
              ),
          ],
        ),
      ],
    );
  }

  Widget _body(BuildContext context, String org, bool wide) {
    final scope = _scope, catalog = _catalog;
    if (_catalogError != null) {
      return UiEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo abrir la agenda',
        body: _catalogError,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.secondary,
          onPressed: () => _init(org),
        ),
      );
    }
    if (catalog == null || scope == null) {
      return const Padding(
        padding: EdgeInsets.only(top: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (!scope.hasAgenda) {
      return const UiEmptyState(
        icon: Icons.event_note_outlined,
        title: 'Tu rol no opera agendas',
        body: 'Desde aquí configuras los servicios y la política de confirmación de la clínica.',
      );
    }
    final doctor = catalog.doctors.where((d) => d.userId == _doctor).firstOrNull;
    if (doctor == null) {
      return const UiEmptyState(
        icon: Icons.person_search_outlined,
        title: 'Sin médicos activos',
        body: 'Cuando la clínica tenga médicos, aquí verás su agenda.',
      );
    }
    final manager = scope.manages && catalog.doctors.length > 1;
    final mine = scope.isDoctor && _doctor == scope.userId;

    final list = FutureBuilder<AppResult<Agenda>>(
      future: _agenda,
      builder: (context, snap) {
        final result = snap.connectionState == ConnectionState.done ? snap.data : null;
        return switch (result) {
          FailureResult(failure: final f) => UiEmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'No se pudo cargar la agenda',
            body: f.message,
            action: UiButton(
              label: 'Reintentar',
              variant: UiButtonVariant.secondary,
              onPressed: _reload,
            ),
          ),
          _ => _dayContent(context, org, scope, mine, wide),
        };
      },
    );

    final selected = _selectedAppointment();
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (manager) ...[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: UiSelectField(
              label: 'Agenda de',
              value: doctor.label,
              icon: Icons.medical_services_outlined,
              onTap: _chooseDoctor,
            ),
          ),
          const SizedBox(height: 16),
        ],
        _WeekStrip(
          week: _week ?? _monday(_day),
          day: _day,
          today: _dateOnly(_now()),
          agenda:
              _shown != null && _week != null && _shown!.days.firstOrNull?.date == isoDay(_week!)
              ? _shown
              : null,
          onPick: _pick,
        ),
        const SizedBox(height: 24),
        list,
      ],
    );
    if (!wide) return main;
    return LayoutBuilder(
      builder: (context, box) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: main),
          const SizedBox(width: 28),
          SizedBox(
            // El detalle nunca más ancho que la lista: 420 en escritorio, menos en tableta.
            width: (box.maxWidth * 0.42).clamp(320.0, 420.0),
            child: selected == null
                ? const UiCard(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: UiEmptyState(
                        icon: Icons.event_note_outlined,
                        title: 'Elige una cita',
                        body: 'Aquí verás el motivo, las acciones y el historial de la cita.',
                      ),
                    ),
                  )
                : AppointmentDetailView(
                    key: ValueKey(
                      '${selected.appointmentId}#${selected.version}#${selected.status}',
                    ),
                    organizationId: org,
                    appointment: selected,
                    scope: scope,
                    catalog: catalog,
                    mode: AppointmentDetailMode.panel,
                    onChanged: (_) => _reload(),
                    onClose: () => setState(() => _selected = null),
                    now: widget.now,
                  ),
          ),
        ],
      ),
    );
  }

  Appointment? _selectedAppointment() {
    final id = _selected;
    if (id == null) return null;
    for (final d in _shown?.days ?? const <AgendaDay>[]) {
      for (final a in d.appointments) {
        if (a.appointmentId == id) return a;
      }
    }
    return null;
  }

  Widget _dayContent(BuildContext context, String org, StaffScope scope, bool mine, bool wide) {
    final shown = _shown;
    final day = shown?.days.where((d) => d.date == isoDay(_day)).firstOrNull;
    if (day == null) {
      return const Padding(
        padding: EdgeInsets.only(top: 32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final now = _now();
    final isToday = _sameDay(_day, now);
    final who = mine ? 'Atiendes' : 'Atiende';
    final notWho = mine ? 'No atiendes' : 'No atiende';
    final title = isToday
        ? 'Hoy, ${fechaEnFrase(_day)}'
        : fechaLarga(_day, year: _day.year != now.year);
    final blocks = day.blocks.where((b) => b.isBlock).toList();
    final allDayBlock = blocks.any((b) => b.allDay);
    final attends = day.windows.isNotEmpty && !allDayBlock;
    final appointments = day.appointments;
    final text = context.ui.text;

    final summary = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: text.section),
              const SizedBox(height: 2),
              Text(
                attends ? '$who ${_windowsText(day.windows)}' : '$notWho este día',
                style: text.support,
              ),
            ],
          ),
        ),
        if (!wide && attends)
          UiButton(
            label: mine ? 'Tu horario' : 'Horario',
            icon: Icons.schedule_rounded,
            variant: UiButtonVariant.text,
            size: UiButtonSize.sm,
            onPressed: _openSchedule,
          ),
      ],
    );

    final children = <Widget>[summary];
    for (final b in blocks) {
      final reason = (b.reason ?? '').trim();
      children.addAll([
        const SizedBox(height: 14),
        UiNotice(
          tone: UiTone.warning,
          icon: Icons.event_busy_outlined,
          title: b.allDay ? '$notWho este día' : '$notWho de ${b.start} a ${b.end}',
          body: [
            if (reason.isNotEmpty) reason.endsWith('.') ? reason : '$reason.',
            if (appointments.isNotEmpty) 'Las citas que ya estaban se conservan.',
          ].join(' '),
        ),
      ]);
    }
    children.add(const SizedBox(height: 16));

    if (appointments.isEmpty) {
      children.add(
        UiCard(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: attends
                ? UiEmptyState(
                    icon: Icons.event_available_outlined,
                    title: 'Sin citas este día',
                    body: 'Los horarios libres se pueden agendar.',
                    action: UiButton(
                      label: 'Nueva cita',
                      icon: Icons.add_rounded,
                      variant: UiButtonVariant.secondary,
                      onPressed: _book,
                    ),
                  )
                : UiEmptyState(
                    icon: Icons.event_busy_outlined,
                    title: allDayBlock || day.windows.isNotEmpty
                        ? '$notWho este día'
                        : '$notWho los ${diasPlural[_day.weekday - 1]}',
                    body: allDayBlock
                        ? 'El día está bloqueado en ${mine ? 'tu' : 'su'} horario.'
                        : '${mine ? 'Tu' : 'Su'} horario no tiene atención este día.',
                    action: UiButton(
                      label: mine ? 'Tu horario' : 'Ver horario',
                      icon: Icons.schedule_rounded,
                      variant: UiButtonVariant.secondary,
                      onPressed: _openSchedule,
                    ),
                  ),
          ),
        ),
      );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    }

    // La línea de «ahora» va antes de la primera cita que todavía no empieza.
    final nowAt = !isToday
        ? -1
        : appointments.indexWhere((a) => a.start != null && a.start!.isAfter(now));
    final rows = <Widget>[];
    for (final (i, a) in appointments.indexed) {
      if (i == nowAt) rows.add(_NowLine(now: now));
      rows.add(
        _AppointmentRow(
          appointment: a,
          perms: scope.permissionsFor(a),
          now: now,
          selected: wide && a.appointmentId == _selected,
          busy: _busy == a.appointmentId,
          video: VideoLinkAgendaTag.applies(a)
              ? VideoLinkAgendaTag(
                  key: ValueKey('${a.appointmentId}#$_roomsRevision'),
                  organizationId: org,
                  appointment: a,
                  label: a.serviceName.isEmpty ? (modalityLabels[a.modality] ?? '') : a.serviceName,
                )
              : null,
          onTap: () => _open(a),
          onStep: (step) => _quick(a, step),
          onJoin: () => _join(a),
        ),
      );
    }
    if (isToday && nowAt == -1) rows.add(_NowLine(now: now));
    final divider = Container(height: 1, color: uiSubtleBorder(context.ui.colors));
    children.add(
      UiCard(
        padding: EdgeInsets.zero,
        clip: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, r) in rows.indexed) ...[if (i > 0) divider, r],
          ],
        ),
      ),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }
}

/* ───────────── Piezas ───────────── */

class _IconAction extends StatelessWidget {
  const _IconAction({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ui.colors;
    return UiPressable(
      onTap: onTap,
      semanticLabel: label,
      focusRadius: BorderRadius.circular(20),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: c.border),
        ),
        child: Icon(icon, size: 19, color: c.textSecondary),
      ),
    );
  }
}

/// La semana del día elegido: mes, flechas, «Hoy» y siete días con puntos por cita.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.week,
    required this.day,
    required this.today,
    required this.agenda,
    required this.onPick,
  });

  final DateTime week;
  final DateTime day;
  final DateTime today;
  final Agenda? agenda;
  final ValueChanged<DateTime> onPick;

  static const _initials = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final wide = context.uiWide;
    final days = [for (var i = 0; i < 7; i++) week.add(Duration(days: i))];
    // El mes es el del día elegido (la semana puede cruzar dos).
    return UiCard(
      padding: EdgeInsets.fromLTRB(wide ? 20 : 14, 14, wide ? 12 : 8, 14),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    mesAnio(day),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui.text.item,
                  ),
                ),
              ),
              if (!_sameDay(day, today))
                UiButton(
                  label: 'Hoy',
                  variant: UiButtonVariant.text,
                  size: UiButtonSize.sm,
                  onPressed: () => onPick(today),
                ),
              _Arrow(
                icon: Icons.chevron_left_rounded,
                label: 'Semana anterior',
                onTap: () => onPick(day.subtract(const Duration(days: 7))),
              ),
              _Arrow(
                icon: Icons.chevron_right_rounded,
                label: 'Semana siguiente',
                onTap: () => onPick(day.add(const Duration(days: 7))),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final (i, d) in days.indexed) Expanded(child: _dayCell(context, c, i, d)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dayCell(BuildContext context, UiColors c, int i, DateTime d) {
    final ui = context.ui;
    final info = agenda?.days.where((x) => x.date == isoDay(d)).firstOrNull;
    final count = info?.appointments.where((a) => a.status != 'CANCELLED').length ?? 0;
    final off = info != null && info.windows.isEmpty && count == 0;
    final selected = _sameDay(d, day);
    final isToday = _sameDay(d, today);
    final fg = selected
        ? c.onPrimary
        : isToday
        ? c.primary
        : off
        ? c.textTertiary
        : c.text;
    final label = [
      fechaLarga(d, year: false),
      if (isToday) 'hoy',
      if (info != null) count == 0 ? 'sin citas' : '$count ${count == 1 ? 'cita' : 'citas'}',
    ].join(', ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: UiPressable(
        onTap: () => onPick(d),
        semanticLabel: label,
        focusRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? c.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: ExcludeSemantics(
            child: Column(
              children: [
                Text(
                  _initials[i],
                  style: ui.text.meta.copyWith(
                    color: selected ? c.onPrimary.withValues(alpha: 0.85) : c.textTertiary,
                  ),
                ),
                const SizedBox(height: 2),
                Text('${d.day}', style: ui.text.section.copyWith(fontSize: 19, color: fg)),
                const SizedBox(height: 4),
                SizedBox(
                  height: 5,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var k = 0; k < count.clamp(0, 3); k++)
                        Container(
                          width: 5,
                          height: 5,
                          margin: const EdgeInsets.symmetric(horizontal: 1.5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: selected ? c.onPrimary : c.primary,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => UiPressable(
    onTap: onTap,
    semanticLabel: label,
    scale: 0.9,
    focusRadius: BorderRadius.circular(18),
    child: SizedBox(
      width: 40,
      height: 40,
      child: Icon(icon, size: 24, color: context.ui.colors.textSecondary),
    ),
  );
}

/// La hora actual entre las citas que ya pasaron y las que siguen.
class _NowLine extends StatelessWidget {
  const _NowLine({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final danger = context.ui.colors.danger;
    final hhmm = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    return Semantics(
      label: 'Ahora, $hhmm',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Row(
            children: [
              SizedBox(
                width: 44,
                child: Text(
                  hhmm,
                  textAlign: TextAlign.right,
                  style: context.ui.text.meta.copyWith(color: danger, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: danger, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(child: Container(height: 1.5, color: danger.withValues(alpha: 0.6))),
            ],
          ),
        ),
      ),
    );
  }
}

/// Una cita del día: hora, paciente, servicio, estado y el paso del momento.
class _AppointmentRow extends StatelessWidget {
  const _AppointmentRow({
    required this.appointment,
    required this.perms,
    required this.now,
    required this.selected,
    required this.busy,
    required this.video,
    required this.onTap,
    required this.onStep,
    required this.onJoin,
  });

  final Appointment appointment;
  final AppointmentPermissions perms;
  final DateTime now;
  final bool selected;
  final bool busy;
  final Widget? video;
  final VoidCallback onTap;
  final ValueChanged<AppointmentStep> onStep;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final a = appointment;
    final ui = context.ui;
    final text = ui.text;
    final status = appointmentStatusInfo[a.status] ?? (a.status, UiTone.neutral);
    final done = _doneStatuses.contains(a.status);
    final footer = <Widget>[];
    final step = nextStep(a, perms);
    final start = a.start;
    final soon = start != null && !now.isBefore(start.subtract(kAppointmentEarly));
    // Sólo lo inmediato va en la fila: confirmar se hace desde el detalle.
    if (step != null && step.action != 'CONFIRM' && step.availableAt(now) && soon) {
      footer.add(
        UiButton(
          label: step.label,
          icon: step.icon,
          size: UiButtonSize.sm,
          loading: busy,
          variant: step.action == 'ATTEND' ? UiButtonVariant.primary : UiButtonVariant.soft,
          onPressed: busy ? null : () => onStep(step),
        ),
      );
    }
    final end = a.end ?? start?.add(Duration(minutes: a.durationMin));
    if (perms.isOwnDoctor && isJoinableVideo(a) && soon && (end == null || now.isBefore(end))) {
      footer.add(
        UiButton(
          label: 'Entrar a la sala',
          icon: Icons.videocam_rounded,
          size: UiButtonSize.sm,
          variant: UiButtonVariant.soft,
          onPressed: onJoin,
        ),
      );
    }

    final row = UiListItem(
      leading: SizedBox(
        width: 44,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(a.time, style: text.item.copyWith(fontSize: 14.5)),
            ),
            Text(a.endTime, style: text.meta.copyWith(fontSize: 11.5)),
          ],
        ),
      ),
      title: patientLabel(a),
      detail: video != null
          ? null
          : a.serviceName.isEmpty
          ? modalityLabels[a.modality]
          : a.serviceName,
      body: video,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isVideo(a)) ...[
            Icon(Icons.videocam_rounded, size: 16, color: ui.colors.textTertiary),
            const SizedBox(width: 6),
          ],
          UiStatusChip.fromLabel(status),
        ],
      ),
      footer: footer,
      onTap: onTap,
    );
    Widget content = done ? Opacity(opacity: 0.6, child: row) : row;
    if (selected) {
      content = Stack(
        children: [
          Positioned.fill(child: ColoredBox(color: ui.colors.surfaceAlt)),
          content,
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: Container(width: 3, color: ui.colors.primary),
          ),
        ],
      );
    }
    return Semantics(selected: selected, child: content);
  }
}

/// Subpantalla de una cita (en el teléfono, sin barras). Devuelve true al salir si cambió.
class AppointmentPage extends StatefulWidget {
  const AppointmentPage({super.key, required this.appointmentId, this.args});

  final String appointmentId;
  final AppointmentRouteArgs? args;

  @override
  State<AppointmentPage> createState() => _AppointmentPageState();
}

class _AppointmentPageState extends State<AppointmentPage> {
  final _repo = serviceLocator<SchedulingRepository>();
  Future<AppResult<Appointment>>? _load;
  String? _org;
  bool _changed = false;

  void _back() {
    if (context.canPop()) {
      context.pop(_changed);
    } else {
      context.go('/agenda');
    }
  }

  @override
  Widget build(BuildContext context) {
    final org = activeOrganizationId(context);
    if (org == null) return const Center(child: CircularProgressIndicator());
    final scope = StaffScope.of(context, org);
    if (org != _org) {
      _org = org;
      final given = widget.args?.appointment;
      _load = given != null && given.organizationId == org
          ? Future.value(Success(given))
          : _repo.appointment(org, widget.appointmentId);
    }
    return PopScope<bool>(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: FutureBuilder<AppResult<Appointment>>(
        future: _load,
        builder: (context, snap) {
          final result = snap.connectionState == ConnectionState.done ? snap.data : null;
          return switch (result) {
            null => const Center(child: CircularProgressIndicator()),
            FailureResult(failure: final f) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UiSubpageHeader(title: 'Cita', backLabel: 'Agenda', onBack: _back),
                UiEmptyState(
                  icon: Icons.event_busy_outlined,
                  title: 'No se pudo abrir la cita',
                  body: f.message,
                ),
              ],
            ),
            Success(value: final a) when scope == null => Center(child: Text(patientLabel(a))),
            Success(value: final a) => SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 32),
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: AppointmentDetailView(
                    organizationId: org,
                    appointment: a,
                    scope: scope!,
                    catalog: widget.args?.catalog,
                    mode: AppointmentDetailMode.page,
                    backLabel: widget.args?.backLabel ?? 'Agenda',
                    onChanged: (_) => setState(() => _changed = true),
                    onClose: _back,
                    now: widget.args?.now,
                  ),
                ),
              ),
            ),
          };
        },
      ),
    );
  }
}
