import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/cubits/settings_cubit.dart';
import '../../../../app/cubits/settings_state.dart';
import '../../../../ui/design_system/design_system.dart';

/// Apariencia: tema (con una vista en miniatura), color de la app e idioma. La app sólo
/// está en español: se dice, en vez de ofrecer un inglés a medias.
class AppearanceSettingsPage extends StatelessWidget {
  const AppearanceSettingsPage({super.key});

  static const _swatches = [
    (ColorPalette.clinic, 'Clínico', Color(0xFF0B6B7C)),
    (ColorPalette.blue, 'Azul', Color(0xFF2F5BD0)),
    (ColorPalette.green, 'Verde', Color(0xFF1A6B43)),
    (ColorPalette.violet, 'Violeta', Color(0xFF6D3FD1)),
    (ColorPalette.orange, 'Naranja', Color(0xFF9E480C)),
  ];

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final pad = context.uiPagePad;
    final state = context.watch<SettingsCubit>().state;
    final settings = context.read<SettingsCubit>();
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        UiSubpageHeader(
          title: 'Apariencia',
          backLabel: 'Perfil',
          onBack: () => context.canPop() ? context.pop() : context.go('/profile'),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 24,
                children: [
                  UiSection(
                    title: 'Tema',
                    bare: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          spacing: 10,
                          children: [
                            for (final (mode, label) in const [
                              (ThemeMode.system, 'Sistema'),
                              (ThemeMode.light, 'Claro'),
                              (ThemeMode.dark, 'Oscuro'),
                            ])
                              Expanded(
                                child: _ThemeCard(
                                  mode: mode,
                                  label: label,
                                  selected: state.themeMode == mode,
                                  onTap: () => settings.setThemeMode(mode),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '«Sistema» cambia solo, según tu teléfono o computadora.',
                          style: ui.text.meta,
                        ),
                      ],
                    ),
                  ),
                  UiSection(
                    title: 'Color',
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Wrap(
                        spacing: 18,
                        runSpacing: 14,
                        children: [
                          for (final (palette, label, color) in _swatches)
                            _Swatch(
                              label: label,
                              color: color,
                              selected: state.colorPalette == palette,
                              onTap: () => settings.setColorPalette(palette),
                            ),
                        ],
                      ),
                    ),
                  ),
                  UiSection(
                    title: 'Idioma',
                    bare: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        UiItemList(
                          children: [
                            UiListItem(
                              title: 'Español',
                              trailing: Icon(
                                Icons.check_rounded,
                                color: ui.colors.primary,
                                semanticLabel: 'Elegido',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text('Por ahora MediOps sólo está en español.', style: ui.text.meta),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.mode,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final ThemeMode mode;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    Widget mini(bool dark) => ColoredBox(
      color: dark ? const Color(0xFF10181B) : const Color(0xFFF1F6F6),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 5,
          children: [
            for (final w in const [0.7, 0.45, 0.6])
              FractionallySizedBox(
                widthFactor: w,
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: dark ? const Color(0xFF2C3A3F) : const Color(0xFFD3E1E1),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    final preview = switch (mode) {
      ThemeMode.light => mini(false),
      ThemeMode.dark => mini(true),
      ThemeMode.system => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: mini(false)),
          Expanded(child: mini(true)),
        ],
      ),
    };
    return UiPressable(
      onTap: onTap,
      semanticLabel: '$label${selected ? ', elegido' : ''}',
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? c.primary : c.border, width: selected ? 2 : 1),
        ),
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(height: 54, child: preview),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (selected) ...[
                  Icon(Icons.check_rounded, size: 16, color: c.primary),
                  const SizedBox(width: 4),
                ],
                Flexible(child: Text(label, style: ui.text.item)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return UiPressable(
      onTap: onTap,
      semanticLabel: '$label${selected ? ', elegido' : ''}',
      child: SizedBox(
        width: 64,
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: selected ? color : Colors.transparent, width: 2),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: selected
                    ? const Icon(Icons.check_rounded, size: 20, color: Colors.white)
                    : null,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: ui.text.meta.copyWith(color: selected ? c.text : null),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
