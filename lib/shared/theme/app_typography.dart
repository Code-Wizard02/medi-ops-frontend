import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

/// Typography scale for MediOps design system.
///
/// Usage: `AppTypography.heading1(context)` or `AppTypography.bodyMedium(context)`.
/// All text styles should reference these tokens for consistency.
abstract final class AppTypography {
  /// Base font family: Inter via Google Fonts.
  static String? get _fontFamily => GoogleFonts.inter().fontFamily;

  // ─────────────────── Display / Hero ─────────────────────────

  static TextStyle displayLarge(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 36,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: -0.5,
        color: AppColors.of(context).textHeading,
      );

  static TextStyle displayMedium(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 30,
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: -0.3,
        color: AppColors.of(context).textHeading,
      );

  // ──────────────────── Headings ──────────────────────────────

  static TextStyle heading1(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 1.3,
        letterSpacing: -0.2,
        color: AppColors.of(context).textHeading,
      );

  static TextStyle heading2(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: AppColors.of(context).textHeading,
      );

  static TextStyle heading3(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 1.4,
        color: AppColors.of(context).textHeading,
      );

  // ──────────────────── Body ─────────────────────────────────

  static TextStyle bodyLarge(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: AppColors.of(context).textBody,
      );

  static TextStyle bodyMedium(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: AppColors.of(context).textBody,
      );

  static TextStyle bodySmall(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: AppColors.of(context).textMuted,
      );

  // ──────────────────── Labels ────────────────────────────────

  static TextStyle labelLarge(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.4,
        letterSpacing: 0.1,
        color: AppColors.of(context).textBody,
      );

  static TextStyle labelMedium(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.4,
        letterSpacing: 0.3,
        color: AppColors.of(context).textMuted,
      );

  static TextStyle labelSmall(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 1.4,
        letterSpacing: 0.5,
        color: AppColors.of(context).textMuted,
      );

  // ──────────────────── Caption / Overline ────────────────────

  static TextStyle caption(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.3,
        color: AppColors.of(context).textHint,
      );

  static TextStyle overline(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        height: 1.3,
        letterSpacing: 1.0,
        color: AppColors.of(context).textMuted,
      );

  // ──────────────────── Button Text ──────────────────────────

  static TextStyle button(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.4,
        color: AppColors.of(context).textOnPrimary,
      );

  static TextStyle buttonLarge(BuildContext context) => TextStyle(
        fontFamily: _fontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.4,
        color: AppColors.of(context).textOnPrimary,
      );
}
