import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens/ui_layout.dart';
import '../tokens/ui_text_scale.dart';
import '../tokens/ui_theme.dart';
import 'pressable.dart';

/// Pill-shaped search box with a clear button that appears once there is text.
class UiSearchField extends StatelessWidget {
  const UiSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.autofocus = false,
    this.color,
    this.icon = Icons.search_rounded,
    this.clearLabel,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Fill color. Defaults to `UiColors.surface`.
  final Color? color;
  final IconData icon;

  /// Screen-reader label of the clear button. Defaults to the platform's
  /// localized "Delete" tooltip.
  final String? clearLabel;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    // Nodo propio: si no, el texto que va debajo (vacío, resultados) se suma a la
    // etiqueta del campo y el lector de pantalla lo lee como parte de él.
    return Semantics(
      container: true,
      child: Container(
        height: 48,
        padding: const EdgeInsetsDirectional.only(start: 16, end: 6),
        decoration: BoxDecoration(color: color ?? c.surface, borderRadius: ui.shape.pillRadius),
        child: Row(
          children: [
            Icon(icon, size: 18, color: c.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                autofocus: autofocus,
                onChanged: onChanged,
                onSubmitted: onSubmitted,
                textInputAction: TextInputAction.search,
                style: ui.typography.strong(14, weight: FontWeight.w500, color: c.text),
                cursorColor: c.accent,
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  hintText: hint,
                  hintStyle: ui.typography.strong(
                    14,
                    weight: FontWeight.w500,
                    color: c.textSecondary,
                  ),
                ),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) => value.text.isEmpty
                  ? const SizedBox(width: 10)
                  : Semantics(
                      button: true,
                      label: clearLabel ?? MaterialLocalizations.of(context).deleteButtonTooltip,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            controller.clear();
                            onChanged('');
                          },
                          child: SizedBox(
                            width: 40,
                            height: 48,
                            child: Center(
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: c.surfaceAlt,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(Icons.close_rounded, size: 12, color: c.textSecondary),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Screen title row: plain back button, 24/800 title (up to two lines), optional
/// support subtitle, badge and trailing [actions]. Pass [onBack] null to hide
/// the back button.
///
/// It carries its own page padding (20 on phones, 32 on wide windows, see
/// [UiLayoutContext.uiPagePad]); pass [padding] to override it, for example
/// `EdgeInsets.zero` when the parent already pads.
class UiScreenHeader extends StatelessWidget {
  const UiScreenHeader({
    super.key,
    required this.title,
    this.onBack,
    this.subtitle,
    this.titleSize = 24,
    this.actions = const [],
    this.badge,
    this.backLabel,
    this.padding,
  });

  final String title;
  final VoidCallback? onBack;
  final String? subtitle;
  final double titleSize;
  final List<Widget> actions;
  final Widget? badge;
  final String? backLabel;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final pad = context.uiPagePad;
    final titleWidget = Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: ui.text.screen.copyWith(fontSize: titleSize),
    );
    return Padding(
      padding: padding ?? EdgeInsets.fromLTRB(pad, 8, pad, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (onBack != null) ...[
            Transform.translate(
              offset: const Offset(-8, 2),
              child: UiPressable(
                onTap: onBack,
                scale: 0.9,
                semanticLabel: backLabel ?? MaterialLocalizations.of(context).backButtonTooltip,
                focusRadius: BorderRadius.circular(18),
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(
                    Directionality.of(context) == TextDirection.rtl
                        ? Icons.chevron_right_rounded
                        : Icons.chevron_left_rounded,
                    size: 26,
                    color: ui.colors.text,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (badge == null)
                  titleWidget
                else
                  Row(
                    children: [
                      Flexible(child: titleWidget),
                      const SizedBox(width: 8),
                      badge!,
                    ],
                  ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(subtitle!, style: ui.text.support),
                ],
              ],
            ),
          ),
          if (actions.isNotEmpty) ...[const SizedBox(width: 12), ...actions],
        ],
      ),
    );
  }
}

/// Text field with its label above (never a placeholder alone), help or error
/// text below, an optional prefix icon, [unit] suffix and multi-line mode.
///
/// 48 tall (or `24 * lines + 26` when multi-line), 14 radius, 1 px border that
/// turns brand colored on focus and red on [error].
class UiField extends StatefulWidget {
  const UiField({
    super.key,
    required this.label,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.hint,
    this.help,
    this.error,
    this.warning,
    this.prefixIcon,
    this.suffix,
    this.unit,
    this.lines = 1,
    this.required = false,
    this.enabled = true,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.autofillHints,
    this.autofocus = false,
  });

  final String label;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final String? hint;

  /// Quiet text under the field. Replaced by [error] when there is one.
  final String? help;

  /// Error del campo. Una cadena vacía marca el borde en rojo sin texto debajo: sirve
  /// cuando el motivo ya lo explica un aviso (p. ej. «No pudimos ingresar»).
  final String? error;

  /// Aviso que no impide continuar (p. ej. un valor fuera de referencia): borde y texto en
  /// ámbar con un icono. Cede ante [error].
  final String? warning;
  final IconData? prefixIcon;

  /// Widget at the end (a visibility toggle, a button).
  final Widget? suffix;

  /// Unit shown after the value ("kg", "mmHg").
  final String? unit;

  /// 1 for a single line; more makes it a multi-line box of that height.
  final int lines;
  final bool required;
  final bool enabled;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;

  /// Pistas para el autocompletado del sistema (correo, contraseña…); van dentro de un
  /// `AutofillGroup` para que el gestor de contraseñas ofrezca guardar y rellenar.
  final Iterable<String>? autofillHints;
  final bool autofocus;

  @override
  State<UiField> createState() => _UiFieldState();
}

class _UiFieldState extends State<UiField> {
  FocusNode? _own;
  bool _focused = false;

  FocusNode get _node => widget.focusNode ?? (_own ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(UiField old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _own)?.removeListener(_onFocus);
      _node.addListener(_onFocus);
    }
  }

  void _onFocus() {
    if (_node.hasFocus != _focused) setState(() => _focused = _node.hasFocus);
  }

  @override
  void dispose() {
    _node.removeListener(_onFocus);
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final multi = widget.lines > 1;
    final hasError = widget.error != null;
    final warn = !hasError && widget.warning != null;
    final border = hasError ? c.danger : (warn ? c.warning : (_focused ? c.primary : c.border));
    final footer = hasError && widget.error!.isNotEmpty
        ? widget.error
        : (hasError ? null : (warn ? widget.warning : widget.help));
    final valueStyle = ui.typography.strong(
      15,
      weight: FontWeight.w500,
      color: c.text,
      height: 1.6,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text.rich(
            TextSpan(
              text: widget.label,
              children: [
                if (widget.required)
                  TextSpan(
                    text: ' *',
                    style: TextStyle(color: c.danger),
                  ),
              ],
            ),
            style: ui.typography.strong(13, color: c.text, height: 1.2),
          ),
        ),
        Container(
          constraints: BoxConstraints(minHeight: multi ? 24.0 * widget.lines + 26 : 48),
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: multi ? 13 : 0),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border, width: _focused || hasError || warn ? 1.6 : 1),
          ),
          child: Row(
            crossAxisAlignment: multi ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              if (widget.prefixIcon != null) ...[
                Padding(
                  padding: EdgeInsets.only(top: multi ? 3 : 0),
                  child: Icon(widget.prefixIcon, size: 18, color: c.textTertiary),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _node,
                  enabled: widget.enabled,
                  autofocus: widget.autofocus,
                  obscureText: widget.obscureText,
                  keyboardType: multi ? TextInputType.multiline : widget.keyboardType,
                  textInputAction: widget.textInputAction,
                  inputFormatters: widget.inputFormatters,
                  autofillHints: widget.autofillHints,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  minLines: widget.lines,
                  maxLines: multi ? null : 1,
                  style: valueStyle,
                  cursorColor: c.accent,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    // El tema global trae relleno lateral; aquí lo pone el contenedor.
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    filled: false,
                    hintText: widget.hint,
                    hintStyle: valueStyle.copyWith(color: c.textTertiary),
                  ),
                ),
              ),
              if (widget.unit != null) ...[
                const SizedBox(width: 10),
                Text(widget.unit!, style: ui.text.support),
              ],
              if (widget.suffix != null) ...[const SizedBox(width: 10), widget.suffix!],
            ],
          ),
        ),
        if (footer != null && footer.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (warn) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(Icons.warning_amber_rounded, size: 14, color: c.warning),
                  ),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    footer,
                    style: ui.typography.strong(
                      12.5,
                      weight: warn ? FontWeight.w700 : FontWeight.w600,
                      color: hasError ? c.danger : (warn ? c.warning : c.textTertiary),
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Campo que abre un selector (fecha, hora, lista) en lugar de recibir texto. Se ve igual
/// que [UiField]: etiqueta arriba, icono, el valor elegido y una flecha que dice «se elige».
class UiSelectField extends StatelessWidget {
  const UiSelectField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.icon,
    this.placeholder,
    this.help,
    this.error,
  });

  final String label;

  /// Lo elegido; `null` muestra [placeholder] en gris.
  final String? value;
  final VoidCallback? onTap;
  final IconData? icon;
  final String? placeholder;
  final String? help;

  /// Error del campo. Una cadena vacía marca el borde sin texto debajo.
  final String? error;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final hasError = error != null;
    final footer = hasError && error!.isNotEmpty ? error : (hasError ? null : help);
    final empty = value == null || value!.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(label, style: ui.typography.strong(13, color: c.text, height: 1.2)),
        ),
        UiPressable(
          onTap: onTap,
          scale: 0.99,
          semanticLabel: '$label: ${empty ? (placeholder ?? '') : value}',
          focusRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: hasError ? c.danger : c.border, width: hasError ? 1.6 : 1),
            ),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: c.textTertiary),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    empty ? (placeholder ?? '') : value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui.typography.strong(
                      15,
                      weight: FontWeight.w500,
                      color: empty ? c.textTertiary : c.text,
                      height: 1.6,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.expand_more_rounded, size: 20, color: c.textTertiary),
              ],
            ),
          ),
        ),
        if (footer != null && footer.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              footer,
              style: ui.typography.strong(
                12.5,
                weight: FontWeight.w600,
                color: hasError ? c.danger : c.textTertiary,
                height: 1.35,
              ),
            ),
          ),
      ],
    );
  }
}
