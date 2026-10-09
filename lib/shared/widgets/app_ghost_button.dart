import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_typography.dart';
import 'app_loading.dart';

/// Low-emphasis action rendered as `icon + label`, with an optional
/// in-place spinner for asynchronous secondary actions.
class AppGhostButton extends StatelessWidget {
  const AppGhostButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color,
    this.isLoading = false,
  });

  static const double _spinnerSize = 20;

  final IconData icon;
  final String label;

  /// Passing `null` renders the button in its disabled state.
  final VoidCallback? onPressed;

  /// Tint for icon and label. Defaults to the muted text token.
  final Color? color;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? AppColors.of(context).textMuted;

    return ShadButton.ghost(
      onPressed: onPressed,
      child: isLoading
          ? const AppLoading(size: _spinnerSize)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: AppDimensions.iconSm, color: effectiveColor),
                AppDimensions.hGap4,
                Text(
                  label,
                  style: AppTypography.bodyMedium(context).copyWith(
                    color: effectiveColor,
                  ),
                ),
              ],
            ),
    );
  }
}