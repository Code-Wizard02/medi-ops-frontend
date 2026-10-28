import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'settings_state.dart';

class SettingsCubit extends Cubit<SettingsState> {
  SettingsCubit(this._prefs)
      : super(
          const SettingsState(
            themeMode: ThemeMode.system,
            locale: Locale('es'),
            colorPalette: ColorPalette.clinic,
          ),
        ) {
    _loadSettings();
  }

  final SharedPreferences _prefs;
  static const _themeKey = 'theme_mode';
  static const _localeKey = 'locale';
  // v2: con el tema clínico la paleta por defecto cambió y las guardadas antes no aplican.
  static const _paletteKey = 'color_palette_v2';

  void _loadSettings() {
    final themeString = _prefs.getString(_themeKey);
    final localeString = _prefs.getString(_localeKey);
    final paletteString = _prefs.getString(_paletteKey);

    ThemeMode themeMode = ThemeMode.system;
    if (themeString != null) {
      themeMode = ThemeMode.values.firstWhere(
        (e) => e.toString() == themeString,
        orElse: () => ThemeMode.system,
      );
    }

    Locale locale = const Locale('es');
    if (localeString != null) {
      locale = Locale(localeString);
    }

    ColorPalette palette = ColorPalette.clinic;
    if (paletteString != null) {
      palette = ColorPalette.values.firstWhere(
        (e) => e.toString() == paletteString,
        orElse: () => ColorPalette.clinic,
      );
    }

    emit(SettingsState(
      themeMode: themeMode,
      locale: locale,
      colorPalette: palette,
    ));
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _prefs.setString(_themeKey, mode.toString());
    emit(state.copyWith(themeMode: mode));
  }

  Future<void> toggleTheme() async {
    final newTheme =
        state.themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    await setThemeMode(newTheme);
  }

  Future<void> setLocale(Locale locale) async {
    await _prefs.setString(_localeKey, locale.languageCode);
    emit(state.copyWith(locale: locale));
  }

  Future<void> setColorPalette(ColorPalette palette) async {
    await _prefs.setString(_paletteKey, palette.toString());
    emit(state.copyWith(colorPalette: palette));
  }

  Future<void> toggleLocale() async {
    final newLocale = state.locale.languageCode == 'es'
        ? const Locale('en')
        : const Locale('es');
    await setLocale(newLocale);
  }
}