import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'app_colors.dart';
import 'app_dimensions.dart';

/// Centralized theme configuration for MediOps.
///
/// Provides both Material [ThemeData] and [ShadThemeData] for light and dark modes.
/// All configuration is derived from [AppColors] and [AppDimensions] tokens.
abstract final class AppTheme {
  // ─────────────────────── Material Light ────────────────────

  static ThemeData getLight(AppColors colors) => ThemeData(
        useMaterial3: true,
        extensions: [colors],
        colorScheme: ColorScheme.light(
          primary: colors.primary,
          onPrimary: colors.onPrimary,
          primaryContainer: colors.primaryContainer,
          onPrimaryContainer: colors.onPrimaryContainer,
          surface: colors.background,
          onSurface: colors.textHeading,
          surfaceContainerHighest: colors.surfaceSubtle,
          outline: colors.border,
          error: colors.error,
          errorContainer: colors.errorContainer,
        ),
        scaffoldBackgroundColor: colors.background,
        cardTheme: CardThemeData(
          elevation: AppDimensions.elevationNone,
          color: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: AppDimensions.borderRadiusLg,
            side: BorderSide(color: colors.border),
          ),
          margin: EdgeInsets.zero,
        ),
        appBarTheme: AppBarTheme(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: colors.surface,
          foregroundColor: colors.textHeading,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: GoogleFonts.inter(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: colors.textHeading,
          ),
        ),
        dividerTheme: DividerThemeData(
          color: colors.divider,
          thickness: 1,
          space: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.transparent,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.space16,
            vertical: AppDimensions.space16,
          ),
          border: OutlineInputBorder(
            borderRadius: AppDimensions.borderRadiusMd,
            borderSide: BorderSide(color: colors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: AppDimensions.borderRadiusMd,
            borderSide: BorderSide(color: colors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: AppDimensions.borderRadiusMd,
            borderSide: BorderSide(color: colors.primary, width: 2),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: AppDimensions.borderRadiusMd,
            borderSide: BorderSide(color: colors.error),
          ),
          hintStyle: TextStyle(
            color: colors.textHint,
            fontSize: 14,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AppDimensions.buttonHeightLg),
            shape: RoundedRectangleBorder(
              borderRadius: AppDimensions.borderRadiusMd,
            ),
            textStyle: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: colors.primary,
            textStyle: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );

  // ─────────────────────── Material Dark ────────────────────

  static ThemeData getDark(AppColors colors) => ThemeData(
        useMaterial3: true,
        extensions: [colors],
        colorScheme: ColorScheme.dark(
          primary: colors.primary,
          onPrimary: colors.onPrimary,
          primaryContainer: colors.primaryContainer,
          onPrimaryContainer: colors.onPrimaryContainer,
          surface: colors.background,
          onSurface: colors.textHeading,
          surfaceContainerHighest: colors.surfaceSubtle,
          outline: colors.border,
          error: colors.error,
          errorContainer: colors.errorContainer,
        ),
        scaffoldBackgroundColor: colors.background,
        cardTheme: CardThemeData(
          elevation: AppDimensions.elevationNone,
          color: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: AppDimensions.borderRadiusLg,
            side: BorderSide(color: colors.border),
          ),
          margin: EdgeInsets.zero,
        ),
        appBarTheme: AppBarTheme(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: colors.surface,
          foregroundColor: colors.textHeading,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: GoogleFonts.inter(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: colors.textHeading,
          ),
        ),
        dividerTheme: DividerThemeData(
          color: colors.divider,
          thickness: 1,
          space: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.transparent,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.space16,
            vertical: AppDimensions.space16,
          ),
          border: OutlineInputBorder(
            borderRadius: AppDimensions.borderRadiusMd,
            borderSide: BorderSide(color: colors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: AppDimensions.borderRadiusMd,
            borderSide: BorderSide(color: colors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: AppDimensions.borderRadiusMd,
            borderSide: BorderSide(color: colors.primary, width: 2),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: AppDimensions.borderRadiusMd,
            borderSide: BorderSide(color: colors.error),
          ),
          hintStyle: TextStyle(
            color: colors.textHint,
            fontSize: 14,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AppDimensions.buttonHeightLg),
            shape: RoundedRectangleBorder(
              borderRadius: AppDimensions.borderRadiusMd,
            ),
            textStyle: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: colors.primary,
            textStyle: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );

  // ─────────────────── Shadcn Light ─────────────────────────

  static ShadThemeData getShadLight(AppColors colors) => ShadThemeData(
        brightness: Brightness.light,
        colorScheme: const ShadZincColorScheme.light().copyWith(
          primary: colors.primary,
          background: colors.background,
          foreground: colors.textHeading,
          border: colors.border,
          ring: colors.primary,
          destructive: colors.error,
          mutedForeground: colors.textMuted,
          muted: colors.surfaceSubtle,
        ),
        textTheme: ShadTextTheme.fromGoogleFont(GoogleFonts.inter),
      );

  // ─────────────────── Shadcn Dark ──────────────────────────

  static ShadThemeData getShadDark(AppColors colors) => ShadThemeData(
        brightness: Brightness.dark,
        colorScheme: const ShadZincColorScheme.dark().copyWith(
          primary: colors.primary,
          background: colors.background,
          foreground: colors.textHeading,
          border: colors.border,
          ring: colors.primary,
          destructive: colors.error,
          mutedForeground: colors.textMuted,
          muted: colors.surfaceSubtle,
        ),
        textTheme: ShadTextTheme.fromGoogleFont(GoogleFonts.inter),
      );
}