import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';
import '../cubits/auth_cubit.dart';
import '../cubits/auth_state.dart';
import 'sign_in_layout.dart';

/// Verificación en dos pasos al ingresar (estado [MfaChallengeRequired]).
///
/// El código va en seis casillas que se leen de un vistazo y aceptan el código pegado
/// completo; «Verificar» se habilita con los seis dígitos y, mientras tanto, dice cuántos
/// faltan. La flecha para usar otra cuenta la pone [SignInLayout].
class MfaChallengeForm extends HookWidget {
  const MfaChallengeForm({super.key, required this.state});

  final MfaChallengeRequired state;

  @override
  Widget build(BuildContext context) {
    final code = useTextEditingController();
    final text = useValueListenable(code).text;
    final l10n = AppLocalizations.of(context)!;
    final ui = context.ui;
    final missing = 6 - text.length;

    // Tras un error el cubit vuelve a pedir el código: se limpia para escribirlo de nuevo.
    useEffect(() {
      if (state.errorMessage != null && !state.isSubmitting) code.clear();
      return null;
    }, [state.errorMessage]);

    void submit() {
      if (text.length != 6 || state.isSubmitting) return;
      context.read<AuthCubit>().verifyMfaChallenge(code: text);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SignInHeading(
          icon: const UiIconBox(icon: Icons.key_rounded, size: 56),
          title: l10n.mfaTitle,
          help: Text.rich(
            TextSpan(
              children: [
                // El correo resalta dentro de la frase traducida.
                for (final (i, part) in l10n.mfaHelp('\u0000').split('\u0000').indexed) ...[
                  if (i > 0)
                    TextSpan(
                      text: state.challenge.email,
                      style: TextStyle(color: ui.colors.text, fontWeight: FontWeight.w800),
                    ),
                  TextSpan(text: part),
                ],
              ],
            ),
          ),
        ),
        if (state.errorMessage != null) ...[
          UiNotice(
            tone: UiTone.error,
            icon: Icons.warning_amber_rounded,
            title: l10n.mfaErrorTitle,
            body: state.errorMessage,
          ),
          const SizedBox(height: 18),
        ],
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            l10n.mfaCodeLabel,
            style: ui.typography.strong(13, color: ui.colors.text, height: 1.2),
          ),
        ),
        _CodeBoxes(controller: code, onCompleted: (_) => submit()),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(l10n.mfaCodeHelp, style: ui.text.meta),
        ),
        const SizedBox(height: 24),
        UiButton(
          label: l10n.mfaVerify,
          expand: true,
          loading: state.isSubmitting,
          onPressed: missing == 0 && !state.isSubmitting ? submit : null,
          reason: missing > 0 ? l10n.mfaMissingDigits(missing) : null,
        ),
      ],
    );
  }
}

/// Seis casillas sobre un campo invisible: el teclado numérico, pegar y el autocompletado
/// de códigos (SMS/autenticador) funcionan como en un campo normal.
class _CodeBoxes extends HookWidget {
  const _CodeBoxes({required this.controller, required this.onCompleted});

  final TextEditingController controller;
  final ValueChanged<String> onCompleted;

  @override
  Widget build(BuildContext context) {
    final focus = useFocusNode();
    final focused = useListenableSelector(focus, () => focus.hasFocus);
    final text = useValueListenable(controller).text;
    final ui = context.ui;
    final c = ui.colors;

    return GestureDetector(
      onTap: focus.requestFocus,
      child: Stack(
        children: [
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextField(
                controller: controller,
                focusNode: focus,
                autofocus: true,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                showCursor: false,
                enableInteractiveSelection: true,
                decoration: const InputDecoration(border: InputBorder.none, counterText: ''),
                onChanged: (v) {
                  if (v.length == 6) onCompleted(v);
                },
              ),
            ),
          ),
          IgnorePointer(
            child: Row(
              children: [
                for (var i = 0; i < 6; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: focused && i == text.length ? c.primary : c.border,
                          width: focused && i == text.length ? 1.6 : 1,
                        ),
                      ),
                      child: Text(
                        i < text.length ? text[i] : '',
                        style: ui.text.figure.copyWith(fontSize: 24),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
