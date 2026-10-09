import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_typography.dart';

/// Semantic severity of an [AppAlertBanner].
enum AppAlertVariant { error, warning, info, success }

/// Inline feedback banner of the MediOps design system.
///
/// Replaces ad-hoc `Container(color: errorContainer, ...)` blocks so every
/// alert in the app shares the same spacing, iconography and color tokens.
class AppAlertBanner extends StatelessWidget {
  const AppAlertBanner({
    super.key,
    required this.message,
    this.variant = AppAlertVariant.error,
  });

  const AppAlertBanner.error(this.message, {super.key})
      : variant = AppAlertVariant.error;

  const AppAlertBanner.warning(this.message, {super.key})
      : variant = AppAlertVariant.warning;

  const AppAlertBanner.info(this.message, {super.key})
      : variant = AppAlertVariant.info;

  const AppAlertBanner.success(this.message, {super.key})
      : variant = AppAlertVariant.success;

  final String message;
  final AppAlertVariant variant;

  @override
  Widget build(BuildContext context) {
    final (:background, :accent, :foreground, :icon) =
        _resolveStyle(AppColors.of(context));

    return Container(
      padding: AppDimensions.paddingCardCompact,
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Row(
        children: [
          Icon(icon, size: AppDimensions.iconSm, color: accent),
          AppDimensions.hGap8,
          Expanded(
            child: Text(
              message,
              style: AppTypography.bodySmall(context).copyWith(
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }

  ({Color background, Color accent, Color foreground, IconData icon})
      _resolveStyle(AppColors colors) {
    return switch (variant) {
      AppAlertVariant.error => (
          background: colors.errorContainer,
          accent: colors.error,
          foreground: colors.onError,
          icon: LucideIcons.alertCircle,
        ),
      AppAlertVariant.warning => (
          background: colors.warningContainer,
          accent: colors.warning,
          foreground: colors.onWarning,
          icon: LucideIcons.alertTriangle,
        ),
      AppAlertVariant.info => (
          background: colors.infoContainer,
          accent: colors.info,
          foreground: colors.onInfo,
          icon: LucideIcons.info,
        ),
      AppAlertVariant.success => (
          background: colors.successContainer,
          accent: colors.success,
          foreground: colors.onSuccess,
          icon: LucideIcons.checkCircle,
        ),
    };
  }
}