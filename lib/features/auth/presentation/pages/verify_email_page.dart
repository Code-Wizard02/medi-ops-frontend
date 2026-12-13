import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';
import '../cubits/verify_email_cubit.dart';
import '../cubits/verify_email_state.dart';
import '../widgets/code_boxes.dart';
import '../widgets/sign_in_layout.dart';
import 'login_page.dart';

/// Datos para abrir la verificación. [fromSignIn]: llegó al ingresar con una cuenta sin
/// verificar (el código del registro pudo vencer, así que se puede pedir otro de inmediato).
class VerifyEmailArgs {
  const VerifyEmailArgs(this.email, {this.fromSignIn = false});

  final String email;
  final bool fromSignIn;
}

/// Verificar el correo (propuesta P03, aprobada el 13-dic), en el marco de Ingresar.
///
/// Seis casillas que ocultan cada dígito al escribir el siguiente; el error queda bajo las
/// casillas en lugar de en un toast; reenviar dice cuándo se puede; y al verificar vuelve a
/// Ingresar con el correo escrito y el aviso «Correo verificado».
class VerifyEmailPage extends StatelessWidget {
  const VerifyEmailPage({super.key, required this.email, this.fromSignIn = false});

  final String email;
  final bool fromSignIn;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => serviceLocator<VerifyEmailCubit>(),
      child: _VerifyEmailView(email: email, fromSignIn: fromSignIn),
    );
  }
}

const _resendWait = 60;

class _VerifyEmailView extends HookWidget {
  const _VerifyEmailView({required this.email, required this.fromSignIn});

  final String email;
  final bool fromSignIn;

  @override
  Widget build(BuildContext context) {
    final code = useTextEditingController();
    final text = useValueListenable(code).text;
    final error = useState<String?>(null);
    // Segundos para poder pedir otro código: recién registrado ya hay uno en camino.
    final wait = useState(fromSignIn ? 0 : _resendWait);
    final l10n = AppLocalizations.of(context)!;
    final ui = context.ui;
    final c = ui.colors;

    useEffect(() {
      if (wait.value <= 0) return null;
      final timer = Timer(const Duration(seconds: 1), () => wait.value--);
      return timer.cancel;
    }, [wait.value]);

    // Al corregir el código el error se va.
    useEffect(() {
      error.value = null;
      return null;
    }, [text]);

    // Sin correo (p. ej. al recargar la página) no hay qué verificar: de vuelta a Ingresar.
    useEffect(() {
      if (email.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) context.go('/');
        });
      }
      return null;
    }, const []);

    void submit() {
      if (code.text.length != 6) return;
      context.read<VerifyEmailCubit>().submit(email: email, code: code.text);
    }

    return SignInLayout(
      onBack: () => context.go('/'),
      backLabel: l10n.verifyEmailBack,
      child: BlocConsumer<VerifyEmailCubit, VerifyEmailState>(
        listener: (context, state) {
          switch (state) {
            case VerifyEmailSucceeded():
              context.go('/', extra: VerifiedEmail(email));
            case VerifyEmailFailed(:final message):
              error.value = message;
            case CodeResentSucceeded():
              wait.value = _resendWait;
              showUiToast(
                context,
                l10n.verifyEmailResent,
                subtitle: email,
                icon: Icons.mark_email_read_outlined,
                tone: UiTone.success,
              );
            case CodeResentFailed(:final message):
              showUiToast(
                context,
                l10n.verifyEmailResendFailed,
                subtitle: message,
                icon: Icons.error_outline_rounded,
                tone: UiTone.error,
              );
            default:
          }
        },
        builder: (context, state) {
          final verifying = state is VerifyEmailLoading;
          final resending = state is CodeResentLoading;
          final missing = 6 - text.length;
          final link = ui.text.support.copyWith(color: c.primary, fontWeight: FontWeight.w800);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SignInHeading(
                icon: const UiIconBox(icon: Icons.mark_email_read_outlined, size: 56),
                title: l10n.verifyEmailTitle,
                help: Text.rich(
                  TextSpan(
                    children: [
                      // El correo resalta dentro de la frase traducida.
                      for (final (i, part)
                          in l10n.verifyEmailHelp('\u0000').split('\u0000').indexed) ...[
                        if (i > 0)
                          TextSpan(
                            text: email,
                            style: TextStyle(color: c.text, fontWeight: FontWeight.w800),
                          ),
                        TextSpan(text: part),
                      ],
                    ],
                  ),
                ),
              ),
              if (fromSignIn) ...[
                UiNotice(
                  tone: UiTone.info,
                  icon: Icons.info_outline_rounded,
                  title: l10n.verifyEmailPendingTitle,
                  body: l10n.verifyEmailPendingBody,
                ),
                const SizedBox(height: 18),
              ],
              CodeBoxes(controller: code, error: error.value != null, onCompleted: (_) => submit()),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  error.value ?? l10n.verifyEmailCodeHelp,
                  style: error.value == null
                      ? ui.text.meta
                      : ui.text.meta.copyWith(color: c.danger),
                ),
              ),
              const SizedBox(height: 24),
              UiButton(
                label: l10n.verifyEmailButton,
                expand: true,
                loading: verifying,
                onPressed: missing == 0 && !verifying ? submit : null,
                reason: missing == 6
                    ? l10n.codeMissingAll
                    : (missing > 0 ? l10n.mfaMissingDigits(missing) : null),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${l10n.verifyEmailResendPrompt} ', style: ui.text.support),
                  if (wait.value > 0)
                    Text(
                      l10n.verifyEmailResendIn(
                        '${wait.value ~/ 60}:${(wait.value % 60).toString().padLeft(2, '0')}',
                      ),
                      style: ui.text.support.copyWith(
                        color: c.textTertiary,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  else
                    UiPressable(
                      onTap: resending
                          ? null
                          : () => context.read<VerifyEmailCubit>().resendCode(email: email),
                      semanticLabel: l10n.verifyEmailResend,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(l10n.verifyEmailResend, style: link),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${l10n.verifyEmailWrongPrompt} ', style: ui.text.meta),
                  UiPressable(
                    onTap: () => context.go('/?registro=1'),
                    semanticLabel: l10n.verifyEmailWrongLink,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        l10n.verifyEmailWrongLink,
                        style: ui.text.meta.copyWith(color: c.primary, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
