import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';

/// Google Sign-In button styled for MediOps design system.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return ShadButton.outline(
      onPressed: onPressed,
      size: ShadButtonSize.lg,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/images/google_logo.png',
            height: AppDimensions.iconLg,
            width: AppDimensions.iconLg,
            errorBuilder: (context, error, stackTrace) => Icon(
              LucideIcons.globe,
              size: AppDimensions.iconLg,
              color: colors.textBody,
            ),
          ),
          AppDimensions.hGap8,
          Text(
            'Google',
            style: AppTypography.labelLarge(context),
          ),
        ],
      ),
    );
  }
}