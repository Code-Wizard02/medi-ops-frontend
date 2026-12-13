import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';

/// Seis casillas sobre un campo invisible: el teclado numérico, pegar y el autocompletado
/// de códigos (correo, SMS o autenticador) funcionan como en un campo normal.
///
/// Cada dígito se oculta con «•» al escribir el siguiente o a los [revealFor]: sólo el
/// último queda a la vista mientras se escribe. Con [error] las casillas van en rojo.
class CodeBoxes extends HookWidget {
  const CodeBoxes({
    super.key,
    required this.controller,
    this.onCompleted,
    this.error = false,
    this.autofocus = true,
    this.length = 6,
    this.revealFor = const Duration(seconds: 5),
  });

  final TextEditingController controller;
  final ValueChanged<String>? onCompleted;
  final bool error;
  final bool autofocus;
  final int length;
  final Duration revealFor;

  @override
  Widget build(BuildContext context) {
    final focus = useFocusNode();
    final focused = useListenableSelector(focus, () => focus.hasFocus);
    // En web, al llegar con `go` el campo de la pantalla anterior cierra la conexión de
    // texto al desaparecer y se lleva el foco: se pide otra vez al terminar la transición.
    useEffect(() {
      if (!autofocus) return null;
      final timer = Timer(const Duration(milliseconds: 450), () {
        if (focus.context != null && !focus.hasFocus) focus.requestFocus();
      });
      return timer.cancel;
    }, const []);
    final text = useValueListenable(controller).text;
    // Índice del dígito recién escrito, el único a la vista; a los [revealFor] se oculta.
    final visible = useRef(-1);
    final lastLength = useRef(0);
    final tick = useState(0);
    final l10n = AppLocalizations.of(context)!;

    if (text.length != lastLength.value) {
      visible.value = text.length > lastLength.value ? text.length - 1 : -1;
      lastLength.value = text.length;
    }
    useEffect(() {
      if (visible.value < 0) return null;
      final timer = Timer(revealFor, () {
        visible.value = -1;
        tick.value++;
      });
      return timer.cancel;
    }, [text]);

    return Semantics(
      label: l10n.codeFieldLabel,
      child: GestureDetector(
        onTap: focus.requestFocus,
        child: Stack(
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: 0,
                child: TextField(
                  controller: controller,
                  focusNode: focus,
                  autofocus: autofocus,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(length),
                  ],
                  showCursor: false,
                  enableInteractiveSelection: true,
                  decoration: const InputDecoration(border: InputBorder.none, counterText: ''),
                  onChanged: (v) {
                    if (v.length == length) onCompleted?.call(v);
                  },
                ),
              ),
            ),
            IgnorePointer(
              child: Row(
                children: [
                  for (var i = 0; i < length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: _Box(
                        char: i >= text.length
                            ? ''
                            : (i == visible.value && i == text.length - 1 ? text[i] : '•'),
                        current: !error && focused && i == text.length,
                        error: error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.char, required this.current, required this.error});

  final String char;
  final bool current;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final color = error ? c.danger : (current ? c.primary : c.border);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color, width: error || current ? 1.6 : 1),
      ),
      child: Text(char, style: ui.text.figure.copyWith(fontSize: 24)),
    );
  }
}
