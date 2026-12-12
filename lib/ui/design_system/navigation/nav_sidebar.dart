import 'package:flutter/material.dart';

import '../tokens/ui_theme.dart';
import '../widgets/pressable.dart';
import '../widgets/surfaces.dart';
import 'nav_bar.dart';

/// Un grupo de entradas de [UiNavSidebar], con un título opcional («Clínica»).
@immutable
class UiNavSection {
  const UiNavSection({this.title, required this.items});

  final String? title;
  final List<UiNavItem> items;
}

/// Barra lateral completa para ventanas anchas (escritorio, web): todo el menú a la
/// vista, agrupado por secciones, sin «Más». Es la versión extendida de [UiNavRail].
///
/// Las entradas se numeran de corrido a través de las secciones: [selectedIndex] y
/// [onSelected] usan ese índice plano.
class UiNavSidebar extends StatelessWidget {
  const UiNavSidebar({
    super.key,
    required this.sections,
    required this.selectedIndex,
    required this.onSelected,
    this.header,
    this.top,
    this.footer,
    this.width = 264,
  });

  final List<UiNavSection> sections;

  /// Índice plano de la entrada elegida; -1 si ninguna.
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Arriba de todo (logo y nombre).
  final Widget? header;

  /// Bajo el encabezado (p. ej. el selector de organización).
  final Widget? top;

  /// Al pie (la cuenta).
  final Widget? footer;
  final double width;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final children = <Widget>[];
    var index = 0;
    for (final s in sections) {
      if (s.items.isEmpty) continue;
      if (s.title != null) {
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
            child: Text(
              s.title!.toUpperCase(),
              style: ui.typography.strong(
                11,
                weight: FontWeight.w800,
                color: ui.colors.textSecondary,
                letterSpacing: 0.9,
              ),
            ),
          ),
        );
      }
      for (final item in s.items) {
        final i = index++;
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: _SidebarItem(
              item: item,
              selected: i == selectedIndex,
              onTap: () => onSelected(i),
            ),
          ),
        );
      }
    }

    return SizedBox(
      width: width,
      child: UiGlassSurface(
        radius: 28,
        blur: ui.effects.navBlur,
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?header,
            if (top != null) ...[const SizedBox(height: 16), top!],
            const SizedBox(height: 12),
            Expanded(
              child: ListView(padding: EdgeInsets.zero, children: children),
            ),
            if (footer != null) ...[
              Divider(height: 17, thickness: 1, color: ui.colors.border.withValues(alpha: 0.6)),
              footer!,
            ],
          ],
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({required this.item, required this.selected, required this.onTap});

  final UiNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final radius = BorderRadius.circular(14);
    return Semantics(
      selected: selected,
      child: UiPressable(
        onTap: onTap,
        scale: 0.98,
        semanticLabel: item.semanticLabel ?? item.label,
        focusRadius: radius,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? Color.alphaBlend(c.primarySoft, c.surface) : Colors.transparent,
            borderRadius: radius,
          ),
          child: Row(
            children: [
              Icon(
                selected ? (item.activeIcon ?? item.icon) : item.icon,
                size: 21,
                color: selected ? c.primary : c.textSecondary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ui.typography.strong(
                    14.5,
                    weight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? c.primary : c.text,
                  ),
                ),
              ),
              if (item.badge > 0)
                Container(
                  constraints: const BoxConstraints(minWidth: 20),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: c.danger,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    item.badge > 99 ? '99+' : '${item.badge}',
                    textAlign: TextAlign.center,
                    style: ui.typography.strong(10.5, weight: FontWeight.w800, color: Colors.white),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
