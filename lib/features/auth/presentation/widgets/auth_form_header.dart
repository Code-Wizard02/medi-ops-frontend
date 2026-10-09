import 'package:flutter/material.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_icon_badge.dart';

class AuthFormHeader extends StatelessWidget {
  const AuthFormHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon,
    this.centered = false,
  });

  final String title;
  final String subtitle;
  final IconData? icon;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final textAlign = centered ? TextAlign.center : TextAlign.start;
    final AlignmentGeometry iconAlignment =
        centered ? Alignment.center : AlignmentDirectional.centerStart;
    final headerIcon = icon;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (headerIcon != null) ...[
          Align(
            alignment: iconAlignment,
            child: AppIconBadge(icon: headerIcon),
          ),
          AppDimensions.gap24,
        ],
        Text(
          title,
          style: AppTypography.heading1(context),
          textAlign: textAlign,
        ),
        AppDimensions.gap8,
        Text(
          subtitle,
          style: AppTypography.bodyMedium(context).copyWith(
            color: AppColors.of(context).textMuted,
          ),
          textAlign: textAlign,
        ),
      ],
    );
  }
}