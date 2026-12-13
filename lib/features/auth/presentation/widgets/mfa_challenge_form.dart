import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';
import '../cubits/auth_cubit.dart';
import '../cubits/auth_state.dart';
import 'code_boxes.dart';
import 'sign_in_layout.dart';

/// Verificación en dos pasos al ingresar (estado [MfaChallengeRequired]).
///
/// El código va en seis casillas ([CodeBoxes]) que aceptan el código pegado completo y
/// ocultan cada dígito al escribir el siguiente; «Verificar» se habilita con los seis
/// dígitos y, mientras tanto, dice cuántos faltan. La flecha para usar otra cuenta la pone [SignInLayout].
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
        CodeBoxes(controller: code, onCompleted: (_) => submit()),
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
