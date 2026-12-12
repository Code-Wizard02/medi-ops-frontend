import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/infrastructure/patients_repository.dart';
import '../../../patients/presentation/components/patient_dialogs.dart'
    show activeOrganizationId, askReason;
import '../../domain/scheduling_models.dart';
import '../../infrastructure/scheduling_repository.dart';
import '../components/scheduling_widgets.dart';
import '../../../payments/presentation/components/payment_widgets.dart'
    show StaffAppointmentPaymentPanel;
import '../../../telemedicine/presentation/components/video_room_widgets.dart'
    show StaffVideoRoomPanel, VideoLinkAgendaTag;
import '../../../notifications/presentation/components/appointment_notifications_timeline.dart';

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

/// Abre una cita y ejecuta lo que pida quien la ve: transición, reprogramar o cancelar.
/// Devuelve true si cambió algo.
Future<bool> openAppointment(
  BuildContext context, {
  required String org,
  required Appointment appointment,
  required StaffScope scope,
  required SchedulingCatalog? catalog,
}) async {
  final repo = serviceLocator<SchedulingRepository>();
  final detail = await repo.appointment(org, appointment.appointmentId);
  if (!context.mounted) return false;
  final full = switch (detail) {
    Success(value: final a) => a,
    FailureResult() => appointment,
  };
  final extras = <Widget>[
    // Épica 11: estado de cobro e inicio de pago para citas con pago (HU-055..058).
    if (full.requiresPayment || full.status == 'PENDING_PAYMENT')
      StaffAppointmentPaymentPanel(
        organizationId: org,
        appointment: full,
        canInitiate: scope.manages,
      ),
    // Épica 6: la sala de Meet de una videoconsulta (HU-034, HU-035).
    if (full.modality == 'VIDEOCONSULTA')
      StaffVideoRoomPanel(organizationId: org, appointment: full),
    // Épica 9: línea de tiempo de avisos de la cita (AP-103).
    AppointmentNotificationsTimeline.staff(
      organizationId: org,
      appointmentId: full.appointmentId,
    ),
  ];
  final choice = await AppointmentDetailDialog.show(
    context,
    appointment: full,
    events: repo.events(org, full.appointmentId),
    permissions: scope.permissionsFor(full),
    extra: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < extras.length; i++) ...[
          if (i > 0) AppDimensions.gap12,
          extras[i],
        ],
      ],
    ),
  );
  if (choice == null || !context.mounted) return false;
  if (choice is String) {
    final result = await repo.changeStatus(org, full.appointmentId, choice);
    if (!context.mounted) return false;
    return notifyAppointment(context, result, 'Estado actualizado.');
  }
  if (choice == AppointmentCommand.cancel) {
    final reason = await askReason(
      context,
      title: 'Cancelar cita',
      description: 'Libera el horario. El historial conserva la cita y el motivo.',
      confirm: 'Cancelar cita',
      destructive: true,
    );
    if (reason == null || !context.mounted) return false;
    final result = await repo.cancel(org, full.appointmentId, reason);
    if (!context.mounted) return false;
    return notifyAppointment(context, result, 'Cita cancelada.');
  }
  if (choice == AppointmentCommand.reschedule && catalog != null) {
    final input = await BookAppointmentDialog.show(
      context,
      catalog: catalog,
      reschedule: full,
      loadSlots: (doctor, date, service) => repo.slots(org, doctor, date, service),
    );
    if (input == null || !context.mounted) return false;
    final result = await repo.reschedule(
      org,
      full.appointmentId,
      input.date,
      input.time,
      input.reason,
    );
    if (!context.mounted) return false;
    return notifyAppointment(context, result, 'Cita reprogramada.');
  }
  return false;
}

/// Agenda de un médico (HU-029): ventanas, bloqueos y citas del día o de la semana.
///
/// El médico ve la suya; recepción, la de cualquiera y agenda por ellos. Los datos del
/// paciente se minimizan: el motivo se ve al abrir la cita.
class AgendaPage extends StatefulWidget {
  const AgendaPage({super.key});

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
  DateTime _day = DateTime.now();
  int _span = 1;
  Future<AppResult<Agenda>>? _agenda;
  int _roomsRevision = 0;

  Future<void> _init(String org) async {
    _org = org;
    _scope = StaffScope.of(context, org);
    _catalog = null;
    _catalogError = null;
    _agenda = null;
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
      _loadAgenda();
    });
  }

  void _loadAgenda() {
    final org = _org, doctor = _doctor;
    if (org == null || doctor == null || !(_scope?.hasAgenda ?? false)) return;
    final from = DateTime(_day.year, _day.month, _day.day);
    _agenda = _repo.agenda(org, doctor, isoDay(from), isoDay(from.add(Duration(days: _span - 1))));
  }

  void _move(int days) => setState(() {
    _day = _day.add(Duration(days: days));
    _loadAgenda();
  });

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
    final input = await BookAppointmentDialog.show(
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
    if (result case Success(value: final a)) {
      notifyAppointment(context, result, bookedMessage(a));
      setState(() {
        _doctor = a.doctorUserId;
        _day = DateTime.tryParse(a.date) ?? _day;
        _loadAgenda();
      });
    } else {
      notifyAppointment(context, result, '');
    }
  }

  Future<void> _open(Appointment a) async {
    final org = _org, scope = _scope;
    if (org == null || scope == null) return;
    final changed = await openAppointment(
      context,
      org: org,
      appointment: a,
      scope: scope,
      catalog: _catalog,
    );
    if (!mounted) return;
    if (changed) {
      setState(_loadAgenda);
    } else if (a.modality == 'VIDEOCONSULTA') {
      // Pudo registrarse el enlace de Meet sin cambiar la cita.
      setState(() => _roomsRevision++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        if (org != _org) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _init(org));
          _org = org;
        }
        final scope = _scope;
        final catalog = _catalog;
        return SingleChildScrollView(
          padding: AppDimensions.paddingPage,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text('Agenda', style: AppTypography.heading2(context)),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (scope?.isAdmin ?? false)
                        ShadButton.outline(
                          size: ShadButtonSize.sm,
                          leading: const Icon(LucideIcons.settings2, size: 14),
                          onPressed: () => context.push('/agenda/servicios'),
                          child: const Text('Servicios'),
                        ),
                      if ((scope?.hasAgenda ?? false) && _doctor != null)
                        ShadButton.outline(
                          size: ShadButtonSize.sm,
                          leading: const Icon(LucideIcons.clock, size: 14),
                          onPressed: () async {
                            await context.push('/agenda/disponibilidad?doctor=$_doctor');
                            if (mounted) setState(_loadAgenda);
                          },
                          child: const Text('Disponibilidad'),
                        ),
                      if ((scope?.hasAgenda ?? false) && catalog != null)
                        ShadButton(
                          size: ShadButtonSize.sm,
                          leading: const Icon(LucideIcons.plus, size: 14),
                          onPressed: _book,
                          child: const Text('Nueva cita'),
                        ),
                    ],
                  ),
                ],
              ),
              AppDimensions.gap4,
              Text(
                catalog == null
                    ? 'Citas, horarios y bloqueos de cada médico.'
                    : 'Horarios en la zona de la clínica (${catalog.timezone}). '
                          '${catalog.confirmation == 'MANUAL' ? 'Las citas nuevas esperan confirmación.' : 'Las citas nuevas se confirman solas.'}',
                style: muted,
              ),
              AppDimensions.gap16,
              if (_catalogError != null)
                Text(_catalogError!, style: muted)
              else if (catalog == null || scope == null)
                const Center(child: CircularProgressIndicator())
              else if (!scope.hasAgenda)
                Text(
                  'Tu rol no opera agendas. Desde aquí configuras los servicios y la política de '
                  'confirmación de la clínica.',
                  style: muted,
                )
              else ...[
                if (scope.manages && catalog.doctors.length > 1) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final d in catalog.doctors)
                        UiPill(
                          label: d.label,
                          selected: d.userId == _doctor,
                          onPressed: () => setState(() {
                            _doctor = d.userId;
                            _loadAgenda();
                          }),
                        ),
                    ],
                  ),
                  AppDimensions.gap12,
                ],
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      onPressed: () => _move(-_span),
                      child: const Icon(LucideIcons.chevronLeft, size: 16),
                    ),
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      onPressed: () => setState(() {
                        _day = DateTime.now();
                        _loadAgenda();
                      }),
                      child: const Text('Hoy'),
                    ),
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      onPressed: () => _move(_span),
                      child: const Icon(LucideIcons.chevronRight, size: 16),
                    ),
                    for (final (span, label) in const [(1, 'Día'), (7, 'Semana')])
                      UiPill(
                        label: label,
                        selected: _span == span,
                        onPressed: () => setState(() {
                          _span = span;
                          _loadAgenda();
                        }),
                      ),
                  ],
                ),
                AppDimensions.gap16,
                if (_doctor == null)
                  Text('La organización no tiene médicos activos.', style: muted)
                else
                  FutureBuilder<AppResult<Agenda>>(
                    future: _agenda,
                    builder: (context, snapshot) => switch (snapshot.connectionState ==
                            ConnectionState.done
                        ? snapshot.data
                        : null) {
                      null => const Center(child: CircularProgressIndicator()),
                      FailureResult(failure: final f) => Text(f.message, style: muted),
                      Success(value: final agenda) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final day in agenda.days)
                            if (_span == 1 || day.appointments.isNotEmpty || day.blocks.isNotEmpty)
                              _DayView(
                                day: day,
                                onOpen: _open,
                                showDate: _span > 1,
                                org: org,
                                roomsRevision: _roomsRevision,
                              ),
                          if (_span > 1 &&
                              agenda.days.every((d) => d.appointments.isEmpty && d.blocks.isEmpty))
                            Text('Sin citas esta semana.', style: muted),
                        ],
                      ),
                    },
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _DayView extends StatelessWidget {
  const _DayView({
    required this.day,
    required this.onOpen,
    required this.showDate,
    required this.org,
    required this.roomsRevision,
  });

  final AgendaDay day;
  final ValueChanged<Appointment> onOpen;
  final bool showDate;
  final String org;

  /// Cambia al cerrar una videoconsulta para volver a consultar si ya tiene enlace.
  final int roomsRevision;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final active = day.appointments.where((a) => a.status != 'CANCELLED').length;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space16),
      child: SchedulingCard(
        title: formatDay(day.date),
        subtitle: day.windows.isEmpty
            ? 'Sin horario de atención'
            : 'Atiende ${day.windows.map((w) => '${w.$1} a ${w.$2}').join(', ')} · '
                  '$active ${active == 1 ? 'cita' : 'citas'}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final b in day.blocks)
              Container(
                margin: const EdgeInsets.only(bottom: AppDimensions.space8),
                padding: const EdgeInsets.all(AppDimensions.space8),
                decoration: BoxDecoration(
                  color: colors.warning.withValues(alpha: 0.12),
                  borderRadius: AppDimensions.borderRadiusMd,
                ),
                child: Text(
                  'Bloqueado ${b.allDay ? 'todo el día' : 'de ${b.start} a ${b.end}'}'
                  '${(b.reason ?? '').isNotEmpty ? ' · ${b.reason}' : ''}',
                ),
              ),
            if (day.appointments.isEmpty)
              Text('Sin citas.', style: muted)
            else
              for (final a in day.appointments)
                AppointmentTile(
                  appointment: a,
                  showDate: false,
                  showPatient: true,
                  showDoctor: false,
                  onTap: () => onOpen(a),
                  // Épica 6: avisa si a la videoconsulta le falta el enlace de Meet.
                  trailing: VideoLinkAgendaTag.applies(a)
                      ? VideoLinkAgendaTag(
                          key: ValueKey('${a.appointmentId}#$roomsRevision'),
                          organizationId: org,
                          appointment: a,
                        )
                      : null,
                ),
          ],
        ),
      ),
    );
  }
}
