import 'package:flutter/material.dart';

import '../tokens/ui_layout.dart';
import '../tokens/ui_text_scale.dart';
import '../tokens/ui_theme.dart';
import '../tokens/ui_tone.dart';
import '../widgets/pressable.dart';

/// Content of a form or action sheet: the only container for forms and menus.
/// Show it with `showUiSheet(desktopPlacement: UiSheetPlacement.side, ...)`.
///
/// * Phones: grabber, title on the left (19/800), scrollable [child] and the
///   [actions] pinned below (secondary + primary, sharing the width).
/// * Wide windows: side panel layout, title 20/800, roomier padding and the
///   [actions] aligned to the right at their natural width.
///
/// Close pops the route unless [onClose] is given.
class UiSheet extends StatelessWidget {
  const UiSheet({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.actions = const [],
    this.onClose,
    this.closeLabel,
    this.actionFlex,
  });

  final String title;
  final String? subtitle;
  final Widget child;

  /// Usually a secondary `UiButton` followed by the primary one.
  final List<Widget> actions;
  final VoidCallback? onClose;
  final String? closeLabel;

  /// En el teléfono, cuánto ancho toma cada acción (p. ej. `[1, 2]` para que la principal,
  /// con una etiqueta larga, no se corte). Por omisión se reparten por igual.
  final List<int>? actionFlex;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final wide = context.uiWide;
    final hPad = wide ? 24.0 : 20.0;
    final bottomInset = wide ? 0.0 : MediaQuery.paddingOf(context).bottom;
    final divider = uiSubtleBorder(c);

    final header = Padding(
      padding: wide
          ? const EdgeInsets.fromLTRB(24, 22, 24, 6)
          : const EdgeInsets.fromLTRB(20, 14, 20, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ui.text.section.copyWith(fontSize: wide ? 20 : 19)),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(subtitle!, style: ui.text.support),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Transform.translate(
            offset: const Offset(4, 0),
            child: UiPressable(
              onTap: onClose ?? () => Navigator.of(context).maybePop(),
              scale: 0.9,
              semanticLabel: closeLabel ?? MaterialLocalizations.of(context).closeButtonTooltip,
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: c.surfaceAlt, shape: BoxShape.circle),
                child: Icon(Icons.close_rounded, size: 18, color: c.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );

    final body = Padding(
      padding: EdgeInsets.fromLTRB(hPad, wide ? 14 : 12, hPad, 16),
      child: child,
    );

    final footer = actions.isEmpty
        ? null
        : Container(
            padding: EdgeInsets.fromLTRB(
              hPad,
              wide ? 14 : 12,
              hPad,
              (wide ? 20 : 24) + bottomInset,
            ),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: divider)),
            ),
            child: wide
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    // Arriba: un botón con su motivo debajo no descuadra a los demás.
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Flexible: con etiquetas largas se recortan en lugar de desbordar.
                      for (var i = 0; i < actions.length; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Flexible(child: actions[i]),
                      ],
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < actions.length; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(flex: actionFlex?.elementAtOrNull(i) ?? 1, child: actions[i]),
                      ],
                    ],
                  ),
          );

    return LayoutBuilder(
      builder: (context, box) {
        // En el panel lateral la altura es fija y el pie queda abajo; en una hoja
        // inferior o un panel centrado el contenido manda la altura.
        final fixed = box.hasTightHeight;
        final scroll = SingleChildScrollView(child: body);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!wide)
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(top: 10),
                  decoration: BoxDecoration(color: c.border, borderRadius: ui.shape.pillRadius),
                ),
              ),
            header,
            if (fixed) Expanded(child: scroll) else Flexible(child: scroll),
            ?footer,
          ],
        );
      },
    );
  }
}
