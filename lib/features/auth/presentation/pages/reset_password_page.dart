import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';
import '../cubits/forgot_password_cubit.dart';
import '../cubits/forgot_password_state.dart';
import '../cubits/reset_password_cubit.dart';
import '../cubits/reset_password_state.dart';
import '../widgets/code_boxes.dart';
import '../widgets/register_form_widget.dart' show PasswordRules, PasswordRulesView;
import '../widgets/sign_in_layout.dart';
import 'login_page.dart';

/// Datos para abrir el paso 2. [codeSent]: el código acaba de salir, así que pedir otro
/// espera un minuto; desde «Ya tengo un código» se puede pedir de inmediato.
class ResetPasswordArgs {
  const ResetPasswordArgs(this.email, {this.codeSent = true});

  final String email;
  final bool codeSent;
}

/// Recuperar la contraseña, paso 2 (propuesta de la etapa 26), en el marco de Ingresar.
///
/// Una sola pantalla: el código en seis casillas, la contraseña nueva con sus reglas a la
/// vista y la confirmación (el servidor valida código y contraseña juntos). Cada error va en
/// su campo y no borra lo escrito; vencido y demasiados intentos dicen qué hacer. Al terminar
/// vuelve a Ingresar con el correo escrito y el aviso «Listo, tu contraseña cambió».
class ResetPasswordPage extends StatelessWidget {
  const ResetPasswordPage({super.key, required this.email, this.codeSent = true});

  final String email;
  final bool codeSent;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => serviceLocator<ResetPasswordCubit>()),
        // Para «Enviar otro código» sin salir de la pantalla.
        BlocProvider(create: (_) => serviceLocator<ForgotPasswordCubit>()),
      ],
      child: _ResetPasswordView(email: email, codeSent: codeSent),
    );
  }
}

const _resendWait = 60;

class _ResetPasswordView extends HookWidget {
  const _ResetPasswordView({required this.email, required this.codeSent});

  final String email;
  final bool codeSent;

  @override
  Widget build(BuildContext context) {
    final code = useTextEditingController();
    final password = useTextEditingController();
    final repeat = useTextEditingController();
    final codeText = useValueListenable(code).text;
    final passwordText = useValueListenable(password).text;
    final repeatText = useValueListenable(repeat).text;
    final hidden = useState(true);
    // Lo que respondió el servidor; cada uno se borra al corregir su campo.
    final codeError = useState(false);
    final expired = useState(false);
    final limited = useState(false);
    final passwordError = useState<String?>(null);
    final notice = useState<ResetPasswordFailure?>(null);
    final wait = useState(codeSent ? _resendWait : 0);
    final l10n = AppLocalizations.of(context)!;
    final ui = context.ui;
    final c = ui.colors;

    useEffect(() {
      if (wait.value <= 0) return null;
      final timer = Timer(const Duration(seconds: 1), () => wait.value--);
      return timer.cancel;
    }, [wait.value]);

    useEffect(() {
      codeError.value = false;
      return null;
    }, [codeText]);

    useEffect(() {
      passwordError.value = null;
      return null;
    }, [passwordText]);

    // El servidor no dice cuánto esperar: se vuelve a permitir al minuto.
    useEffect(() {
      if (!limited.value) return null;
      final timer = Timer(const Duration(minutes: 1), () => limited.value = false);
      return timer.cancel;
    }, [limited.value]);

    // Sin correo (p. ej. al recargar la página) no hay a quién mandar el código.
    useEffect(() {
      if (email.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) context.go('/forgot-password');
        });
      }
      return null;
    }, const []);

    final rules = PasswordRules.of(passwordText);
    final matches = repeatText.isNotEmpty && repeatText == passwordText;
    // Mientras la repetición va siguiendo a la contraseña no se marca como error.
    final mismatch = repeatText.isNotEmpty && !passwordText.startsWith(repeatText);
    final showMissing = repeatText.isNotEmpty || passwordError.value != null;

    String? reason() {
      if (codeText.isEmpty && passwordText.isEmpty) return l10n.resetReasonEmpty;
      if (codeError.value) return l10n.resetReasonCode;
      if (expired.value) return l10n.resetReasonExpired;
      if (limited.value) return l10n.resetReasonLimit;
      if (codeText.length < 6) {
        return codeText.isEmpty ? l10n.codeMissingAll : l10n.mfaMissingDigits(6 - codeText.length);
      }
      if (!rules.all && !matches) return l10n.resetReasonRulesMismatch;
      if (!rules.all) return l10n.resetReasonRules;
      if (!matches) return l10n.resetReasonMismatch;
      return null;
    }

    final blocked = reason();

    void submit() {
      if (blocked != null) return;
      notice.value = null;
      TextInput.finishAutofillContext();
      context.read<ResetPasswordCubit>().resetPassword(
        email: email,
        code: codeText,
        newPassword: passwordText,
      );
    }

    void resend() {
      context.read<ForgotPasswordCubit>().requestPasswordReset(email);
    }

    void otherEmail() =>
        context.canPop() ? context.pop() : context.go('/forgot-password', extra: email);

    final link = ui.text.support.copyWith(color: c.primary, fontWeight: FontWeight.w800);

    return SignInLayout(
      onBack: otherEmail,
      backLabel: l10n.forgotBack,
      alignTop: true,
      child: MultiBlocListener(
        listeners: [
          BlocListener<ResetPasswordCubit, ResetPasswordState>(
            listener: (context, state) {
              switch (state) {
                case ResetPasswordSuccess():
                  context.go('/', extra: PasswordChanged(email));
                case ResetPasswordFailure(:final problem):
                  switch (problem) {
                    case ResetPasswordProblem.wrongCode:
                      codeError.value = true;
                    case ResetPasswordProblem.expiredCode:
                      expired.value = true;
                    case ResetPasswordProblem.tooManyAttempts:
                      limited.value = true;
                    case ResetPasswordProblem.password:
                      passwordError.value = state.message;
                    default:
                      notice.value = state;
                  }
                default:
              }
            },
          ),
          BlocListener<ForgotPasswordCubit, ForgotPasswordState>(
            listener: (context, state) {
              switch (state) {
                case ForgotPasswordSuccess():
                  expired.value = false;
                  codeError.value = false;
                  code.clear();
                  wait.value = _resendWait;
                  showUiToast(
                    context,
                    l10n.resetCodeSent,
                    subtitle: email,
                    icon: Icons.mark_email_read_outlined,
                    tone: UiTone.success,
                  );
                case ForgotPasswordFailure(:final problem):
                  showUiToast(
                    context,
                    problem == ForgotPasswordProblem.tooManyRequests
                        ? l10n.forgotLimitTitle
                        : l10n.forgotErrorTitle,
                    subtitle: problem == ForgotPasswordProblem.tooManyRequests
                        ? l10n.forgotLimitBody
                        : (problem == ForgotPasswordProblem.offline
                              ? l10n.offlineBody
                              : l10n.serverErrorBody),
                    icon: Icons.error_outline_rounded,
                    tone: UiTone.error,
                  );
                default:
              }
            },
          ),
        ],
        child: Builder(
          builder: (context) {
            final saving = context.watch<ResetPasswordCubit>().state is ResetPasswordLoading;
            final resending = context.watch<ForgotPasswordCubit>().state is ForgotPasswordLoading;
            final problem = notice.value;
            return AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SignInHeading(
                    icon: const UiIconBox(icon: Icons.mark_email_read_outlined, size: 56),
                    title: l10n.resetHeading,
                    help: Text.rich(
                      TextSpan(
                        children: [
                          // El correo resalta dentro de la frase traducida.
                          for (final (i, part)
                              in l10n.resetHelp('\u0000').split('\u0000').indexed) ...[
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
                  if (expired.value) ...[
                    UiNotice(
                      tone: UiTone.warning,
                      icon: Icons.schedule_rounded,
                      title: l10n.resetExpiredTitle,
                      body: l10n.resetExpiredBody,
                      action: UiButton(
                        label: l10n.resetSendNew,
                        icon: Icons.refresh_rounded,
                        variant: UiButtonVariant.secondary,
                        size: UiButtonSize.sm,
                        loading: resending,
                        onPressed: resending ? null : resend,
                      ),
                    ),
                    const SizedBox(height: 18),
                  ] else if (limited.value) ...[
                    UiNotice(
                      tone: UiTone.error,
                      icon: Icons.warning_amber_rounded,
                      title: l10n.resetLimitTitle,
                      body: l10n.resetLimitBody,
                    ),
                    const SizedBox(height: 18),
                  ] else if (problem != null) ...[
                    UiNotice(
                      tone: UiTone.error,
                      icon: switch (problem.problem) {
                        ResetPasswordProblem.offline => Icons.wifi_off_rounded,
                        ResetPasswordProblem.unknownEmail => Icons.person_search_outlined,
                        _ => Icons.warning_amber_rounded,
                      },
                      title: switch (problem.problem) {
                        ResetPasswordProblem.offline => l10n.offlineTitle,
                        ResetPasswordProblem.unknownEmail => l10n.resetUnknownTitle,
                        _ => l10n.resetErrorTitle,
                      },
                      body: switch (problem.problem) {
                        ResetPasswordProblem.offline => l10n.offlineBody,
                        ResetPasswordProblem.unknownEmail => l10n.resetUnknownBody,
                        _ => l10n.serverErrorBody,
                      },
                    ),
                    const SizedBox(height: 18),
                  ],
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      l10n.resetCodeLabel,
                      style: ui.typography.strong(13, weight: FontWeight.w700, color: c.text),
                    ),
                  ),
                  CodeBoxes(controller: code, error: codeError.value),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      codeError.value ? l10n.resetCodeWrong : l10n.resetCodeHelp,
                      style: codeError.value
                          ? ui.text.meta.copyWith(color: c.danger)
                          : ui.text.meta,
                    ),
                  ),
                  if (!expired.value && !limited.value)
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('${l10n.verifyEmailResendPrompt} ', style: ui.text.meta),
                        if (wait.value > 0)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              l10n.verifyEmailResendIn(
                                '${wait.value ~/ 60}:${(wait.value % 60).toString().padLeft(2, '0')}',
                              ),
                              style: ui.text.meta.copyWith(
                                color: c.textTertiary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        else
                          UiPressable(
                            onTap: resending ? null : resend,
                            semanticLabel: l10n.verifyEmailResend,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text(
                                l10n.verifyEmailResend,
                                style: ui.text.meta.copyWith(
                                  color: c.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 14),
                  UiField(
                    label: l10n.resetNewPassword,
                    controller: password,
                    prefixIcon: Icons.lock_outline_rounded,
                    obscureText: hidden.value,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.newPassword],
                    error: passwordError.value ?? (showMissing && !rules.all ? '' : null),
                    suffix: UiButton(
                      label: hidden.value ? l10n.showPassword : l10n.hidePassword,
                      variant: UiButtonVariant.text,
                      size: UiButtonSize.sm,
                      onPressed: () => hidden.value = !hidden.value,
                    ),
                  ),
                  PasswordRulesView(password: passwordText, showMissing: showMissing),
                  const SizedBox(height: 16),
                  UiField(
                    label: l10n.resetRepeatPassword,
                    controller: repeat,
                    prefixIcon: Icons.lock_outline_rounded,
                    obscureText: hidden.value,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.newPassword],
                    error: mismatch ? l10n.resetMismatch : null,
                    onSubmitted: (_) => saving ? null : submit(),
                    suffix: matches
                        ? Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Icon(Icons.check_rounded, size: 20, color: c.success),
                          )
                        : null,
                  ),
                  const SizedBox(height: 22),
                  UiButton(
                    label: l10n.resetSave,
                    expand: true,
                    loading: saving,
                    onPressed: blocked == null && !saving ? submit : null,
                    reason: blocked,
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('${l10n.resetWrongEmailPrompt} ', style: ui.text.meta),
                      UiPressable(
                        onTap: otherEmail,
                        semanticLabel: l10n.resetWrongEmailLink,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            l10n.resetWrongEmailLink,
                            style: link.copyWith(fontSize: ui.text.meta.fontSize),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
