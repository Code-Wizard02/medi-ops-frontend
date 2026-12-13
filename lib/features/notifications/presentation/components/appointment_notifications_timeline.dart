import 'package:flutter/material.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/widgets/status_badge.dart' show StatusType;
import '../../../../ui/design_system/design_system.dart';
import '../../domain/notifications_models.dart';
import '../../infrastructure/notifications_repository.dart';

/// Línea de tiempo de notificaciones y recordatorios de una cita (HU-044, HU-045, AP-103).
///
/// Funciona tanto en la vista de personal (`/organizations/{o}/appointments/{a}/notifications`)
/// como en la vista de paciente o tutor (`/users/me/patient/...` o `/users/me/represented/{p}/...`).
/// Muestra únicamente metadatos minimizados (canal, plantilla, estado, intentos y fechas), como
/// la sección «Avisos al paciente».
class AppointmentNotificationsTimeline extends StatefulWidget {
  const AppointmentNotificationsTimeline.staff({
    super.key,
    required String this.organizationId,
    required this.appointmentId,
  }) : patientId = null;

  const AppointmentNotificationsTimeline.subject({
    super.key,
    required this.appointmentId,
    this.patientId,
  }) : organizationId = null;

  final String? organizationId;
  final String? patientId;
  final String appointmentId;

  @override
  State<AppointmentNotificationsTimeline> createState() => _AppointmentNotificationsTimelineState();
}

class _AppointmentNotificationsTimelineState extends State<AppointmentNotificationsTimeline> {
  final _repo = serviceLocator<NotificationsRepository>();
  late Future<AppResult<AppointmentNotifications>> _future = _load();

  Future<AppResult<AppointmentNotifications>> _load() {
    final org = widget.organizationId;
    if (org != null) {
      return _repo.listStaffAppointmentNotifications(org, widget.appointmentId);
    }
    return _repo.listSubjectAppointmentNotifications(
      widget.appointmentId,
      patientId: widget.patientId,
    );
  }

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    final text = context.ui.text;
    final staff = widget.organizationId != null;
    return UiSection(
      // El paciente lee «Avisos»: son los suyos.
      title: staff ? 'Avisos al paciente' : 'Avisos',
      action: UiButton(
        label: 'Actualizar',
        variant: UiButtonVariant.text,
        size: UiButtonSize.sm,
        onPressed: _reload,
      ),
      child: FutureBuilder<AppResult<AppointmentNotifications>>(
        future: _future,
        builder: (context, snapshot) {
          final result = snapshot.connectionState == ConnectionState.done ? snapshot.data : null;
          return Padding(
            padding: const EdgeInsets.all(16),
            child: switch (result) {
              null => const Center(child: CircularProgressIndicator()),
              FailureResult(failure: final f) => Text(
                f is NotificationsFailure && f.isCapabilityDenied
                    ? 'No tienes permiso para consultar los avisos de esta cita.'
                    : 'No se pudieron cargar los avisos. ${f.message}',
                style: text.support,
              ),
              Success(value: final data) when data.notifications.isEmpty => Text(
                staff
                    ? 'Todavía no se le ha enviado ningún aviso.'
                    : 'Todavía no te hemos enviado avisos de esta cita.',
                style: text.support,
              ),
              Success(value: final data) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, item) in data.notifications.indexed) ...[
                    if (i > 0) const SizedBox(height: 14),
                    _TimelineItem(item: item, technical: staff),
                  ],
                ],
              ),
            },
          );
        },
      ),
    );
  }
}

UiTone _tone(StatusType t) => switch (t) {
  StatusType.success => UiTone.success,
  StatusType.warning => UiTone.warning,
  StatusType.error => UiTone.error,
  StatusType.info => UiTone.info,
  StatusType.neutral => UiTone.neutral,
};

class _TimelineItem extends StatelessWidget {
  const _TimelineItem({required this.item, required this.technical});

  final NotificationLogItem item;

  /// El detalle técnico de un fallo sólo lo ve el personal.
  final bool technical;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final (label, type) = notificationStatusInfo(item.status);
    final whatsapp = item.channel == 'WHATSAPP';
    final details = [
      item.channelLabel,
      if (item.createdAt != null) formatNotificationTimestamp(item.createdAt),
      if (item.attempts > 1) '${item.attempts} intentos',
    ].join(' · ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UiIconBox(
          icon: whatsapp ? Icons.chat_outlined : Icons.mail_outline_rounded,
          tone: item.isFailed ? UiTone.error : UiTone.neutral,
          size: 32,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.templateLabel, style: ui.text.item.copyWith(fontSize: 14.5)),
              const SizedBox(height: 2),
              Text(details, style: ui.text.meta),
              if (technical && item.error != null && item.error!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  'Detalle técnico: ${item.error}',
                  style: ui.text.meta.copyWith(color: ui.colors.danger),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        UiStatusChip(label, tone: _tone(type)),
      ],
    );
  }
}
