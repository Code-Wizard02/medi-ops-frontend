import 'package:flutter/material.dart';

import '../tokens/ui_text_scale.dart';
import '../tokens/ui_theme.dart';
import '../tokens/ui_tone.dart';
import 'pressable.dart';

/// Visual weight of a [UiButton].
enum UiButtonVariant {
  /// Brand fill: the main action of the screen or sheet.
  primary,

  /// Surface with a border: the alternative action ("Cancel", "Keep").
  secondary,

  /// Soft brand container: a quiet action in a row.
  soft,

  /// Danger fill: destructive confirmation.
  danger,

  /// Text only, brand colored.
  text,
}

/// Height of a [UiButton]: [md] 48 for the main action, [sm] 36 inside rows.
enum UiButtonSize { md, sm }

/// The one button of the app: pill shaped, five [variant]s, two [size]s.
///
/// `onPressed == null` renders the disabled state (opacity 0.4); with a
/// [reason] the button also says why, in small text underneath. [expand] makes
/// it fill the available width; [loading] swaps the icon for a spinner and
/// blocks taps.
class UiButton extends StatelessWidget {
  const UiButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = UiButtonVariant.primary,
    this.size = UiButtonSize.md,
    this.icon,
    this.reason,
    this.expand = false,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final UiButtonVariant variant;
  final UiButtonSize size;
  final IconData? icon;

  /// Why the button is disabled. Shown only while [onPressed] is null.
  final String? reason;
  final bool expand;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final md = size == UiButtonSize.md;
    final disabled = onPressed == null;
    final (Color bg, Color fg, bool bordered) = switch (variant) {
      UiButtonVariant.primary => (c.primary, c.onPrimary, false),
      UiButtonVariant.secondary => (c.surface, c.text, true),
      UiButtonVariant.soft => (UiTone.brand.container(c), c.primary, false),
      UiButtonVariant.danger => (c.danger, Colors.white, false),
      UiButtonVariant.text => (Colors.transparent, c.primary, false),
    };
    final textOnly = variant == UiButtonVariant.text;
    final iconSize = md ? 18.0 : 16.0;
    final button = UiPressable(
      onTap: disabled || loading ? null : onPressed,
      child: AnimatedOpacity(
        opacity: disabled ? 0.4 : 1,
        duration: const Duration(milliseconds: 160),
        child: Container(
          width: expand ? double.infinity : null,
          height: md ? 48 : 36,
          padding: EdgeInsets.symmetric(horizontal: textOnly ? 8 : (md ? 22 : 14)),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: ui.shape.pillRadius,
            border: bordered ? Border.all(color: c.border) : null,
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (loading) ...[
                SizedBox(
                  width: iconSize,
                  height: iconSize,
                  child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                ),
                const SizedBox(width: 8),
              ] else if (icon != null) ...[
                Icon(icon, size: iconSize, color: fg),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ui.typography.strong(md ? 15 : 13.5, color: fg, height: 1),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (reason == null || !disabled) return button;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: expand ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
      children: [
        button,
        const SizedBox(height: 6),
        Text(reason!, textAlign: TextAlign.center, style: ui.text.meta),
      ],
    );
  }
}

/// Full-width, fully rounded, high-emphasis button (the "Save", "Book",
/// "Continue" button). Set [expand] to false for a content-sized one.
///
/// `onPressed == null` renders the disabled state; [loading] swaps the icon for
/// a spinner and blocks taps.
class UiPrimaryButton extends StatelessWidget {
  const UiPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.background,
    this.foreground,
    this.height = 56,
    this.expand = true,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? background;
  final Color? foreground;
  final double height;
  final bool expand;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final fg = foreground ?? ui.colors.onPrimary;
    final enabled = onPressed != null && !loading;
    return UiPressable(
      onTap: enabled ? onPressed : null,
      child: AnimatedOpacity(
        opacity: onPressed == null && !loading ? 0.45 : 1,
        duration: const Duration(milliseconds: 160),
        child: Container(
          width: expand ? double.infinity : null,
          height: height,
          padding: EdgeInsets.symmetric(horizontal: expand ? 16 : 28),
          decoration: BoxDecoration(
            color: background ?? ui.colors.primary,
            borderRadius: ui.shape.pillRadius,
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (loading) ...[
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                ),
                const SizedBox(width: 10),
              ] else if (icon != null) ...[
                Icon(icon, size: 17, color: fg),
                const SizedBox(width: 9),
              ],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: ui.typography.strong(15.5, color: fg, letterSpacing: 0.2),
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

/// Quiet pill button on [UiColors.surfaceAlt]: secondary actions such as
/// "Cancel", "Add note" or "Export".
class UiSecondaryButton extends StatelessWidget {
  const UiSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 46,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return UiPressable(
      onTap: onPressed,
      child: AnimatedOpacity(
        opacity: onPressed == null ? 0.45 : 1,
        duration: const Duration(milliseconds: 160),
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: ui.colors.surfaceAlt, borderRadius: ui.shape.pillRadius),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: ui.colors.primary),
                const SizedBox(width: 8),
              ],
              Text(label, style: ui.typography.strong(13.5, color: ui.colors.text)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small rounded chip-button. With [selected] it flips to the primary fill, so
/// a row of them works as a single-choice filter. Pass [background] and
/// [foreground] to color it manually (for example a status pill).
class UiPill extends StatelessWidget {
  const UiPill({
    super.key,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.background,
    this.foreground,
    this.icon,
    this.trailingIcon,
    this.hPad = 14,
    this.vPad = 8,
    this.fontSize = 13,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool selected;
  final Color? background;
  final Color? foreground;
  final IconData? icon;

  /// Icon after the label, e.g. a close mark for a removable filter chip.
  final IconData? trailingIcon;
  final double hPad;
  final double vPad;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final bg = background ?? (selected ? ui.colors.primary : ui.colors.surfaceAlt);
    final fg = foreground ?? (selected ? ui.colors.onPrimary : ui.colors.text);
    return UiPressable(
      onTap: onPressed,
      scale: 0.94,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
        decoration: BoxDecoration(color: bg, borderRadius: ui.shape.pillRadius),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: fontSize + 2, color: fg),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: ui.typography.strong(fontSize, weight: FontWeight.w600, color: fg),
            ),
            if (trailingIcon != null) ...[
              const SizedBox(width: 4),
              Icon(trailingIcon, size: fontSize + 1, color: fg),
            ],
          ],
        ),
      ),
    );
  }
}

/// Circular icon button (back, close, add). [filled] uses the primary color.
/// Give it a [semanticLabel]: it has no visible text.
class UiRoundButton extends StatelessWidget {
  const UiRoundButton({
    super.key,
    this.icon,
    this.child,
    required this.onPressed,
    this.semanticLabel,
    this.size = 36,
    this.filled = false,
    this.soft = false,
    this.badge,
  }) : assert(icon != null || child != null, 'Provide an icon or a child');

  final IconData? icon;
  final Widget? child;
  final VoidCallback? onPressed;
  final String? semanticLabel;
  final double size;
  final bool filled;

  /// Brand tone: soft brand container with a brand icon.
  final bool soft;

  /// Count shown as a red bubble on the corner (hidden when null or 0, "99+" above 99).
  final int? badge;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final fg = filled ? ui.colors.onPrimary : (soft ? ui.colors.primary : ui.colors.text);
    final bg = filled
        ? ui.colors.primary
        : (soft ? UiTone.brand.container(ui.colors) : ui.colors.surface);
    final count = badge ?? 0;
    return UiPressable(
      onTap: onPressed,
      scale: 0.9,
      semanticLabel: semanticLabel,
      focusRadius: BorderRadius.circular(size),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              border: Border.all(color: filled ? ui.colors.primary : ui.colors.border),
            ),
            child: Center(
              child: child ?? Icon(icon, size: size * 0.47, color: fg),
            ),
          ),
          if (count > 0)
            Positioned(
              top: -3,
              right: -3,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: ui.colors.danger,
                  borderRadius: ui.shape.pillRadius,
                  boxShadow: [BoxShadow(color: ui.colors.background, spreadRadius: 2)],
                ),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  style: ui.typography.strong(
                    10.5,
                    weight: FontWeight.w800,
                    color: Colors.white,
                    height: 1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One option of a [UiSegmentedToggle].
@immutable
class UiSegment<T> {
  const UiSegment({required this.value, required this.label});

  final T value;
  final String label;
}

/// Pill-shaped single-choice switch ("Day | Week | Month").
class UiSegmentedToggle<T> extends StatelessWidget {
  const UiSegmentedToggle({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.hPad = 14,
    this.vPad = 7,
    this.fontSize = 12,
    this.expand = false,
  }) : raised = false;

  /// Full-width variant: options share the width equally and the selected one
  /// is a raised surface chip on the tinted track (34 tall).
  const UiSegmentedToggle.raised({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
  }) : hPad = 10,
       vPad = 0,
       fontSize = 13.5,
       expand = true,
       raised = true;

  final List<UiSegment<T>> segments;
  final T value;
  final ValueChanged<T> onChanged;
  final double hPad;
  final double vPad;
  final double fontSize;

  /// Stretch to the available width, options sharing it equally.
  final bool expand;
  final bool raised;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    Widget option(UiSegment<T> s) {
      final on = s.value == value;
      final Color fill = on ? (raised ? c.surface : c.primary) : Colors.transparent;
      final Color fg = on ? (raised ? c.text : c.onPrimary) : c.textSecondary;
      final weight = raised && on ? FontWeight.w800 : FontWeight.w600;
      final chip = AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        height: raised ? 34 : null,
        alignment: raised ? Alignment.center : null,
        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: ui.shape.pillRadius,
          boxShadow: raised && on
              ? const [BoxShadow(color: Color(0x1F000000), blurRadius: 3, offset: Offset(0, 1))]
              : null,
        ),
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 180),
          style: ui.typography.strong(
            fontSize,
            weight: weight,
            color: fg,
            height: raised ? 1 : 1.15,
          ),
          child: Text(s.label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      );
      final item = Semantics(
        selected: on,
        child: UiPressable(onTap: () => onChanged(s.value), scale: 0.96, child: chip),
      );
      return expand ? Expanded(child: item) : item;
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: c.surfaceAlt, borderRadius: ui.shape.pillRadius),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [for (final s in segments) option(s)],
      ),
    );
  }
}

/// Compact animated on/off switch.
class UiSwitch extends StatelessWidget {
  const UiSwitch({super.key, required this.value, required this.onChanged, this.semanticLabel});

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Semantics(
      toggled: value,
      label: semanticLabel,
      child: UiPressable(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        scale: 0.94,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          width: 44,
          height: 26,
          padding: const EdgeInsets.all(3),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          decoration: BoxDecoration(
            color: value ? c.primary : c.surfaceAlt,
            borderRadius: ui.shape.pillRadius,
            border: Border.all(color: value ? c.primary : c.border),
          ),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: value ? c.onPrimary : c.textTertiary,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}
