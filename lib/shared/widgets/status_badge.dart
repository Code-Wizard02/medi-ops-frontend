import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';

/// Semantic status badge for visual state indicators.
///
/// Usage: `StatusBadge(label: 'Active', type: StatusType.success)`
enum StatusType { success, warning, error, info, neutral }

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.type = StatusType.neutral,
    this.showDot = true,
  });

  final String label;
  final StatusType type;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final (bgColor, fgColor) = _resolveColors(colors);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.space10,
        vertical: AppDimensions.space4,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: fgColor,
                shape: BoxShape.circle,
              ),
            ),
            AppDimensions.hGap4,
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: fgColor,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  (Color bg, Color fg) _resolveColors(AppColors colors) {
    return switch (type) {
      StatusType.success => (colors.successContainer, colors.onSuccess),
      StatusType.warning => (colors.warningContainer, colors.onWarning),
      StatusType.error => (colors.errorContainer, colors.onError),
      StatusType.info => (colors.infoContainer, colors.onInfo),
      StatusType.neutral => (colors.surfaceSubtle, colors.textMuted),
    };
  }
}
