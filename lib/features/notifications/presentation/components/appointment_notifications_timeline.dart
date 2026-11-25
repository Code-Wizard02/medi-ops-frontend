import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../domain/notifications_models.dart';
import '../../infrastructure/notifications_repository.dart';
import 'notification_status_badge.dart';

/// Línea de tiempo de notificaciones y recordatorios de una cita (HU-044, HU-045, AP-103).
///
/// Funciona tanto en la vista de personal (`/organizations/{o}/appointments/{a}/notifications`)
/// como en la vista de paciente o tutor (`/users/me/patient/...` o `/users/me/represented/{p}/...`).
/// Muestra únicamente metadatos minimizados (canal, plantilla, estado, intentos y fechas).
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
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space12),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.bellRing, size: 16, color: colors.primary),
              AppDimensions.hGap8,
              Expanded(
                child: Text('Avisos y recordatorios', style: AppTypography.labelMedium(context)),
              ),
              ShadButton.ghost(
                size: ShadButtonSize.sm,
                onPressed: _reload,
                child: const Icon(LucideIcons.refreshCw, size: 14),
              ),
            ],
          ),
          AppDimensions.gap4,
          Text(
            'Seguimiento minimizado de envíos por correo y WhatsApp para esta cita.',
            style: muted,
          ),
          AppDimensions.gap8,
          FutureBuilder<AppResult<AppointmentNotifications>>(
            future: _future,
            builder: (context, snapshot) => switch (snapshot.connectionState == ConnectionState.done
                ? snapshot.data
                : null) {
              null => const Padding(
                  padding: EdgeInsets.all(AppDimensions.space8),
                  child: Center(child: CircularProgressIndicator()),
                ),
              FailureResult(failure: final f) => Text(
                  f is NotificationsFailure && f.isCapabilityDenied
                      ? 'No tienes permiso para consultar los avisos de esta cita.'
                      : f.message,
                  style: muted,
                ),
              Success(value: final data) when data.notifications.isEmpty => Text(
                  'Sin notificaciones registradas para esta cita todavía.',
                  style: muted,
                ),
              Success(value: final data) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final item in data.notifications) _TimelineItem(item: item),
                  ],
                ),
            },
          ),
        ],
      ),
    );
  }
}

class _TimelineItem extends StatelessWidget {
  const _TimelineItem({required this.item});

  final NotificationLogItem item;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final timestamps = [
      if (item.createdAt != null) 'Creado ${formatNotificationTimestamp(item.createdAt)}',
      if (item.finalizedAt != null) 'Actualizado ${formatNotificationTimestamp(item.finalizedAt)}',
      if (item.attempts > 1) '${item.attempts} intentos',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Icon(
              Icons.circle,
              size: 8,
              color: item.isFailed ? colors.error : colors.primary,
            ),
          ),
          AppDimensions.hGap8,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppDimensions.space8,
                  runSpacing: AppDimensions.space4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(item.templateLabel, style: AppTypography.labelMedium(context)),
                    NotificationChannelChip(item.channel),
                    NotificationStatusBadge(item.status),
                  ],
                ),
                if (timestamps.isNotEmpty) ...[
                  AppDimensions.gap4,
                  Text(timestamps, style: muted),
                ],
                if (item.error != null && item.error!.isNotEmpty) ...[
                  AppDimensions.gap4,
                  Text(
                    'Detalle técnico: ${item.error}',
                    style: muted.copyWith(color: colors.error),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
