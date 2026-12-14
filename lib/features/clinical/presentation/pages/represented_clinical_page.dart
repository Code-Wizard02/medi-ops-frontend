import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../patients/domain/patient_models.dart' show Guardian;
import '../components/subject_clinical_section.dart';
import '../components/vitals_widgets.dart';
import '../../../prescriptions/presentation/components/subject_prescriptions_section.dart';
import '../../../panic/presentation/components/panic_section.dart';
import '../../../notifications/presentation/components/notification_preferences_section.dart';

/// Expediente y accesos de un representado (HU-019, HU-020).
///
/// El historial y los signos vitales exigen `viewHistory`, registrar una toma
/// `recordVitals` y resolver accesos `approveDoctorAccess`; la API
/// lo vuelve a comprobar en cada petición (AP-48). Sin la representación a mano (por
/// ejemplo, al recargar), se muestran ambas secciones y el servidor decide.
class RepresentedClinicalPage extends StatelessWidget {
  const RepresentedClinicalPage({super.key, required this.patientId, this.guardian});

  final String patientId;
  final Guardian? guardian;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final actions = guardian?.enabledActions;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: colors.textHeading),
          onPressed: () => context.canPop() ? context.pop() : context.go('/profile/represented'),
        ),
        title: Text(
          guardian?.patientName.isNotEmpty ?? false ? guardian!.patientName : 'Representado',
          style: AppTypography.heading3(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: AppDimensions.paddingPage,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (actions == null || actions.contains('viewHistory')) ...[
              SubjectVitalsSection(
                patientId: patientId,
                canRecord: actions == null || actions.contains('recordVitals'),
              ),
              AppDimensions.gap16,
            ],
            if (actions == null || actions.contains('viewPrescriptions')) ...[
              SubjectPrescriptionsSection(patientId: patientId),
              AppDimensions.gap16,
            ],
            SubjectClinicalSection(
              patientId: patientId,
              patientName: guardian?.patientName,
              showHistory: actions == null || actions.contains('viewHistory'),
              showAccess: actions == null || actions.contains('approveDoctorAccess'),
            ),
            // HU-043/044 (AP-104): preferencias de notificación si tiene receiveNotifications.
            if (actions == null || actions.contains('receiveNotifications')) ...[
              AppDimensions.gap16,
              NotificationPreferencesSection.represented(
                patientId: patientId,
                patientName: guardian?.patientName,
              ),
            ],
            // HU-041: activar con raisePanicAlert; ver también con receiveNotifications.
            if (actions == null ||
                actions.contains('raisePanicAlert') ||
                actions.contains('receiveNotifications')) ...[
              AppDimensions.gap16,
              PanicSection(patientId: patientId),
            ],
          ],
        ),
      ),
    );
  }
}
