import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Typography scale for MediOps design system. Títulos, etiquetas y botones usan
/// w700, el peso «strong» de flutter_ui_theme.
///
/// Usage: `AppTypography.heading1(context)` or `AppTypography.bodyMedium(context)`.
/// All text styles should reference these tokens for consistency.
abstract final class AppTypography {
  /// Nunito, la fuente que trae `flutter_ui_theme` (no se descarga de Google Fonts).
  /// Va con `package`, igual que el tema: con la ruta `packages/…` escrita a mano,
  /// al mezclarse con el estilo base el prefijo se duplicaba y se veía Roboto.
  static const String _fontFamily = 'Nunito';
  static const String _package = 'flutter_ui_theme';

  // ─────────────────── Display / Hero ─────────────────────────

  static TextStyle displayLarge(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 36,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: -0.5,
        color: AppColors.of(context).textHeading,
      );

  static TextStyle displayMedium(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 30,
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: -0.3,
        color: AppColors.of(context).textHeading,
      );

  // ──────────────────── Headings ──────────────────────────────

  static TextStyle heading1(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 1.3,
        letterSpacing: -0.2,
        color: AppColors.of(context).textHeading,
      );

  static TextStyle heading2(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        height: 1.35,
        color: AppColors.of(context).textHeading,
      );

  static TextStyle heading3(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        height: 1.4,
        color: AppColors.of(context).textHeading,
      );

  // ──────────────────── Body ─────────────────────────────────

  static TextStyle bodyLarge(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: AppColors.of(context).textBody,
      );

  static TextStyle bodyMedium(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: AppColors.of(context).textBody,
      );

  static TextStyle bodySmall(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: AppColors.of(context).textMuted,
      );

  // ──────────────────── Labels ────────────────────────────────

  static TextStyle labelLarge(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 14,
        fontWeight: FontWeight.w700,
        height: 1.4,
        letterSpacing: 0.1,
        color: AppColors.of(context).textBody,
      );

  static TextStyle labelMedium(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.4,
        letterSpacing: 0.3,
        color: AppColors.of(context).textMuted,
      );

  static TextStyle labelSmall(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 1.4,
        letterSpacing: 0.5,
        color: AppColors.of(context).textMuted,
      );

  // ──────────────────── Caption / Overline ────────────────────

  static TextStyle caption(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.3,
        color: AppColors.of(context).textHint,
      );

  static TextStyle overline(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        height: 1.3,
        letterSpacing: 1.0,
        color: AppColors.of(context).textMuted,
      );

  // ──────────────────── Button Text ──────────────────────────

  static TextStyle button(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 14,
        fontWeight: FontWeight.w700,
        height: 1.4,
        color: AppColors.of(context).textOnPrimary,
      );

  static TextStyle buttonLarge(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        package: _package,
        fontSize: 16,
        fontWeight: FontWeight.w700,
        height: 1.4,
        color: AppColors.of(context).textOnPrimary,
      );
}