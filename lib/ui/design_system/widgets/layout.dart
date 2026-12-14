import 'package:flutter/material.dart';

import '../tokens/ui_layout.dart';
import '../tokens/ui_text_scale.dart';
import '../tokens/ui_theme.dart';
import '../tokens/ui_tone.dart';
import 'buttons.dart';
import 'pressable.dart';
import 'surfaces.dart';

/// Section with a heading (title + optional [action]) over its content. The
/// content sits in a [UiCard] with no padding unless [bare] is true.
class UiSection extends StatelessWidget {
  const UiSection({
    super.key,
    required this.title,
    required this.child,
    this.action,
    this.bare = false,
  });

  final String title;
  final Widget child;
  final Widget? action;

  /// Skip the card: the child draws its own surface.
  final bool bare;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text(title, style: context.ui.text.section)),
              if (action != null) ...[const SizedBox(width: 12), action!],
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (bare) child else UiCard(padding: EdgeInsets.zero, clip: true, child: child),
      ],
    );
  }
}

/// One tab of [UiTabs].
@immutable
class UiTabItem<T> {
  const UiTabItem({required this.id, required this.label, this.count});

  final T id;
  final String label;

  /// Number shown in a small bubble next to the label.
  final int? count;
}

/// Underlined, horizontally scrollable tabs to split long pages.
class UiTabs<T> extends StatelessWidget {
  const UiTabs({super.key, required this.tabs, required this.active, required this.onChanged});

  final List<UiTabItem<T>> tabs;
  final T active;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final pad = context.uiPagePad - 10;
    return Stack(
      children: [
        Positioned(left: 0, right: 0, bottom: 0, child: Container(height: 1, color: c.border)),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Row(
            children: [
              for (final t in tabs) _Tab(tab: t, on: t.id == active, onTap: () => onChanged(t.id)),
            ],
          ),
        ),
      ],
    );
  }
}

class _Tab<T> extends StatelessWidget {
  const _Tab({required this.tab, required this.on, required this.onTap});

  final UiTabItem<T> tab;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Semantics(
      selected: on,
      child: UiPressable(
        onTap: onTap,
        scale: 0.97,
        focusRadius: ui.shape.smallRadius,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 13),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tab.label,
                    maxLines: 1,
                    style: ui.typography.strong(
                      14.5,
                      weight: on ? FontWeight.w800 : FontWeight.w600,
                      color: on ? c.text : c.textSecondary,
                      height: 1,
                    ),
                  ),
                  if (tab.count != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: on ? UiTone.brand.container(c) : c.surfaceAlt,
                        borderRadius: ui.shape.pillRadius,
                      ),
                      child: Text(
                        '${tab.count}',
                        style: ui.typography.strong(
                          11,
                          weight: FontWeight.w800,
                          color: on ? c.primary : c.textSecondary,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (on)
              Positioned(
                left: 10,
                right: 10,
                bottom: 0,
                child: Container(
                  height: 3,
                  decoration: BoxDecoration(color: c.primary, borderRadius: ui.shape.pillRadius),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Filter bar: an optional scope switch and a "Filters" button that opens a
/// sheet; active filters show below as removable chips. Never more than two rows.
class UiFilterBar<T> extends StatelessWidget {
  const UiFilterBar({
    super.key,
    required this.onOpenFilters,
    this.scope,
    this.scopeValue,
    this.onScopeChanged,
    this.activeFilters = const [],
    this.onRemoveFilter,
    this.filtersLabel = 'Filtros',
  }) : assert(
         scope == null || (scopeValue != null && onScopeChanged != null),
         'scope needs scopeValue and onScopeChanged',
       );

  /// Options of the scope switch ("Mine | All"). Omit for no switch.
  final List<UiSegment<T>>? scope;
  final T? scopeValue;
  final ValueChanged<T>? onScopeChanged;

  final VoidCallback? onOpenFilters;

  /// Readable text of each active filter.
  final List<String> activeFilters;
  final ValueChanged<String>? onRemoveFilter;
  final String filtersLabel;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: context.uiPagePad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: scope == null
                    ? const SizedBox.shrink()
                    : UiSegmentedToggle<T>.raised(
                        segments: scope!,
                        value: scopeValue as T,
                        onChanged: onScopeChanged!,
                      ),
              ),
              const SizedBox(width: 8),
              UiPressable(
                onTap: onOpenFilters,
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: ui.shape.pillRadius,
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.tune_rounded, size: 16, color: c.text),
                      const SizedBox(width: 6),
                      Text(
                        filtersLabel,
                        style: ui.typography.strong(13.5, color: c.text, height: 1),
                      ),
                      if (activeFilters.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            color: c.primary,
                            borderRadius: ui.shape.pillRadius,
                          ),
                          child: Text(
                            '${activeFilters.length}',
                            style: ui.typography.strong(
                              11,
                              weight: FontWeight.w800,
                              color: c.onPrimary,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (activeFilters.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final a in activeFilters)
                  UiPill(
                    label: a,
                    onPressed: onRemoveFilter == null ? null : () => onRemoveFilter!(a),
                    background: UiTone.brand.container(c),
                    foreground: c.primary,
                    trailingIcon: Icons.close_rounded,
                    hPad: 11,
                    vPad: 5,
                    fontSize: 12.5,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Encabezado de una subpantalla de detalle (el horario, la ficha, una cita).
///
/// - Teléfono: la subpantalla va sin barras, así que la flecha de regreso queda sola
///   arriba a la izquierda y el título debajo, con todo el ancho para no partirse.
/// - Ventana ancha: «‹ [backLabel]» como enlace y las [actions] a la derecha del título.
class UiSubpageHeader extends StatelessWidget {
  const UiSubpageHeader({
    super.key,
    required this.title,
    required this.backLabel,
    required this.onBack,
    this.subtitle,
    this.below,
    this.actions = const [],
    this.phoneAction,
    this.titleAction,
  });

  final String title;

  /// Algo más bajo el título, como el estado y la fecha de una cita.
  final Widget? below;

  /// Nombre de la pantalla a la que se regresa («Agenda»).
  final String backLabel;
  final VoidCallback onBack;
  final String? subtitle;

  /// Sólo en ventana ancha; en el teléfono las acciones van en cada sección.
  final List<Widget> actions;

  /// En el teléfono, una acción a la derecha de la flecha («Mis datos»).
  final Widget? phoneAction;

  /// La acción principal de la pantalla («Nuevo servicio»): en el teléfono, a la derecha
  /// del título; en ventana ancha, junto a las [actions].
  final Widget? titleAction;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final back = wide
        ? Transform.translate(
            offset: const Offset(-6, 0),
            child: UiPressable(
              onTap: onBack,
              semanticLabel: backLabel,
              focusRadius: ui.shape.pillRadius,
              child: SizedBox(
                height: 34,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.chevron_left_rounded, size: 22, color: ui.colors.primary),
                    const SizedBox(width: 2),
                    Text(
                      backLabel,
                      style: ui.text.support.copyWith(
                        color: ui.colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                ),
              ),
            ),
          )
        : Transform.translate(
            offset: const Offset(-10, 0),
            child: UiPressable(
              onTap: onBack,
              scale: 0.9,
              semanticLabel: '${MaterialLocalizations.of(context).backButtonTooltip}: $backLabel',
              focusRadius: BorderRadius.circular(22),
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(Icons.arrow_back_rounded, size: 24, color: ui.colors.text),
              ),
            ),
          );
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!wide && titleAction != null)
          Row(
            children: [
              Expanded(child: Text(title, style: ui.text.screen.copyWith(fontSize: 24))),
              const SizedBox(width: 12),
              titleAction!,
            ],
          )
        else
          Text(title, style: ui.text.screen.copyWith(fontSize: wide ? 28 : 24)),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle!, style: ui.text.support),
        ],
        if (below != null) ...[const SizedBox(height: 8), below!],
      ],
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, wide ? 10 : 4, pad, wide ? 22 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!wide && phoneAction != null)
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [back, phoneAction!])
          else
            back,
          const SizedBox(height: 8),
          if (wide && (actions.isNotEmpty || titleAction != null))
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: heading),
                const SizedBox(width: 16),
                for (final (i, a) in [...actions, ?titleAction].indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  a,
                ],
              ],
            )
          else
            heading,
        ],
      ),
    );
  }
}

/// Flecha de regreso de una subpantalla del teléfono (44×44, sola arriba a la izquierda).
class UiBackButton extends StatelessWidget {
  const UiBackButton({super.key, required this.onBack, required this.label});

  final VoidCallback onBack;

  /// A dónde regresa («Citas»), para el lector de pantalla.
  final String label;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Transform.translate(
      offset: const Offset(-10, 0),
      child: UiPressable(
        onTap: onBack,
        scale: 0.9,
        semanticLabel: '${MaterialLocalizations.of(context).backButtonTooltip}: $label',
        focusRadius: BorderRadius.circular(22),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(Icons.arrow_back_rounded, size: 24, color: ui.colors.text),
        ),
      ),
    );
  }
}

/// Resultado a pantalla completa (cita agendada, pago confirmado): icono grande en un
/// círculo de [tone], título, qué pasó y qué sigue, lo que haga falta ([details]) y las
/// [actions] a lo ancho. Centrado en vertical; hace scroll si no cabe.
class UiResultView extends StatelessWidget {
  const UiResultView({
    super.key,
    required this.icon,
    required this.tone,
    required this.title,
    required this.actions,
    this.message,
    this.lead,
    this.details = const [],
  });

  final IconData icon;
  final UiTone tone;
  final String title;

  /// Algo destacado entre el título y el mensaje (el importe).
  final Widget? lead;
  final String? message;
  final List<Widget> details;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final pad = context.uiPagePad;
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, context.uiWide ? 48 : 28, pad, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(color: tone.container(c), shape: BoxShape.circle),
                        child: Icon(icon, size: 36, color: tone.foreground(c)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: ui.text.screen.copyWith(fontSize: 26),
                      ),
                    ),
                    if (lead != null) ...[const SizedBox(height: 4), Center(child: lead!)],
                    if (message != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        message!,
                        textAlign: TextAlign.center,
                        style: ui.text.body.copyWith(color: c.textSecondary),
                      ),
                    ],
                    for (final (i, child) in details.indexed) ...[
                      SizedBox(height: i == 0 ? 24 : 16),
                      child,
                    ],
                    const SizedBox(height: 28),
                    for (final (i, action) in actions.indexed) ...[
                      if (i > 0) const SizedBox(height: 10),
                      action,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
