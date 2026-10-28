import 'package:flutter/material.dart';
import 'package:flutter_ui_theme/flutter_ui_theme.dart';

import '../app/cubits/settings_state.dart';

/// Marca clínica de MediOps sobre `flutter_ui_theme` (repo hermano
/// ../flutter-ui-theme, ver su AGENTS.md).
///
/// La base es la paleta clínica turquesa del tema. Las demás paletas de
/// Apariencia sólo cambian el color de marca (primary y accent); superficies,
/// texto, forma, movimiento y tipografía se quedan. Todos los colores de texto
/// pasan 4.5:1 sobre `surface`, `surfaceAlt` y `background` (verificado con script).
const clinicColorsLight = UiColors(
  pageBackground: Color(0xFFFBFDFD),
  background: Color(0xFFF1F6F6),
  surface: Color(0xFFFFFFFF),
  surfaceAlt: Color(0xFFE3EDED),
  border: Color(0xFFD3E1E1),
  navBackground: Color(0xF2FBFDFD),
  text: Color(0xFF0C2A30),
  textSecondary: Color(0xFF44606A),
  textTertiary: Color(0xFF4F6D77),
  primary: Color(0xFF0B6B7C),
  primaryDeep: Color(0xFF084F5C),
  onPrimary: Color(0xFFFFFFFF),
  primarySoft: Color(0x140B6B7C),
  primaryShadow: Color(0x330B6B7C),
  accent: Color(0xFF097676),
  accentAlt: Color(0xFF0A6F8F),
  accentSoft: Color(0x1F097676),
  success: Color(0xFF1F7A4D),
  successSoft: Color(0x1F1F7A4D),
  muted: Color(0xFFE3EDED),
  info: Color(0xFF2F6DB5),
  warning: Color(0xFF9A6A12),
  danger: Color(0xFFC0392B),
);

const clinicColorsDark = UiColors(
  pageBackground: Color(0xFF070D0F),
  background: Color(0xFF0A1214),
  surface: Color(0xFF121D20),
  surfaceAlt: Color(0xFF1C2A2E),
  border: Color(0xFF2B3E43),
  navBackground: Color(0xD90A1214),
  text: Color(0xFFF2FAFA),
  textSecondary: Color(0xFF9DB6BC),
  textTertiary: Color(0xFF7C979E),
  primary: Color(0xFF4FD1C5),
  primaryDeep: Color(0xFF38B2A8),
  onPrimary: Color(0xFF05201F),
  primarySoft: Color(0x1F4FD1C5),
  primaryShadow: Color(0x804FD1C5),
  accent: Color(0xFF4FD1C5),
  accentAlt: Color(0xFF3AA6C9),
  accentSoft: Color(0x294FD1C5),
  success: Color(0xFF6FCF97),
  successSoft: Color(0x296FCF97),
  muted: Color(0xFF1C2A2E),
  info: Color(0xFF7FB2E5),
  warning: Color(0xFFE5B85C),
  danger: Color(0xFFEF6F5E),
);

/// Color de marca por paleta: (claro, oscuro, texto sobre el oscuro).
const _brand = <ColorPalette, (Color, Color, Color)>{
  ColorPalette.blue: (Color(0xFF2F5BD0), Color(0xFF8AA8FF), Color(0xFF0B1530)),
  ColorPalette.green: (Color(0xFF1A6B43), Color(0xFF6FCF97), Color(0xFF052012)),
  ColorPalette.violet: (Color(0xFF6D3FD1), Color(0xFFB9A2FF), Color(0xFF1B0B3A)),
  ColorPalette.orange: (Color(0xFF9E480C), Color(0xFFF5A35C), Color(0xFF2A1404)),
};

UiColors _withBrand(UiColors base, Color brand, Color onBrand, bool dark) {
  final deep = Color.lerp(brand, dark ? Colors.white : Colors.black, 0.18)!;
  return base.copyWith(
    primary: brand,
    primaryDeep: deep,
    onPrimary: onBrand,
    primarySoft: brand.withValues(alpha: dark ? 0.12 : 0.08),
    primaryShadow: brand.withValues(alpha: dark ? 0.5 : 0.2),
    accent: brand,
    accentAlt: deep,
    accentSoft: brand.withValues(alpha: dark ? 0.16 : 0.12),
  );
}

/// El [UiTheme] de la app para la paleta y el brillo elegidos en Apariencia.
UiTheme clinicTheme(ColorPalette palette, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final base = dark ? clinicColorsDark : clinicColorsLight;
  final brand = _brand[palette];
  final colors = brand == null
      ? base
      : dark
          ? _withBrand(base, brand.$2, brand.$3, true)
          : _withBrand(base, brand.$1, Colors.white, false);
  return (dark ? UiTheme.dark : UiTheme.light).copyWith(colors: colors);
}
