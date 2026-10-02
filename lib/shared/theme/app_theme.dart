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

  static ThemeData get light => ThemeData(
        useMaterial3: true,
        extensions: const [AppColors.light],
        colorScheme: ColorScheme.light(
          primary: AppColors.light.primary,
          onPrimary: AppColors.light.onPrimary,
          primaryContainer: AppColors.light.primaryContainer,
          onPrimaryContainer: AppColors.light.onPrimaryContainer,
          surface: AppColors.light.background,
          onSurface: AppColors.light.textHeading,
          surfaceContainerHighest: AppColors.light.surfaceSubtle,
          outline: AppColors.light.border,
          error: AppColors.light.error,
          errorContainer: AppColors.light.errorContainer,
        ),
        scaffoldBackgroundColor: AppColors.light.background,
        cardTheme: CardThemeData(
          elevation: AppDimensions.elevationNone,
          color: AppColors.light.surface,
          shape: RoundedRectangleBorder(
            borderRadius: AppDimensions.borderRadiusLg,
            side: BorderSide(color: AppColors.light.border),
          ),
          margin: EdgeInsets.zero,
        ),
        appBarTheme: AppBarTheme(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: AppColors.light.surface,
          foregroundColor: AppColors.light.textHeading,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: GoogleFonts.inter(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppColors.light.textHeading,
          ),
        ),
        dividerTheme: DividerThemeData(
          color: AppColors.light.divider,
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
            borderSide: BorderSide(color: AppColors.light.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: AppDimensions.borderRadiusMd,
            borderSide: BorderSide(color: AppColors.light.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: AppDimensions.borderRadiusMd,
            borderSide:
                BorderSide(color: AppColors.light.primary, width: 2),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: AppDimensions.borderRadiusMd,
            borderSide: BorderSide(color: AppColors.light.error),
          ),
          hintStyle: TextStyle(
            color: AppColors.light.textHint,
            fontSize: 14,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize:
                const Size.fromHeight(AppDimensions.buttonHeightLg),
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
            foregroundColor: AppColors.light.primary,
            textStyle: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );

  // ─────────────────────── Material Dark ────────────────────

  static ThemeData get dark => ThemeData(
        useMaterial3: true,
        extensions: const [AppColors.dark],
        colorScheme: ColorScheme.dark(
          primary: AppColors.dark.primary,
          onPrimary: AppColors.dark.onPrimary,
          primaryContainer: AppColors.dark.primaryContainer,
          onPrimaryContainer: AppColors.dark.onPrimaryContainer,
          surface: AppColors.dark.background,
          onSurface: AppColors.dark.textHeading,
          surfaceContainerHighest: AppColors.dark.surfaceSubtle,
          outline: AppColors.dark.border,
          error: AppColors.dark.error,
          errorContainer: AppColors.dark.errorContainer,
        ),
        scaffoldBackgroundColor: AppColors.dark.background,
        cardTheme: CardThemeData(
          elevation: AppDimensions.elevationNone,
          color: AppColors.dark.surface,
          shape: RoundedRectangleBorder(
            borderRadius: AppDimensions.borderRadiusLg,
            side: BorderSide(color: AppColors.dark.border),
          ),
          margin: EdgeInsets.zero,
        ),
        appBarTheme: AppBarTheme(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: AppColors.dark.surface,
          foregroundColor: AppColors.dark.textHeading,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: GoogleFonts.inter(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppColors.dark.textHeading,
          ),
        ),
        dividerTheme: DividerThemeData(
          color: AppColors.dark.divider,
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
            borderSide: BorderSide(color: AppColors.dark.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: AppDimensions.borderRadiusMd,
            borderSide: BorderSide(color: AppColors.dark.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: AppDimensions.borderRadiusMd,
            borderSide:
                BorderSide(color: AppColors.dark.primary, width: 2),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: AppDimensions.borderRadiusMd,
            borderSide: BorderSide(color: AppColors.dark.error),
          ),
          hintStyle: TextStyle(
            color: AppColors.dark.textHint,
            fontSize: 14,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize:
                const Size.fromHeight(AppDimensions.buttonHeightLg),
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
            foregroundColor: AppColors.dark.primary,
            textStyle: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );

  // ─────────────────── Shadcn Light ─────────────────────────

  static ShadThemeData get shadLight => ShadThemeData(
        brightness: Brightness.light,
        colorScheme: const ShadZincColorScheme.light().copyWith(
          primary: AppColors.light.primary,
          background: AppColors.light.background,
          foreground: AppColors.light.textHeading,
          border: AppColors.light.border,
          ring: AppColors.light.primary,
          destructive: AppColors.light.error,
          mutedForeground: AppColors.light.textMuted,
          muted: AppColors.light.surfaceSubtle,
        ),
        textTheme: ShadTextTheme.fromGoogleFont(GoogleFonts.inter),
      );

  // ─────────────────── Shadcn Dark ──────────────────────────

  static ShadThemeData get shadDark => ShadThemeData(
        brightness: Brightness.dark,
        colorScheme: const ShadZincColorScheme.dark().copyWith(
          primary: AppColors.dark.primary,
          background: AppColors.dark.background,
          foreground: AppColors.dark.textHeading,
          border: AppColors.dark.border,
          ring: AppColors.dark.primary,
          destructive: AppColors.dark.error,
          mutedForeground: AppColors.dark.textMuted,
          muted: AppColors.dark.surfaceSubtle,
        ),
        textTheme: ShadTextTheme.fromGoogleFont(GoogleFonts.inter),
      );
}