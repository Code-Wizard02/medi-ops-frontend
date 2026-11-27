import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../components/notification_preferences_section.dart';

/// Página dedicada de preferencias de notificación y consentimiento de WhatsApp
/// (`/notificaciones/preferencias`, HU-043, HU-044, AP-104).
class NotificationPreferencesPage extends StatelessWidget {
  const NotificationPreferencesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: colors.textHeading),
          onPressed: () => context.canPop() ? context.pop() : context.go('/profile'),
        ),
        title: Text('Notificaciones y WhatsApp', style: AppTypography.heading3(context)),
      ),
      body: SingleChildScrollView(
        padding: AppDimensions.paddingPage,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Administra cómo quieres recibir avisos de tu cuenta. Las preferencias específicas '
              'de tu expediente de paciente o de tus representados también pueden ajustarse desde '
              'sus fichas.',
              style: muted,
            ),
            AppDimensions.gap16,
            NotificationPreferencesSection.user(),
          ],
        ),
      ),
    );
  }
}
