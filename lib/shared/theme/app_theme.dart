import 'package:flutter/material.dart';
import 'package:flutter_ui_theme/flutter_ui_theme.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'app_colors.dart';

/// Tema de MediOps: todo sale de un [UiTheme] de `flutter_ui_theme` (lib/ui/clinic_theme.dart).
///
/// - Material: [buildUiTheme], que ya reestiliza los widgets de Material e instala las
///   transiciones del tema, más [AppColors] como extensión para las pantallas existentes.
/// - shadcn: los mismos colores, radios y la fuente Nunito del paquete, para que los
///   `Shad*` que todavía usan las pantallas se vean como el resto.
abstract final class AppTheme {
  static ThemeData material(UiTheme ui) {
    final base = buildUiTheme(ui);
    final colors = AppColors.fromUi(ui.colors, dark: ui.isDark);
    return base.copyWith(extensions: [...base.extensions.values, colors]);
  }

  static ShadThemeData shad(UiTheme ui) {
    final c = ui.colors;
    final pill = ShadButtonTheme(
      decoration: ShadDecoration(border: ShadBorder(radius: ui.shape.pillRadius)),
    );
    return ShadThemeData(
      brightness: ui.isDark ? Brightness.dark : Brightness.light,
      colorScheme: ShadColorScheme(
        background: c.background,
        foreground: c.text,
        card: c.surface,
        cardForeground: c.text,
        popover: c.surface,
        popoverForeground: c.text,
        primary: c.primary,
        primaryForeground: c.onPrimary,
        secondary: c.surfaceAlt,
        secondaryForeground: c.text,
        muted: c.surfaceAlt,
        mutedForeground: c.textSecondary,
        accent: c.primarySoft,
        accentForeground: c.text,
        destructive: c.danger,
        destructiveForeground: Colors.white,
        border: c.border,
        input: c.border,
        ring: c.accent,
        selection: c.accentSoft,
      ),
      radius: ui.shape.fieldRadius,
      primaryButtonTheme: pill,
      secondaryButtonTheme: pill,
      destructiveButtonTheme: pill,
      outlineButtonTheme: pill,
      ghostButtonTheme: pill,
      textTheme: ShadTextTheme(family: ui.typography.family, package: ui.typography.package),
    );
  }
}
