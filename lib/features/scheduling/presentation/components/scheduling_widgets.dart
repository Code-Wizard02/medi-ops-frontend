import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../domain/scheduling_models.dart';

export 'booking_screen.dart' show BookingInput, BookingScreen, PatientFinder, SlotLoader;

class AppointmentStatusBadge extends StatelessWidget {
  const AppointmentStatusBadge(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, type) = appointmentStatusLabels[status] ?? (status, StatusType.neutral);
    return StatusBadge(label: label, type: type, showDot: false);
  }
}

/// Recuadro con borde y título, como las secciones de la ficha.
class SchedulingCard extends StatelessWidget {
  const SchedulingCard({
    super.key,
    required this.title,
    required this.child,
    this.icon = LucideIcons.calendarDays,
    this.action,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget? action;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: colors.primary),
              AppDimensions.hGap8,
              Expanded(child: Text(title, style: AppTypography.labelLarge(context))),
              ?action,
            ],
          ),
          if (subtitle != null) ...[
            AppDimensions.gap4,
            Text(
              subtitle!,
              style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted),
            ),
          ],
          AppDimensions.gap12,
          child,
        ],
      ),
    );
  }
}

/// Una cita en una lista: hora, estado y lo que aporte el contexto.
class AppointmentTile extends StatelessWidget {
  const AppointmentTile({
    super.key,
    required this.appointment,
    this.showDate = true,
    this.showPatient = false,
    this.showDoctor = true,
    this.showOrganization = false,
    this.onTap,
    this.trailing,
  });

  final Appointment appointment;
  final bool showDate;
  final bool showPatient;
  final bool showDoctor;
  final bool showOrganization;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final a = appointment;
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final cancelled = a.status == 'CANCELLED';
    final details = [
      a.serviceName,
      modalityLabels[a.modality] ?? a.modality,
      if (showDoctor) a.doctorLabel,
      if (showOrganization && (a.organizationName ?? '').isNotEmpty) a.organizationName!,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppDimensions.borderRadiusMd,
          child: Container(
            padding: const EdgeInsets.all(AppDimensions.space12),
            decoration: BoxDecoration(
              border: Border.all(color: colors.border),
              borderRadius: AppDimensions.borderRadiusMd,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 64,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.time,
                        style: AppTypography.labelLarge(
                          context,
                        ).copyWith(decoration: cancelled ? TextDecoration.lineThrough : null),
                      ),
                      Text(a.endTime, style: muted),
                    ],
                  ),
                ),
                AppDimensions.hGap8,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showDate)
                        Text(formatDay(a.date), style: AppTypography.labelMedium(context)),
                      if (showPatient)
                        Text(
                          a.patientName.isNotEmpty ? a.patientName : a.patientId,
                          style: AppTypography.labelMedium(context),
                        ),
                      Text(details, style: muted),
                      AppDimensions.gap4,
                      AppointmentStatusBadge(a.status),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════ detalle para el personal ═════════════════════════
/// Qué puede hacer quien abre la cita (HU-033, §9.14). El servidor lo vuelve a validar.
class AppointmentPermissions {
  const AppointmentPermissions({required this.manages, required this.isOwnDoctor});

  final bool manages;
  final bool isOwnDoctor;

  List<(String, String)> actionsFor(Appointment a) {
    final out = <(String, String)>[];
    if (a.status == 'SCHEDULED' && (manages || isOwnDoctor)) out.add(('CONFIRM', 'Confirmar'));
    if (a.status == 'CONFIRMED' && (manages || isOwnDoctor)) out.add(('CHECK_IN', 'Pasar a sala'));
    if ((a.status == 'CONFIRMED' || a.status == 'IN_ROOM') && isOwnDoctor) {
      out.add(('ATTEND', 'Marcar atendida'));
    }
    if ((a.status == 'SCHEDULED' || a.status == 'CONFIRMED') && (manages || isOwnDoctor)) {
      out.add(('NO_SHOW', 'No asistió'));
    }
    return out;
  }
}

/// Avisa el resultado de una operación sobre una cita y dice si salió bien.
bool notifyAppointment(BuildContext context, AppResult<Object?> result, String ok) {
  switch (result) {
    case Success():
      toast(context, ok);
      return true;
    case FailureResult(failure: final f):
      toast(context, f.message, error: true);
      return false;
  }
}

String bookedMessage(Appointment a) => switch (a.status) {
  'PENDING_PAYMENT' => 'Cita agendada. Queda con pago pendiente.',
  'SCHEDULED' => 'Cita agendada. Falta que la clínica la confirme.',
  _ => 'Cita confirmada para el ${formatDay(a.date, weekday: false)} a las ${a.time}.',
};
