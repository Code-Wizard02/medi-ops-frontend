import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_typography.dart';

/// Reusable layout for form-centric pages (onboarding, create org, etc.).
///
/// Renders: centered + constrained content with hero icon, title,
/// subtitle, form body, and action footer.
class FormPageLayout extends StatelessWidget {
  const FormPageLayout({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.children,
    this.maxWidth = AppDimensions.maxWidthForm,
    this.actionButton,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget> children;
  final double maxWidth;
  final Widget? actionButton;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SingleChildScrollView(
          padding: AppDimensions.paddingPage,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Hero Icon ──
              Container(
                width: AppDimensions.iconHero + AppDimensions.space24,
                height: AppDimensions.iconHero + AppDimensions.space24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: AppDimensions.borderRadiusXl,
                ),
                child: Icon(
                  icon,
                  size: AppDimensions.iconHero,
                  color: colors.primary,
                ),
              ),
              AppDimensions.gap24,

              // ── Title ──
              Text(
                title,
                style: AppTypography.heading1(context),
              ),
              AppDimensions.gap8,

              // ── Subtitle ──
              Text(
                subtitle,
                style: AppTypography.bodyMedium(context).copyWith(
                  color: colors.textMuted,
                ),
              ),
              AppDimensions.gap32,

              // ── Form Fields ──
              ...children,

              // ── Action Button ──
              if (actionButton != null) ...[
                AppDimensions.gap32,
                actionButton!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
