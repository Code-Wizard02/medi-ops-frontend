import 'package:flutter/widgets.dart';

import 'ui_colors.dart';

/// Semantic tone of a status, notice, avatar or icon box. Each tone resolves to
/// a foreground color and a soft container color.
///
/// The containers are the foreground tint laid over `UiColors.surface`
/// (10 % on light, 16 % on dark), so they stay opaque and readable.
enum UiTone {
  success,
  warning,
  error,
  info,
  neutral,

  /// Brand color (`UiColors.primary`).
  brand;

  /// Foreground: text, icon or dot.
  Color foreground(UiColors c) => switch (this) {
    UiTone.success => c.success,
    UiTone.warning => c.warning,
    UiTone.error => c.danger,
    UiTone.info => c.info,
    UiTone.neutral => c.textSecondary,
    UiTone.brand => c.primary,
  };

  /// Soft opaque background to put [foreground] on.
  Color container(UiColors c) {
    Color soft(Color color) =>
        Color.alphaBlend(color.withValues(alpha: c.isDark ? 0.16 : 0.10), c.surface);
    return switch (this) {
      UiTone.success => soft(c.success),
      UiTone.warning => soft(c.warning),
      UiTone.error => soft(c.danger),
      UiTone.info => soft(c.info),
      UiTone.neutral => c.surfaceAlt,
      UiTone.brand => Color.alphaBlend(c.primarySoft, c.surface),
    };
  }

  /// Card border tinted with this tone (35 % over the normal border).
  Color border(UiColors c) => Color.lerp(c.border, foreground(c), 0.35)!;
}

/// Hairline between rows (the normal border halfway to the surface).
Color uiSubtleBorder(UiColors c) => Color.lerp(c.border, c.surface, 0.5)!;

/// Body text color: between `text` and `textSecondary`.
Color uiBodyText(UiColors c) => Color.lerp(c.text, c.textSecondary, 0.35)!;
