import 'package:flutter/material.dart';
import 'package:flutter_ui_theme/flutter_ui_theme.dart';

import '../../app/cubits/settings_state.dart';
import '../../ui/clinic_theme.dart';

/// Semantic color tokens for the entire MediOps application.
///
/// Usage: `AppColors.of(context).primary`. Derivados del tema clínico ([AppColors.fromUi]).
/// All UI code MUST use these tokens instead of hardcoded Color values.
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    // ── Brand ──
    required this.primary,
    required this.primaryHover,
    required this.primaryPressed,
    required this.primaryContainer,
    required this.onPrimary,
    required this.onPrimaryContainer,

    // ── Surfaces ──
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceSubtle,
    required this.border,
    required this.borderSubtle,
    required this.divider,

    // ── Text ──
    required this.textHeading,
    required this.textBody,
    required this.textMuted,
    required this.textHint,
    required this.textOnPrimary,

    // ── Semantic States ──
    required this.success,
    required this.successContainer,
    required this.onSuccess,
    required this.warning,
    required this.warningContainer,
    required this.onWarning,
    required this.error,
    required this.errorContainer,
    required this.onError,
    required this.info,
    required this.infoContainer,
    required this.onInfo,

    // ── Hero/Gradients ──
    required this.heroGradientStart,
    required this.heroGradientEnd,
  });

  // ── Brand ──
  final Color primary;
  final Color primaryHover;
  final Color primaryPressed;
  final Color primaryContainer;
  final Color onPrimary;
  final Color onPrimaryContainer;

  // ── Surfaces ──
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceSubtle;
  final Color border;
  final Color borderSubtle;
  final Color divider;

  // ── Text ──
  final Color textHeading;
  final Color textBody;
  final Color textMuted;
  final Color textHint;
  final Color textOnPrimary;

  // ── Semantic States ──
  final Color success;
  final Color successContainer;
  final Color onSuccess;
  final Color warning;
  final Color warningContainer;
  final Color onWarning;
  final Color error;
  final Color errorContainer;
  final Color onError;
  final Color info;
  final Color infoContainer;
  final Color onInfo;

  // ── Hero/Gradients ──
  final Color heroGradientStart;
  final Color heroGradientEnd;

  // ───────────────── Desde el tema clínico (flutter_ui_theme) ─────────────────

  /// Traduce los tokens de `flutter_ui_theme` a los de la app, para que toda pantalla
  /// que lee [AppColors] tome la marca clínica sin reescribirse. Los contenedores se
  /// mezclan sobre `surface` para que sigan siendo opacos.
  factory AppColors.fromUi(UiColors c, {required bool dark}) {
    Color over(Color tint) => Color.alphaBlend(tint, c.surface);
    Color soft(Color color) => over(color.withValues(alpha: dark ? 0.16 : 0.10));
    return AppColors(
      primary: c.primary,
      primaryHover: c.primaryDeep,
      primaryPressed: c.primaryDeep,
      primaryContainer: over(c.primarySoft),
      onPrimary: c.onPrimary,
      onPrimaryContainer: dark ? c.primary : c.primaryDeep,
      background: c.background,
      surface: c.surface,
      surfaceElevated: c.surface,
      surfaceSubtle: c.surfaceAlt,
      border: c.border,
      borderSubtle: Color.lerp(c.border, c.surface, 0.5)!,
      divider: c.border,
      textHeading: c.text,
      textBody: Color.lerp(c.text, c.textSecondary, 0.35)!,
      textMuted: c.textSecondary,
      textHint: c.textTertiary,
      textOnPrimary: c.onPrimary,
      success: c.success,
      successContainer: soft(c.success),
      onSuccess: c.success,
      warning: c.warning,
      warningContainer: soft(c.warning),
      onWarning: c.warning,
      error: c.danger,
      errorContainer: soft(c.danger),
      onError: c.danger,
      info: c.info,
      infoContainer: soft(c.info),
      onInfo: c.info,
      heroGradientStart: dark ? c.surfaceAlt : c.accentAlt,
      heroGradientEnd: dark ? c.background : c.primary,
    );
  }

  static AppColors getLight(ColorPalette palette) =>
      AppColors.fromUi(clinicTheme(palette, Brightness.light).colors, dark: false);

  static AppColors getDark(ColorPalette palette) =>
      AppColors.fromUi(clinicTheme(palette, Brightness.dark).colors, dark: true);

  static final _fallback = AppColors.fromUi(clinicColorsLight, dark: false);

  static AppColors of(BuildContext context) {
    return Theme.of(context).extension<AppColors>() ?? _fallback;
  }

  @override
  AppColors copyWith({
    Color? primary,
    Color? primaryHover,
    Color? primaryPressed,
    Color? primaryContainer,
    Color? onPrimary,
    Color? onPrimaryContainer,
    Color? background,
    Color? surface,
    Color? surfaceElevated,
    Color? surfaceSubtle,
    Color? border,
    Color? borderSubtle,
    Color? divider,
    Color? textHeading,
    Color? textBody,
    Color? textMuted,
    Color? textHint,
    Color? textOnPrimary,
    Color? success,
    Color? successContainer,
    Color? onSuccess,
    Color? warning,
    Color? warningContainer,
    Color? onWarning,
    Color? error,
    Color? errorContainer,
    Color? onError,
    Color? info,
    Color? infoContainer,
    Color? onInfo,
    Color? heroGradientStart,
    Color? heroGradientEnd,
  }) {
    return AppColors(
      primary: primary ?? this.primary,
      primaryHover: primaryHover ?? this.primaryHover,
      primaryPressed: primaryPressed ?? this.primaryPressed,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimary: onPrimary ?? this.onPrimary,
      onPrimaryContainer: onPrimaryContainer ?? this.onPrimaryContainer,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      border: border ?? this.border,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      divider: divider ?? this.divider,
      textHeading: textHeading ?? this.textHeading,
      textBody: textBody ?? this.textBody,
      textMuted: textMuted ?? this.textMuted,
      textHint: textHint ?? this.textHint,
      textOnPrimary: textOnPrimary ?? this.textOnPrimary,
      success: success ?? this.success,
      successContainer: successContainer ?? this.successContainer,
      onSuccess: onSuccess ?? this.onSuccess,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarning: onWarning ?? this.onWarning,
      error: error ?? this.error,
      errorContainer: errorContainer ?? this.errorContainer,
      onError: onError ?? this.onError,
      info: info ?? this.info,
      infoContainer: infoContainer ?? this.infoContainer,
      onInfo: onInfo ?? this.onInfo,
      heroGradientStart: heroGradientStart ?? this.heroGradientStart,
      heroGradientEnd: heroGradientEnd ?? this.heroGradientEnd,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      primary: Color.lerp(primary, other.primary, t)!,
      primaryHover: Color.lerp(primaryHover, other.primaryHover, t)!,
      primaryPressed: Color.lerp(primaryPressed, other.primaryPressed, t)!,
      primaryContainer:
          Color.lerp(primaryContainer, other.primaryContainer, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      onPrimaryContainer:
          Color.lerp(onPrimaryContainer, other.onPrimaryContainer, t)!,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      textHeading: Color.lerp(textHeading, other.textHeading, t)!,
      textBody: Color.lerp(textBody, other.textBody, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textHint: Color.lerp(textHint, other.textHint, t)!,
      textOnPrimary: Color.lerp(textOnPrimary, other.textOnPrimary, t)!,
      success: Color.lerp(success, other.success, t)!,
      successContainer:
          Color.lerp(successContainer, other.successContainer, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer:
          Color.lerp(warningContainer, other.warningContainer, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      error: Color.lerp(error, other.error, t)!,
      errorContainer: Color.lerp(errorContainer, other.errorContainer, t)!,
      onError: Color.lerp(onError, other.onError, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoContainer: Color.lerp(infoContainer, other.infoContainer, t)!,
      onInfo: Color.lerp(onInfo, other.onInfo, t)!,
      heroGradientStart:
          Color.lerp(heroGradientStart, other.heroGradientStart, t)!,
      heroGradientEnd: Color.lerp(heroGradientEnd, other.heroGradientEnd, t)!,
    );
  }
}