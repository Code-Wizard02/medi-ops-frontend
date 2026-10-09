import 'package:flutter/material.dart';

enum ColorPalette { blue, green, violet, orange }

class SettingsState {
  const SettingsState({
    required this.themeMode,
    required this.locale,
    required this.colorPalette,
  });

  final ThemeMode themeMode;
  final Locale locale;
  final ColorPalette colorPalette;

  SettingsState copyWith({
    ThemeMode? themeMode,
    Locale? locale,
    ColorPalette? colorPalette,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      locale: locale ?? this.locale,
      colorPalette: colorPalette ?? this.colorPalette,
    );
  }
}