import 'package:flutter/material.dart';

import '../../app/cubits/settings_state.dart';

/// Semantic color tokens for the entire MediOps application.
///
/// Usage: `AppColors.of(context).primary` or statically `AppColors.light.primary`.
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

  // ─────────────────────── Light Themes ───────────────────────

  static const _lightBlue = AppColors(
    // Brand
    primary: Color(0xFF3B6CF0),
    primaryHover: Color(0xFF2D5BE0),
    primaryPressed: Color(0xFF1E4ACE),
    primaryContainer: Color(0xFFEBF0FF),
    onPrimary: Color(0xFFFFFFFF),
    onPrimaryContainer: Color(0xFF1A2B5E),

    // Surfaces
    background: Color(0xFFF7F8FA),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFF1F3F5),
    border: Color(0xFFE5E7EB),
    borderSubtle: Color(0xFFF0F0F0),
    divider: Color(0xFFE5E7EB),

    // Text
    textHeading: Color(0xFF111827),
    textBody: Color(0xFF374151),
    textMuted: Color(0xFF6B7280),
    textHint: Color(0xFF9CA3AF),
    textOnPrimary: Color(0xFFFFFFFF),

    // Semantic
    success: Color(0xFF10B981),
    successContainer: Color(0xFFECFDF5),
    onSuccess: Color(0xFF065F46),
    warning: Color(0xFFF59E0B),
    warningContainer: Color(0xFFFFFBEB),
    onWarning: Color(0xFF92400E),
    error: Color(0xFFEF4444),
    errorContainer: Color(0xFFFEF2F2),
    onError: Color(0xFF991B1B),
    info: Color(0xFF3B82F6),
    infoContainer: Color(0xFFEFF6FF),
    onInfo: Color(0xFF1E40AF),

    // Hero
    heroGradientStart: Color(0xFFB4C8FF),
    heroGradientEnd: Color(0xFF3B6CF0),
  );

  static const _lightGreen = AppColors(
    primary: Color(0xFF10B981),
    primaryHover: Color(0xFF059669),
    primaryPressed: Color(0xFF047857),
    primaryContainer: Color(0xFFD1FAE5),
    onPrimary: Color(0xFFFFFFFF),
    onPrimaryContainer: Color(0xFF064E3B),
    background: Color(0xFFF7F8FA),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFF1F3F5),
    border: Color(0xFFE5E7EB),
    borderSubtle: Color(0xFFF0F0F0),
    divider: Color(0xFFE5E7EB),
    textHeading: Color(0xFF111827),
    textBody: Color(0xFF374151),
    textMuted: Color(0xFF6B7280),
    textHint: Color(0xFF9CA3AF),
    textOnPrimary: Color(0xFFFFFFFF),
    success: Color(0xFF10B981),
    successContainer: Color(0xFFECFDF5),
    onSuccess: Color(0xFF065F46),
    warning: Color(0xFFF59E0B),
    warningContainer: Color(0xFFFFFBEB),
    onWarning: Color(0xFF92400E),
    error: Color(0xFFEF4444),
    errorContainer: Color(0xFFFEF2F2),
    onError: Color(0xFF991B1B),
    info: Color(0xFF3B82F6),
    infoContainer: Color(0xFFEFF6FF),
    onInfo: Color(0xFF1E40AF),
    heroGradientStart: Color(0xFFA7F3D0),
    heroGradientEnd: Color(0xFF10B981),
  );

  static const _lightViolet = AppColors(
    primary: Color(0xFF8B5CF6),
    primaryHover: Color(0xFF7C3AED),
    primaryPressed: Color(0xFF6D28D9),
    primaryContainer: Color(0xFFEDE9FE),
    onPrimary: Color(0xFFFFFFFF),
    onPrimaryContainer: Color(0xFF4C1D95),
    background: Color(0xFFF7F8FA),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFF1F3F5),
    border: Color(0xFFE5E7EB),
    borderSubtle: Color(0xFFF0F0F0),
    divider: Color(0xFFE5E7EB),
    textHeading: Color(0xFF111827),
    textBody: Color(0xFF374151),
    textMuted: Color(0xFF6B7280),
    textHint: Color(0xFF9CA3AF),
    textOnPrimary: Color(0xFFFFFFFF),
    success: Color(0xFF10B981),
    successContainer: Color(0xFFECFDF5),
    onSuccess: Color(0xFF065F46),
    warning: Color(0xFFF59E0B),
    warningContainer: Color(0xFFFFFBEB),
    onWarning: Color(0xFF92400E),
    error: Color(0xFFEF4444),
    errorContainer: Color(0xFFFEF2F2),
    onError: Color(0xFF991B1B),
    info: Color(0xFF3B82F6),
    infoContainer: Color(0xFFEFF6FF),
    onInfo: Color(0xFF1E40AF),
    heroGradientStart: Color(0xFFDDD6FE),
    heroGradientEnd: Color(0xFF8B5CF6),
  );

  static const _lightOrange = AppColors(
    primary: Color(0xFFF97316),
    primaryHover: Color(0xFFEA580C),
    primaryPressed: Color(0xFFC2410C),
    primaryContainer: Color(0xFFFFEDD5),
    onPrimary: Color(0xFFFFFFFF),
    onPrimaryContainer: Color(0xFF7C2D12),
    background: Color(0xFFF7F8FA),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFF1F3F5),
    border: Color(0xFFE5E7EB),
    borderSubtle: Color(0xFFF0F0F0),
    divider: Color(0xFFE5E7EB),
    textHeading: Color(0xFF111827),
    textBody: Color(0xFF374151),
    textMuted: Color(0xFF6B7280),
    textHint: Color(0xFF9CA3AF),
    textOnPrimary: Color(0xFFFFFFFF),
    success: Color(0xFF10B981),
    successContainer: Color(0xFFECFDF5),
    onSuccess: Color(0xFF065F46),
    warning: Color(0xFFF59E0B),
    warningContainer: Color(0xFFFFFBEB),
    onWarning: Color(0xFF92400E),
    error: Color(0xFFEF4444),
    errorContainer: Color(0xFFFEF2F2),
    onError: Color(0xFF991B1B),
    info: Color(0xFF3B82F6),
    infoContainer: Color(0xFFEFF6FF),
    onInfo: Color(0xFF1E40AF),
    heroGradientStart: Color(0xFFFDBA74),
    heroGradientEnd: Color(0xFFF97316),
  );

  static AppColors getLight(ColorPalette palette) {
    switch (palette) {
      case ColorPalette.green:
        return _lightGreen;
      case ColorPalette.violet:
        return _lightViolet;
      case ColorPalette.orange:
        return _lightOrange;
      case ColorPalette.blue:
        return _lightBlue;
    }
  }

  // ─────────────────────── Dark Themes ────────────────────────

  static const _darkBlue = AppColors(
    // Brand
    primary: Color(0xFF6B8FF8),
    primaryHover: Color(0xFF5A7EE8),
    primaryPressed: Color(0xFF4A6DD8),
    primaryContainer: Color(0xFF1E2A4A),
    onPrimary: Color(0xFFFFFFFF),
    onPrimaryContainer: Color(0xFFD0DEFF),

    // Surfaces
    background: Color(0xFF0F1117),
    surface: Color(0xFF1A1D27),
    surfaceElevated: Color(0xFF22252F),
    surfaceSubtle: Color(0xFF151820),
    border: Color(0xFF2D3140),
    borderSubtle: Color(0xFF23273A),
    divider: Color(0xFF2D3140),

    // Text
    textHeading: Color(0xFFF9FAFB),
    textBody: Color(0xFFD1D5DB),
    textMuted: Color(0xFF9CA3AF),
    textHint: Color(0xFF6B7280),
    textOnPrimary: Color(0xFFFFFFFF),

    // Semantic
    success: Color(0xFF34D399),
    successContainer: Color(0xFF0D2E23),
    onSuccess: Color(0xFF6EE7B7),
    warning: Color(0xFFFBBF24),
    warningContainer: Color(0xFF2E2308),
    onWarning: Color(0xFFFDE68A),
    error: Color(0xFFF87171),
    errorContainer: Color(0xFF2D1515),
    onError: Color(0xFFFCA5A5),
    info: Color(0xFF60A5FA),
    infoContainer: Color(0xFF0D1F3C),
    onInfo: Color(0xFF93C5FD),

    // Hero
    heroGradientStart: Color(0xFF1E3A8A),
    heroGradientEnd: Color(0xFF0F1117),
  );

  static const _darkGreen = AppColors(
    primary: Color(0xFF34D399),
    primaryHover: Color(0xFF10B981),
    primaryPressed: Color(0xFF059669),
    primaryContainer: Color(0xFF064E3B),
    onPrimary: Color(0xFFFFFFFF),
    onPrimaryContainer: Color(0xFFD1FAE5),
    background: Color(0xFF0F1117),
    surface: Color(0xFF1A1D27),
    surfaceElevated: Color(0xFF22252F),
    surfaceSubtle: Color(0xFF151820),
    border: Color(0xFF2D3140),
    borderSubtle: Color(0xFF23273A),
    divider: Color(0xFF2D3140),
    textHeading: Color(0xFFF9FAFB),
    textBody: Color(0xFFD1D5DB),
    textMuted: Color(0xFF9CA3AF),
    textHint: Color(0xFF6B7280),
    textOnPrimary: Color(0xFFFFFFFF),
    success: Color(0xFF34D399),
    successContainer: Color(0xFF0D2E23),
    onSuccess: Color(0xFF6EE7B7),
    warning: Color(0xFFFBBF24),
    warningContainer: Color(0xFF2E2308),
    onWarning: Color(0xFFFDE68A),
    error: Color(0xFFF87171),
    errorContainer: Color(0xFF2D1515),
    onError: Color(0xFFFCA5A5),
    info: Color(0xFF60A5FA),
    infoContainer: Color(0xFF0D1F3C),
    onInfo: Color(0xFF93C5FD),
    heroGradientStart: Color(0xFF064E3B),
    heroGradientEnd: Color(0xFF0F1117),
  );

  static const _darkViolet = AppColors(
    primary: Color(0xFFA78BFA),
    primaryHover: Color(0xFF8B5CF6),
    primaryPressed: Color(0xFF7C3AED),
    primaryContainer: Color(0xFF4C1D95),
    onPrimary: Color(0xFFFFFFFF),
    onPrimaryContainer: Color(0xFFEDE9FE),
    background: Color(0xFF0F1117),
    surface: Color(0xFF1A1D27),
    surfaceElevated: Color(0xFF22252F),
    surfaceSubtle: Color(0xFF151820),
    border: Color(0xFF2D3140),
    borderSubtle: Color(0xFF23273A),
    divider: Color(0xFF2D3140),
    textHeading: Color(0xFFF9FAFB),
    textBody: Color(0xFFD1D5DB),
    textMuted: Color(0xFF9CA3AF),
    textHint: Color(0xFF6B7280),
    textOnPrimary: Color(0xFFFFFFFF),
    success: Color(0xFF34D399),
    successContainer: Color(0xFF0D2E23),
    onSuccess: Color(0xFF6EE7B7),
    warning: Color(0xFFFBBF24),
    warningContainer: Color(0xFF2E2308),
    onWarning: Color(0xFFFDE68A),
    error: Color(0xFFF87171),
    errorContainer: Color(0xFF2D1515),
    onError: Color(0xFFFCA5A5),
    info: Color(0xFF60A5FA),
    infoContainer: Color(0xFF0D1F3C),
    onInfo: Color(0xFF93C5FD),
    heroGradientStart: Color(0xFF4C1D95),
    heroGradientEnd: Color(0xFF0F1117),
  );

  static const _darkOrange = AppColors(
    primary: Color(0xFFFB923C),
    primaryHover: Color(0xFFF97316),
    primaryPressed: Color(0xFFEA580C),
    primaryContainer: Color(0xFF7C2D12),
    onPrimary: Color(0xFFFFFFFF),
    onPrimaryContainer: Color(0xFFFFEDD5),
    background: Color(0xFF0F1117),
    surface: Color(0xFF1A1D27),
    surfaceElevated: Color(0xFF22252F),
    surfaceSubtle: Color(0xFF151820),
    border: Color(0xFF2D3140),
    borderSubtle: Color(0xFF23273A),
    divider: Color(0xFF2D3140),
    textHeading: Color(0xFFF9FAFB),
    textBody: Color(0xFFD1D5DB),
    textMuted: Color(0xFF9CA3AF),
    textHint: Color(0xFF6B7280),
    textOnPrimary: Color(0xFFFFFFFF),
    success: Color(0xFF34D399),
    successContainer: Color(0xFF0D2E23),
    onSuccess: Color(0xFF6EE7B7),
    warning: Color(0xFFFBBF24),
    warningContainer: Color(0xFF2E2308),
    onWarning: Color(0xFFFDE68A),
    error: Color(0xFFF87171),
    errorContainer: Color(0xFF2D1515),
    onError: Color(0xFFFCA5A5),
    info: Color(0xFF60A5FA),
    infoContainer: Color(0xFF0D1F3C),
    onInfo: Color(0xFF93C5FD),
    heroGradientStart: Color(0xFF7C2D12),
    heroGradientEnd: Color(0xFF0F1117),
  );

  static AppColors getDark(ColorPalette palette) {
    switch (palette) {
      case ColorPalette.green:
        return _darkGreen;
      case ColorPalette.violet:
        return _darkViolet;
      case ColorPalette.orange:
        return _darkOrange;
      case ColorPalette.blue:
        return _darkBlue;
    }
  }

  // ─────────────────────── Helpers ────────────────────────

  /// Retrieve [AppColors] from the nearest [Theme].
  static AppColors of(BuildContext context) {
    return Theme.of(context).extension<AppColors>() ?? AppColors._lightBlue;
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