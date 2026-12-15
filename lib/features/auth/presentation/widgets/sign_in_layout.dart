import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/cubits/settings_cubit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';

/// Marco de la pantalla de ingreso (propuesta M01, aprobada el 12-dic).
///
/// - Teléfono: el bloque va centrado en el alto útil (dentro de las áreas seguras de la
///   barra de estado y la de gestos) y tema e idioma quedan al pie. Si el bloque crece
///   (un aviso de error, el teclado) se desplaza en lugar de cortarse.
/// - Ventana ancha: panel de marca a la izquierda y el formulario centrado a la derecha.
/// - [onBack] pone la flecha de regreso arriba a la izquierda (verificación en dos pasos).
/// - [alignTop] empieza el bloque arriba en vez de centrarlo: en un asistente de varios
///   pasos, así la barra de progreso no salta de un paso a otro.
class SignInLayout extends StatelessWidget {
  const SignInLayout({
    super.key,
    required this.child,
    this.onBack,
    this.backLabel,
    this.alignTop = false,
  });

  final Widget child;
  final VoidCallback? onBack;
  final String? backLabel;
  final bool alignTop;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Scaffold(
      backgroundColor: ui.colors.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final back = onBack == null
                ? null
                : Positioned(
                    top: 8,
                    left: 8,
                    child: _BackButton(onTap: onBack!, label: backLabel),
                  );
            if (box.maxWidth >= kUiWideBreakpoint) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Expanded(flex: 52, child: SignInBrandPanel()),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: 48,
                      child: Stack(
                        children: [
                          Column(
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: alignTop ? Alignment.topCenter : Alignment.center,
                                  child: SingleChildScrollView(
                                    padding: EdgeInsets.fromLTRB(24, alignTop ? 64 : 28, 24, 28),
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(maxWidth: 400),
                                      child: child,
                                    ),
                                  ),
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.only(bottom: 4),
                                child: SignInPreferences(),
                              ),
                            ],
                          ),
                          ?back,
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }
            final pad = EdgeInsets.fromLTRB(20, alignTop ? 64 : 24, 20, 16);
            return Stack(
              children: [
                SingleChildScrollView(
                  padding: pad,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight - pad.vertical),
                    // spaceBetween con un primer hijo vacío: el bloque queda centrado entre
                    // el borde de arriba y las preferencias del pie.
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (!alignTop) const SizedBox(height: 8),
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: child,
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.only(top: 28),
                          child: SignInPreferences(),
                        ),
                      ],
                    ),
                  ),
                ),
                ?back,
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Encabezado centrado del ingreso: el logo (o el icono del paso) arriba, el título y su
/// explicación. En ventana ancha el logo va en el panel de marca, así que aquí no se repite.
class SignInHeading extends StatelessWidget {
  const SignInHeading({super.key, required this.title, required this.help, this.icon});

  final String title;
  final Widget help;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final mark = icon ?? (context.uiWide ? null : const UiBrandMark(size: 56));
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        children: [
          if (mark != null) ...[mark, const SizedBox(height: 18)],
          Text(title, textAlign: TextAlign.center, style: ui.text.screen.copyWith(fontSize: 26)),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 330),
            child: DefaultTextStyle.merge(
              textAlign: TextAlign.center,
              style: ui.text.body.copyWith(color: ui.colors.textSecondary),
              child: help,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tema e idioma con su etiqueta: dicen qué hacen sin adivinarlo por el icono.
class SignInPreferences extends StatelessWidget {
  const SignInPreferences({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settings = context.read<SettingsCubit>();
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        _PreferencePill(
          icon: dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          label: dark ? l10n.themeLightAction : l10n.themeDarkAction,
          onTap: settings.toggleTheme,
        ),
        _PreferencePill(
          icon: Icons.language_rounded,
          label: l10n.languageName,
          onTap: settings.toggleLocale,
        ),
      ],
    );
  }
}

class _PreferencePill extends StatelessWidget {
  const _PreferencePill({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;

  /// Null la muestra sin poder tocarse.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return UiPressable(
      onTap: onTap,
      semanticLabel: label,
      focusRadius: ui.shape.pillRadius,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: ui.shape.pillRadius,
          border: Border.all(color: ui.colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: ui.colors.textSecondary),
            const SizedBox(width: 6),
            Text(label, style: ui.text.support),
          ],
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onTap, this.label});

  final VoidCallback onTap;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return UiPressable(
      onTap: onTap,
      semanticLabel: label ?? MaterialLocalizations.of(context).backButtonTooltip,
      focusRadius: BorderRadius.circular(22),
      child: SizedBox(
        width: 44,
        height: 44,
        child: Icon(Icons.arrow_back_rounded, size: 24, color: ui.colors.text),
      ),
    );
  }
}

/// Panel de marca de la ventana ancha: qué es MediOps en tres puntos.
///
/// Sin argumentos dice lo del ingreso; otra pantalla sin sesión (p. ej. verificar una
/// receta) pasa su propio [headline], sus [points] y su [disclaimer].
class SignInBrandPanel extends StatelessWidget {
  const SignInBrandPanel({super.key, this.headline, this.points, this.disclaimer});

  final String? headline;
  final List<(IconData, String, String)>? points;
  final String? disclaimer;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final l10n = AppLocalizations.of(context)!;
    final dark = Theme.of(context).brightness == Brightness.dark;
    const white = Colors.white;
    final soft = white.withValues(alpha: 0.14);

    Widget point(IconData icon, String title, String text) => Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, size: 20, color: white),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ui.text.item.copyWith(color: white)),
                const SizedBox(height: 2),
                Text(text, style: ui.text.support.copyWith(color: white.withValues(alpha: 0.78))),
              ],
            ),
          ),
        ],
      ),
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.fromLTRB(40, 36, 40, 32),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          // En oscuro el primario es claro: se oscurece para que el texto blanco se lea.
          colors: dark
              ? [
                  Color.lerp(ui.colors.primary, Colors.black, 0.45)!,
                  Color.lerp(ui.colors.primary, Colors.black, 0.68)!,
                ]
              : [ui.colors.primary, Color.lerp(ui.colors.primary, Colors.black, 0.3)!],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.monitor_heart_rounded, size: 22, color: white),
              ),
              const SizedBox(width: 10),
              Text('MediOps', style: ui.text.section.copyWith(fontSize: 20, color: white)),
            ],
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        headline ?? l10n.brandHeadline,
                        style: ui.text.screen.copyWith(
                          fontSize: 34,
                          height: 1.15,
                          letterSpacing: -0.6,
                          color: white,
                        ),
                      ),
                      const SizedBox(height: 12),
                      for (final (icon, title, text)
                          in points ??
                              [
                                (
                                  Icons.event_available_rounded,
                                  l10n.brandAgendaTitle,
                                  l10n.brandAgendaText,
                                ),
                                (
                                  Icons.groups_2_outlined,
                                  l10n.brandRecordTitle,
                                  l10n.brandRecordText,
                                ),
                                (
                                  Icons.verified_user_outlined,
                                  l10n.brandSecurityTitle,
                                  l10n.brandSecurityText,
                                ),
                              ])
                        point(icon, title, text),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Text(
            disclaimer ?? l10n.brandDisclaimer,
            style: ui.text.meta.copyWith(color: white.withValues(alpha: 0.6)),
          ),
        ],
      ),
    );
  }
}

/// Opción de una sola elección del alta: icono, nombre, para qué sirve y el círculo a la
/// derecha («¿Cómo usarás MediOps?», crear la clínica).
class SignInOption extends StatelessWidget {
  const SignInOption({
    super.key,
    required this.icon,
    required this.title,
    required this.help,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String help;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: UiPressable(
        onTap: onTap,
        semanticLabel: '$title. $help',
        focusRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? c.primary : c.border, width: selected ? 1.6 : 1),
          ),
          child: Row(
            children: [
              UiIconBox(icon: icon, size: 38, tone: selected ? UiTone.brand : UiTone.neutral),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ui.text.item.copyWith(fontSize: 14.5)),
                    Text(help, style: ui.text.meta),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? c.primary : c.border,
                    width: selected ? 6 : 1.6,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
