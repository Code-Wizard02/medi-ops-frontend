import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/cubits/settings_cubit.dart';
import '../../../../app/cubits/settings_state.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';

class AppearanceSettingsPage extends StatelessWidget {
  const AppearanceSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: colors.textHeading),
          onPressed: () => context.pop(),
        ),
        title: Text('Apariencia y Accesibilidad',
            style: AppTypography.heading3(context)),
      ),
      body: BlocBuilder<SettingsCubit, SettingsState>(
        builder: (context, state) {
          return SingleChildScrollView(
            padding: AppDimensions.paddingPage,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSection(
                  context: context,
                  title: 'Tema de la Aplicación',
                  child: Column(
                    children: [
                      _ThemeOptionTile(
                        title: 'Sistema',
                        subtitle: 'Se ajusta al tema de tu dispositivo',
                        icon: LucideIcons.monitorSmartphone,
                        isSelected: state.themeMode == ThemeMode.system,
                        onTap: () {
                          context
                              .read<SettingsCubit>()
                              .setThemeMode(ThemeMode.system);
                        },
                      ),
                      _ThemeOptionTile(
                        title: 'Claro',
                        subtitle: 'Tema de colores claros',
                        icon: LucideIcons.sun,
                        isSelected: state.themeMode == ThemeMode.light,
                        onTap: () {
                          context
                              .read<SettingsCubit>()
                              .setThemeMode(ThemeMode.light);
                        },
                      ),
                      _ThemeOptionTile(
                        title: 'Oscuro',
                        subtitle: 'Tema de colores oscuros',
                        icon: LucideIcons.moon,
                        isSelected: state.themeMode == ThemeMode.dark,
                        onTap: () {
                          context
                              .read<SettingsCubit>()
                              .setThemeMode(ThemeMode.dark);
                        },
                      ),
                    ],
                  ),
                ),
                AppDimensions.gap24,
                _buildSection(
                  context: context,
                  title: 'Idioma',
                  child: Column(
                    children: [
                      _ThemeOptionTile(
                        title: 'Español',
                        subtitle: 'Idioma predeterminado',
                        icon: LucideIcons.languages,
                        isSelected: state.locale.languageCode == 'es',
                        onTap: () {
                          context
                              .read<SettingsCubit>()
                              .setLocale(const Locale('es'));
                        },
                      ),
                      _ThemeOptionTile(
                        title: 'English',
                        subtitle: 'English (Próximamente)',
                        icon: LucideIcons.languages,
                        isSelected: state.locale.languageCode == 'en',
                        onTap: () {
                          context
                              .read<SettingsCubit>()
                              .setLocale(const Locale('en'));
                        },
                      ),
                    ],
                  ),
                ),
                AppDimensions.gap24,
                _buildSection(
                  context: context,
                  title: 'Paleta de Colores',
                  child: Column(
                    children: [
                      _ThemeOptionTile(
                        title: 'Clínica (Por defecto)',
                        subtitle: 'Turquesa clínico, sereno y legible',
                        icon: LucideIcons.heartPulse,
                        isSelected: state.colorPalette == ColorPalette.clinic,
                        onTap: () {
                          context
                              .read<SettingsCubit>()
                              .setColorPalette(ColorPalette.clinic);
                        },
                      ),
                      _ThemeOptionTile(
                        title: 'Azul',
                        subtitle: 'Tonos azules profesionales',
                        icon: LucideIcons.droplet,
                        isSelected: state.colorPalette == ColorPalette.blue,
                        onTap: () {
                          context
                              .read<SettingsCubit>()
                              .setColorPalette(ColorPalette.blue);
                        },
                      ),
                      _ThemeOptionTile(
                        title: 'Verde',
                        subtitle: 'Tonos verdes esmeralda',
                        icon: LucideIcons.leaf,
                        isSelected: state.colorPalette == ColorPalette.green,
                        onTap: () {
                          context
                              .read<SettingsCubit>()
                              .setColorPalette(ColorPalette.green);
                        },
                      ),
                      _ThemeOptionTile(
                        title: 'Violeta',
                        subtitle: 'Tonos morados vibrantes',
                        icon: LucideIcons.flower,
                        isSelected: state.colorPalette == ColorPalette.violet,
                        onTap: () {
                          context
                              .read<SettingsCubit>()
                              .setColorPalette(ColorPalette.violet);
                        },
                      ),
                      _ThemeOptionTile(
                        title: 'Naranja',
                        subtitle: 'Tonos cálidos',
                        icon: LucideIcons.flame,
                        isSelected: state.colorPalette == ColorPalette.orange,
                        onTap: () {
                          context
                              .read<SettingsCubit>()
                              .setColorPalette(ColorPalette.orange);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSection({
    required BuildContext context,
    required String title,
    required Widget child,
  }) {
    final colors = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppDimensions.borderRadiusMd,
        border: Border.all(color: colors.border),
      ),
      padding: const EdgeInsets.all(AppDimensions.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: AppTypography.heading3(context)),
          AppDimensions.gap16,
          child,
        ],
      ),
    );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _ThemeOptionTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: AppDimensions.space8),
        padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.space12, vertical: AppDimensions.space12),
        decoration: BoxDecoration(
          color: isSelected ? colors.primaryContainer : colors.surface,
          borderRadius: AppDimensions.borderRadiusMd,
          border: Border.all(
            color: isSelected ? colors.primary : colors.border,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: isSelected ? colors.primary : colors.textMuted,
              size: 24,
            ),
            AppDimensions.hGap16,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.bodyLarge(context).copyWith(
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.normal,
                      color: isSelected ? colors.primary : colors.textBody,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: AppTypography.bodySmall(context).copyWith(
                      color: isSelected ? colors.primary : colors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(LucideIcons.checkCircle2, color: colors.primary, size: 20),
          ],
        ),
      ),
    );
  }
}