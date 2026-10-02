import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';

/// Styled card matching MediOps design system (Astra/Lynk style).
///
/// Features: no elevation, subtle border, consistent radius and padding.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.isSelected = false,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    final decoration = BoxDecoration(
      color: colors.surface,
      borderRadius: AppDimensions.borderRadiusLg,
      border: Border.all(
        color: isSelected ? colors.primary : colors.border,
        width: isSelected ? 2 : 1,
      ),
    );

    final content = Container(
      padding: padding ?? AppDimensions.paddingCard,
      decoration: decoration,
      child: child,
    );

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppDimensions.borderRadiusLg,
          hoverColor: colors.primary.withValues(alpha: 0.04),
          splashColor: colors.primary.withValues(alpha: 0.08),
          child: content,
        ),
      );
    }

    return content;
  }
}
