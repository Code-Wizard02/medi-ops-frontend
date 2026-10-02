import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';

/// Unified loading indicators for MediOps.
///
/// Provides both a spinner-based loader and a shimmer skeleton placeholder.
class AppLoading extends StatelessWidget {
  const AppLoading({
    super.key,
    this.size = 24,
    this.strokeWidth = 2.5,
    this.color,
    this.message,
  });

  final double size;
  final double strokeWidth;
  final Color? color;
  final String? message;

  /// Full-page centered loading spinner.
  const AppLoading.page({super.key, this.message})
      : size = 32,
        strokeWidth = 3,
        color = null;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final effectiveColor = color ?? colors.primary;

    final spinner = SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
        strokeWidth: strokeWidth,
        color: effectiveColor,
        strokeCap: StrokeCap.round,
      ),
    );

    if (message == null) return Center(child: spinner);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          spinner,
          AppDimensions.gap16,
          Text(
            message!,
            style: TextStyle(
              fontSize: 14,
              color: colors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Shimmer skeleton placeholder for content loading states.
class AppSkeleton extends StatelessWidget {
  const AppSkeleton({
    super.key,
    this.width,
    this.height = 16,
    this.borderRadius,
  });

  /// Skeleton that mimics a card.
  const AppSkeleton.card({super.key})
      : width = double.infinity,
        height = 120,
        borderRadius = AppDimensions.radiusLg;

  /// Skeleton for a line of text.
  const AppSkeleton.line({super.key, this.width = 200})
      : height = 14,
        borderRadius = AppDimensions.radiusSm;

  final double? width;
  final double height;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Shimmer.fromColors(
      baseColor: colors.surfaceSubtle,
      highlightColor: colors.surface,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(
            borderRadius ?? AppDimensions.radiusSm,
          ),
        ),
      ),
    );
  }
}
