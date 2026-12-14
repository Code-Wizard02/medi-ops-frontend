import 'package:flutter/material.dart';

import '../tokens/ui_text_scale.dart';
import '../tokens/ui_theme.dart';
import '../tokens/ui_tone.dart';
import 'pressable.dart';
import 'surfaces.dart';
import 'text_widgets.dart';

/// One row of a [UiOptionGroup].
@immutable
class UiOption {
  const UiOption(
    this.label, {
    required this.onTap,
    this.icon,
    this.leading,
    this.detail,
    this.selected = false,
    this.danger = false,
    this.trailing,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;

  /// Replaces [icon] with an arbitrary leading widget (avatar, thumbnail...).
  final Widget? leading;

  /// Secondary line under the label.
  final String? detail;

  /// Highlights the row and shows a check mark.
  final bool selected;

  /// Renders the row in the danger color ("Delete").
  final bool danger;
  final Widget? trailing;
}

/// Rounded block of tappable rows separated by hairlines: the content of
/// action sheets, pickers and menus. Set [scroll] for long lists.
class UiOptionGroup extends StatelessWidget {
  const UiOptionGroup(this.items, {super.key, this.scroll = false});

  final List<UiOption> items;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final divider = Divider(
      height: 1,
      thickness: 1,
      indent: 16,
      endIndent: 16,
      color: ui.colors.border,
    );
    final Widget body = scroll
        ? ListView.separated(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            itemCount: items.length,
            separatorBuilder: (_, _) => divider,
            itemBuilder: (_, i) => _OptionRow(items[i]),
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < items.length; i++) ...[if (i > 0) divider, _OptionRow(items[i])],
            ],
          );
    return ClipRRect(
      borderRadius: ui.shape.groupRadius,
      child: ColoredBox(color: ui.colors.surfaceAlt, child: body),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow(this.o);

  final UiOption o;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final tone = o.danger ? c.danger : (o.selected ? c.primary : c.text);
    return Semantics(
      selected: o.selected,
      child: UiPressable(
        onTap: o.onTap,
        scale: 0.99,
        focusRadius: BorderRadius.zero,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: o.detail == null ? 0 : 11),
            child: Row(
              children: [
                if (o.leading != null) ...[
                  o.leading!,
                  const SizedBox(width: 12),
                ] else if (o.icon != null) ...[
                  Icon(
                    o.icon,
                    size: 19,
                    color: o.danger ? c.danger : (o.selected ? c.primary : c.textSecondary),
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        o.label,
                        style: ui.typography.strong(
                          14.5,
                          weight: o.selected ? FontWeight.w800 : FontWeight.w600,
                          color: tone,
                        ),
                      ),
                      if (o.detail != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          o.detail!,
                          style: ui.typography.strong(
                            12,
                            weight: FontWeight.w500,
                            color: c.textSecondary,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (o.selected) ...[
                  const SizedBox(width: 10),
                  Icon(Icons.check_circle_rounded, size: 18, color: c.primary),
                ],
                if (o.trailing != null) ...[const SizedBox(width: 6), o.trailing!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Card for a single choice among a few (doctor, service, clinic): radio, optional
/// [leading] (avatar), title and detail, and something on the right ([trailing],
/// e.g. the price). The selected one gets a brand border. Stack them with a gap of 8.
class UiChoiceCard extends StatelessWidget {
  const UiChoiceCard({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.detail,
    this.leading,
    this.trailing,
  });

  final String title;
  final String? detail;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final radius = BorderRadius.circular(18);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      child: UiPressable(
        onTap: onTap,
        scale: 0.99,
        focusRadius: radius,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: radius,
            border: Border.all(color: selected ? c.primary : c.border, width: selected ? 1.6 : 1),
          ),
          child: Row(
            children: [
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
              const SizedBox(width: 12),
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ui.text.item.copyWith(fontSize: 14.5)),
                    if (detail != null && detail!.isNotEmpty) Text(detail!, style: ui.text.meta),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 10), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// A label on the left and any control (switch, stepper, value) on the right.
/// Use it alone (rounded card) or inside a [UiListGroup].
class UiListRow extends StatelessWidget {
  const UiListRow({super.key, required this.label, required this.control});

  final String label;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return ClipRRect(
      borderRadius: ui.shape.cardRadius,
      child: ColoredBox(color: ui.colors.surface, child: _line(context)),
    );
  }

  Widget _line(BuildContext context) {
    final ui = context.ui;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                label,
                style: ui.typography.strong(14.5, weight: FontWeight.w500, color: ui.colors.text),
              ),
            ),
            const SizedBox(width: 12),
            control,
          ],
        ),
      ),
    );
  }
}

/// Stacks [UiListRow]s in one rounded card with hairline dividers (settings).
class UiListGroup extends StatelessWidget {
  const UiListGroup(this.rows, {super.key});

  final List<UiListRow> rows;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return ClipRRect(
      borderRadius: ui.shape.cardRadius,
      child: ColoredBox(
        color: ui.colors.surface,
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  thickness: 1,
                  indent: 16,
                  endIndent: 16,
                  color: ui.colors.border,
                ),
              rows[i]._line(context),
            ],
          ],
        ),
      ),
    );
  }
}

/// `–  value  +` control with rolling digits.
class UiStepper extends StatelessWidget {
  const UiStepper({
    super.key,
    required this.value,
    required this.onDecrement,
    required this.onIncrement,
    this.onTapValue,
    this.minWidth = 70,
    this.buttonSize = 30,
    this.gap = 14,
    this.fontSize = 16,
  });

  final String value;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;
  final VoidCallback? onTapValue;
  final double minWidth;
  final double buttonSize;
  final double gap;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    Widget btn(IconData icon, String label, VoidCallback? onTap) => UiPressable(
      onTap: onTap,
      scale: 0.9,
      semanticLabel: label,
      focusRadius: ui.shape.smallRadius,
      child: AnimatedOpacity(
        opacity: onTap == null ? 0.4 : 1,
        duration: const Duration(milliseconds: 140),
        child: Container(
          width: buttonSize,
          height: buttonSize,
          decoration: BoxDecoration(
            color: ui.colors.surfaceAlt,
            borderRadius: ui.shape.smallRadius,
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: fontSize + 2, color: ui.colors.text),
        ),
      ),
    );
    Widget label = Container(
      constraints: BoxConstraints(minWidth: minWidth),
      alignment: Alignment.center,
      child: UiRollingText(value, style: ui.typography.strong(fontSize, color: ui.colors.text)),
    );
    if (onTapValue != null) {
      label = GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTapValue, child: label);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        btn(Icons.remove_rounded, 'Decrease', onDecrement),
        SizedBox(width: gap),
        label,
        SizedBox(width: gap),
        btn(Icons.add_rounded, 'Increase', onIncrement),
      ],
    );
  }
}

/// Rich list row: [leading] (avatar or icon box), [title], [detail], [meta] and
/// a [trailing] status or action on the right.
///
/// The title is never squeezed by buttons: put them in [footer], which wraps
/// under the text. Stack rows in a [UiItemList].
class UiListItem extends StatelessWidget {
  const UiListItem({
    super.key,
    required this.title,
    this.leading,
    this.detail,
    this.body,
    this.meta,
    this.trailing,
    this.footer = const [],
    this.chevron = false,
    this.onTap,
  });

  final String title;
  final Widget? leading;
  final String? detail;

  /// Extra content between [detail] and [meta] (several lines, a highlighted box).
  final Widget? body;
  final String? meta;

  /// Usually a `UiStatusChip`.
  final Widget? trailing;

  /// Actions under the text, wrapped, aligned with the title.
  final List<Widget> footer;
  final bool chevron;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final text = ui.text;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Text(title, style: text.item)),
                        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                      ],
                    ),
                    if (detail != null) ...[
                      const SizedBox(height: 2),
                      Text(detail!, style: text.support),
                    ],
                    if (body != null) ...[const SizedBox(height: 4), body!],
                    if (meta != null) ...[const SizedBox(height: 4), Text(meta!, style: text.meta)],
                  ],
                ),
              ),
              if (chevron) ...[
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(Icons.chevron_right_rounded, size: 18, color: ui.colors.textTertiary),
                ),
              ],
            ],
          ),
          if (footer.isNotEmpty)
            Padding(
              padding: EdgeInsetsDirectional.only(top: 12, start: leading != null ? 52 : 0),
              child: Wrap(spacing: 8, runSpacing: 8, children: footer),
            ),
        ],
      ),
    );
    if (onTap == null) return row;
    return UiPressable(onTap: onTap, scale: 0.99, focusRadius: BorderRadius.zero, child: row);
  }
}

/// Card holding [UiListItem]s separated by hairlines.
class UiItemList extends StatelessWidget {
  const UiItemList({super.key, required this.children, this.header});

  final List<Widget> children;

  /// Above the first row, inside the card and without a divider (a progress bar).
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final divider = Container(height: 1, color: uiSubtleBorder(context.ui.colors));
    return UiCard(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?header,
          for (var i = 0; i < children.length; i++) ...[if (i > 0) divider, children[i]],
        ],
      ),
    );
  }
}

/// Stacked label / value pair. An empty [value] reads as [emptyLabel] in a
/// quieter color. Put several in a [UiDataGrid].
class UiDatum extends StatelessWidget {
  const UiDatum({
    super.key,
    required this.label,
    this.value,
    this.extra,
    this.wide = false,
    this.emptyLabel = 'Sin registrar',
  });

  final String label;
  final String? value;

  /// Widget next to the value (a chip, a link).
  final Widget? extra;

  /// Take both columns of a [UiDataGrid].
  final bool wide;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final has = value != null && value!.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: ui.text.meta),
        const SizedBox(height: 2),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              has ? value! : emptyLabel,
              style: ui.text.body.copyWith(
                fontWeight: FontWeight.w600,
                color: has ? ui.colors.text : ui.colors.textTertiary,
              ),
            ),
            ?extra,
          ],
        ),
      ],
    );
  }
}

/// Two-column grid of [UiDatum]s (16 between columns, 14 between rows). Long
/// values use `wide: true` to take the whole row, so nothing breaks in a
/// narrow column.
class UiDataGrid extends StatelessWidget {
  const UiDataGrid({super.key, required this.children});

  final List<UiDatum> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 16.0;
        final full = box.maxWidth;
        final half = (full - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: 14,
          children: [for (final d in children) SizedBox(width: d.wide ? full : half, child: d)],
        );
      },
    );
  }
}

/// Square checkbox with its sentence; the whole row toggles it. For consents
/// ("I read and accept…"), not for lists of options.
class UiCheckRow extends StatelessWidget {
  const UiCheckRow({super.key, required this.value, required this.onChanged, required this.label});

  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Semantics(
      checked: value,
      label: label,
      excludeSemantics: true,
      child: UiPressable(
        onTap: () => onChanged(!value),
        scale: 1,
        focusRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: value ? c.primary : c.surface,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: value ? c.primary : c.border, width: 1.6),
                ),
                child: value ? Icon(Icons.check_rounded, size: 16, color: c.onPrimary) : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: ui.text.support.copyWith(color: c.text, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Casilla cuadrada sólo visual (la fila que la contiene es la que se toca y la que
/// anuncia `checked` al lector de pantalla).
class UiCheckBox extends StatelessWidget {
  const UiCheckBox({super.key, required this.value, this.enabled = true});

  final bool value;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = context.ui.colors;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: value ? c.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: value ? c.primary : c.border, width: 1.6),
        ),
        child: value ? Icon(Icons.check_rounded, size: 16, color: c.onPrimary) : null,
      ),
    );
  }
}

/// Una opción de una elección única: círculo, título y una línea que la explica. Va dentro
/// de una tarjeta, separada de las demás por una línea ([divider]).
class UiRadioRow extends StatelessWidget {
  const UiRadioRow({
    super.key,
    required this.title,
    required this.help,
    required this.selected,
    required this.onTap,
    this.divider = false,
  });

  final String title;
  final String help;
  final bool selected;
  final VoidCallback? onTap;

  /// Línea arriba, para separarla de la opción anterior.
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: divider ? Border(top: BorderSide(color: uiSubtleBorder(c))) : null,
      ),
      child: UiPressable(
        onTap: onTap,
        scale: 1,
        focusRadius: BorderRadius.circular(12),
        checked: selected,
        inMutuallyExclusiveGroup: true,
        semanticLabel: '$title. $help',
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 20,
                  height: 20,
                  margin: const EdgeInsets.only(top: 1),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? c.primary : c.border,
                      width: selected ? 6 : 1.6,
                    ),
                  ),
                ),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
