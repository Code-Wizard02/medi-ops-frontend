import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show askReason;
import '../../domain/scheduling_models.dart';
import '../../infrastructure/scheduling_repository.dart';
import '../components/scheduling_widgets.dart';
import '../../../payments/presentation/components/payment_widgets.dart'
    show SubjectPayAppointmentButton;
import '../../../telemedicine/presentation/components/video_room_widgets.dart'
    show SubjectVideoRoomButton, isJoinableVideo;
import '../../../notifications/presentation/components/appointment_notifications_timeline.dart';

/// Mis citas y las de mis representados (HU-025..HU-027, HU-030..HU-032).
///
/// El paciente vinculado agenda, reprograma y cancela las suyas. El tutor ve las de cada
/// representado con `viewAppointments` y las gestiona con `manageAppointments`. Nada de
/// aquí abre el expediente: cada cita conserva su organización.
class MyAppointmentsPage extends StatefulWidget {
  const MyAppointmentsPage({super.key});

  @override
  State<MyAppointmentsPage> createState() => _MyAppointmentsPageState();
}

class _MyAppointmentsPageState extends State<MyAppointmentsPage> {
  final _repo = serviceLocator<SchedulingRepository>();
  bool _past = false;
  Future<AppResult<SubjectAppointments>>? _mine;
  Future<AppResult<List<RepresentedAppointments>>>? _represented;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _mine = _repo.subjectAppointments(past: _past);
    _represented = _repo.guardianAgenda();
  }

  Future<void> _book({String? patientId, required List<(String, String)> organizations}) async {
    if (organizations.isEmpty) return;
    var org = organizations.first.$1;
    if (organizations.length > 1) {
      final picked = await showShadDialog<String>(
        context: context,
        builder: (dialogContext) => ShadDialog(
          title: const Text('¿En qué clínica?'),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (id, name) in organizations)
                UiPill(
                  label: name.isNotEmpty ? name : id,
                  onPressed: () => Navigator.of(dialogContext).pop(id),
                ),
            ],
          ),
        ),
      );
      if (picked == null) return;
      org = picked;
    }
    final catalog = await _repo.subjectCatalog(org, patientId: patientId);
    if (!mounted) return;
    if (catalog case FailureResult(failure: final f)) {
      notifyAppointment(context, FailureResult<void>(f), '');
      return;
    }
    final input = await BookAppointmentDialog.show(
      context,
      catalog: (catalog as Success<SchedulingCatalog>).value,
      loadSlots: (doctor, date, service) =>
          _repo.subjectSlots(org, doctor, date, service, patientId: patientId),
      requireTelemedicineConsent: true,
    );
    if (input == null || !mounted) return;
    final result = await _repo.bookAsSubject(
      org,
      patientId: patientId,
      doctorUserId: input.doctorUserId,
      serviceId: input.serviceId,
      date: input.date,
      time: input.time,
      reason: input.reason,
      modality: input.modality,
      telemedicineConsent: input.telemedicineConsent,
      idempotencyKey: IdempotencyKey.generate(),
    );
    if (!mounted) return;
    final ok = switch (result) {
      Success(value: final a) => bookedMessage(a),
      FailureResult() => '',
    };
    if (notifyAppointment(context, result, ok)) setState(_reload);
  }

  Future<void> _cancel(Appointment a, {String? patientId}) async {
    final reason = await askReason(
      context,
      title: 'Cancelar cita',
      description:
          '${formatDay(a.date)} a las ${a.time} con ${a.doctorLabel}. La clínica ve el motivo.',
      confirm: 'Cancelar cita',
      destructive: true,
    );
    if (reason == null || !mounted) return;
    final result = await _repo.cancelAsSubject(a.appointmentId, reason, patientId: patientId);
    if (!mounted) return;
    if (notifyAppointment(context, result, 'Cita cancelada.')) setState(_reload);
  }

  Future<void> _reschedule(Appointment a, {String? patientId}) async {
    final catalog = await _repo.subjectCatalog(a.organizationId, patientId: patientId);
    if (!mounted || catalog is! Success<SchedulingCatalog>) return;
    final input = await BookAppointmentDialog.show(
      context,
      catalog: catalog.value,
      reschedule: a,
      loadSlots: (doctor, date, service) =>
          _repo.subjectSlots(a.organizationId, doctor, date, service, patientId: patientId),
    );
    if (input == null || !mounted) return;
    final result = await _repo.rescheduleAsSubject(
      a.appointmentId,
      input.date,
      input.time,
      input.reason,
      patientId: patientId,
    );
    if (!mounted) return;
    if (notifyAppointment(context, result, 'Cita reprogramada.')) setState(_reload);
  }

  Future<void> _openDetail(Appointment a, {String? patientId}) => showShadDialog<void>(
    context: context,
    builder: (dialogContext) {
      final colors = AppColors.of(dialogContext);
      final muted = AppTypography.bodySmall(dialogContext).copyWith(color: colors.textMuted);
      return ShadDialog(
        title: Text(a.serviceName.isNotEmpty ? a.serviceName : 'Detalle de cita'),
        description: Text('${formatDay(a.date)} · ${a.time} a ${a.endTime}'),
        constraints: const BoxConstraints(maxWidth: 520),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cerrar'),
          ),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    AppointmentStatusBadge(a.status),
                    AppDimensions.hGap8,
                    Expanded(
                      child: Text(
                        [
                          modalityLabels[a.modality] ?? a.modality,
                          a.doctorLabel,
                          if ((a.organizationName ?? '').isNotEmpty) a.organizationName!,
                        ].join(' · '),
                        style: muted,
                      ),
                    ),
                  ],
                ),
                if ((a.reason ?? '').isNotEmpty) ...[
                  AppDimensions.gap12,
                  Text('Motivo', style: AppTypography.labelMedium(dialogContext)),
                  Text(a.reason!),
                ],
                AppDimensions.gap16,
                AppointmentNotificationsTimeline.subject(
                  appointmentId: a.appointmentId,
                  patientId: patientId,
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _actions(Appointment a, {String? patientId, bool canManage = true}) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ShadButton.ghost(
        size: ShadButtonSize.sm,
        leading: const Icon(LucideIcons.bell, size: 14),
        onPressed: () => _openDetail(a, patientId: patientId),
        child: const Text('Avisos'),
      ),
      if (!_past && canManage && (a.isOpen || isJoinableVideo(a))) ...[
        // Épica 11: iniciar pago electrónico para citas PENDING_PAYMENT (HU-055, HU-056).
        if (a.status == 'PENDING_PAYMENT')
          SubjectPayAppointmentButton(
            appointment: a,
            patientId: patientId,
            onRefresh: () => setState(_reload),
          ),
        // Épica 6: entrar a la videoconsulta dentro de su ventana (HU-035).
        if (isJoinableVideo(a)) SubjectVideoRoomButton(appointment: a, patientId: patientId),
        if (a.isOpen) ...[
          ShadButton.ghost(
            size: ShadButtonSize.sm,
            onPressed: () => _reschedule(a, patientId: patientId),
            child: const Text('Cambiar'),
          ),
          ShadButton.ghost(
            size: ShadButtonSize.sm,
            onPressed: () => _cancel(a, patientId: patientId),
            child: const Text('Cancelar'),
          ),
        ],
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    return SingleChildScrollView(
      padding: AppDimensions.paddingPage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Citas', style: AppTypography.heading2(context))),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                leading: const Icon(LucideIcons.receiptText, size: 14),
                onPressed: () => context.push('/mis-pagos'),
                child: const Text('Mis pagos'),
              ),
            ],
          ),
          AppDimensions.gap4,
          Text('Tus citas y las de quienes representas, en cada clínica.', style: muted),
          AppDimensions.gap16,
          FutureBuilder<AppResult<SubjectAppointments>>(
            future: _mine,
            builder: (context, snapshot) =>
                switch (snapshot.connectionState == ConnectionState.done ? snapshot.data : null) {
                  null => const Center(child: CircularProgressIndicator()),
                  // Sin expediente vinculado no hay "mis citas"; puede que sí sea tutor.
                  FailureResult() => const SizedBox.shrink(),
                  Success(value: final page) => Padding(
                    padding: const EdgeInsets.only(bottom: AppDimensions.space16),
                    child: SchedulingCard(
                      title: 'Mis citas',
                      action: page.organizations.isEmpty
                          ? null
                          : ShadButton(
                              size: ShadButtonSize.sm,
                              leading: const Icon(LucideIcons.plus, size: 14),
                              onPressed: () => _book(organizations: page.organizations),
                              child: const Text('Agendar'),
                            ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final (past, label) in const [
                                (false, 'Próximas'),
                                (true, 'Historial'),
                              ])
                                UiPill(
                                  label: label,
                                  selected: _past == past,
                                  onPressed: () => setState(() {
                                    _past = past;
                                    _mine = _repo.subjectAppointments(past: past);
                                  }),
                                ),
                            ],
                          ),
                          AppDimensions.gap12,
                          if (page.appointments.isEmpty)
                            Text(
                              _past
                                  ? 'Sin citas pasadas.'
                                  : page.organizations.isEmpty
                                  ? 'Aún no estás asociado a ninguna clínica.'
                                  : 'No tienes citas próximas.',
                              style: muted,
                            )
                          else
                            for (final a in page.appointments)
                              AppointmentTile(
                                appointment: a,
                                showOrganization: true,
                                onTap: () => _openDetail(a),
                                trailing: _actions(a),
                              ),
                        ],
                      ),
                    ),
                  ),
                },
          ),
          FutureBuilder<AppResult<List<RepresentedAppointments>>>(
            future: _represented,
            builder: (context, snapshot) => switch (snapshot.connectionState == ConnectionState.done
                ? snapshot.data
                : null) {
              Success(value: final groups) when groups.isNotEmpty => SchedulingCard(
                title: 'Mis representados',
                icon: LucideIcons.users,
                subtitle: 'Próximas citas de cada persona que representas con permiso para verlas.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final g in groups) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              g.patientName.isNotEmpty ? g.patientName : g.patientId,
                              style: AppTypography.labelLarge(context),
                            ),
                          ),
                          if (g.canManage)
                            ShadButton.outline(
                              size: ShadButtonSize.sm,
                              onPressed: () async {
                                final page = await _repo.subjectAppointments(
                                  patientId: g.patientId,
                                );
                                if (!mounted || page is! Success<SubjectAppointments>) return;
                                await _book(
                                  patientId: g.patientId,
                                  organizations: page.value.organizations,
                                );
                              },
                              child: const Text('Agendar'),
                            ),
                        ],
                      ),
                      AppDimensions.gap8,
                      if (g.appointments.isEmpty)
                        Text('Sin citas próximas.', style: muted)
                      else
                        for (final a in g.appointments)
                          AppointmentTile(
                            appointment: a,
                            showOrganization: true,
                            onTap: () => _openDetail(a, patientId: g.patientId),
                            trailing: _actions(
                              a,
                              patientId: g.patientId,
                              canManage: g.canManage,
                            ),
                          ),
                      AppDimensions.gap12,
                    ],
                  ],
                ),
              ),
              _ => const SizedBox.shrink(),
            },
          ),
        ],
      ),
    );
  }
}
