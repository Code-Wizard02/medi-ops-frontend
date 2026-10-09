import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';

/// Square, tinted container that frames a single icon (page hero icons).
///
/// The badge does not align itself: wrap it in [Align] when placed inside a
/// parent that imposes tight cross-axis constraints (e.g. a stretched Column
/// or a ListView), otherwise it will be stretched to the full width.
class AppIconBadge extends StatelessWidget {
  const AppIconBadge({
    super.key,
    required this.icon,
    this.size = AppDimensions.iconHero,
    this.iconSize = AppDimensions.iconXl,
  });

  final IconData icon;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: AppDimensions.borderRadiusXl,
      ),
      child: Icon(icon, size: iconSize, color: colors.primary),
    );
  }
}