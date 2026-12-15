import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../domain/value_objects/email.dart';
import '../cubits/forgot_password_cubit.dart';
import '../cubits/forgot_password_state.dart';
import '../widgets/sign_in_layout.dart';
import 'reset_password_page.dart';

/// Recuperar la contraseña, paso 1 (propuesta de la etapa 26), en el marco de Ingresar.
///
/// El correo llega escrito desde Ingresar. Una nota avisa a quien entra con Google que su
/// cuenta no usa contraseña. Si el servidor limita las solicitudes, se dice que espere y se
/// ofrece usar el código que ya llegó.
class ForgotPasswordPage extends StatelessWidget {
  const ForgotPasswordPage({super.key, this.email});

  /// Lo que ya estaba escrito en Ingresar.
  final String? email;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => serviceLocator<ForgotPasswordCubit>(),
      child: _ForgotPasswordView(email: email ?? ''),
    );
  }
}

class _ForgotPasswordView extends HookWidget {
  const _ForgotPasswordView({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    final controller = useTextEditingController(text: email);
    final emailError = useState<String?>(null);
    final l10n = AppLocalizations.of(context)!;
    final ui = context.ui;
    final c = ui.colors;

    void submit() {
      final e = Email(controller.text).validate();
      emailError.value = e;
      if (e != null) return;
      context.read<ForgotPasswordCubit>().requestPasswordReset(controller.text.trim());
    }

    void back() => context.canPop() ? context.pop() : context.go('/');

    return SignInLayout(
      onBack: back,
      backLabel: l10n.forgotBack,
      child: BlocConsumer<ForgotPasswordCubit, ForgotPasswordState>(
        listener: (context, state) {
          if (state is ForgotPasswordSuccess) {
            context.push('/reset-password', extra: ResetPasswordArgs(state.email));
          }
        },
        builder: (context, state) {
          final loading = state is ForgotPasswordLoading;
          final failure = state is ForgotPasswordFailure ? state : null;
          final limited = failure?.problem == ForgotPasswordProblem.tooManyRequests;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SignInHeading(
                icon: const UiIconBox(icon: Icons.key_rounded, size: 56),
                title: l10n.forgotHeading,
                help: Text(l10n.forgotHelp),
              ),
              if (limited) ...[
                UiNotice(
                  tone: UiTone.warning,
                  icon: Icons.schedule_rounded,
                  title: l10n.forgotLimitTitle,
                  body: l10n.forgotLimitBody,
                  action: UiButton(
                    label: l10n.forgotHaveCode,
                    variant: UiButtonVariant.secondary,
                    size: UiButtonSize.sm,
                    onPressed: () => context.push(
                      '/reset-password',
                      extra: ResetPasswordArgs(controller.text.trim(), codeSent: false),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
              ] else if (failure != null) ...[
                UiNotice(
                  tone: UiTone.error,
                  icon: failure.problem == ForgotPasswordProblem.offline
                      ? Icons.wifi_off_rounded
                      : Icons.warning_amber_rounded,
                  title: failure.problem == ForgotPasswordProblem.offline
                      ? l10n.offlineTitle
                      : l10n.forgotErrorTitle,
                  body: failure.problem == ForgotPasswordProblem.offline
                      ? l10n.offlineBody
                      : l10n.serverErrorBody,
                ),
                const SizedBox(height: 18),
              ],
              UiField(
                label: l10n.emailLabel,
                controller: controller,
                hint: l10n.emailPlaceholder,
                prefixIcon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.send,
                autofillHints: const [AutofillHints.email],
                autofocus: email.isEmpty,
                error: emailError.value,
                onChanged: (_) => emailError.value = null,
                onSubmitted: (_) => loading || limited ? null : submit(),
              ),
              const SizedBox(height: 22),
              UiButton(
                label: l10n.sendCodeButton,
                expand: true,
                loading: loading,
                onPressed: loading || limited ? null : submit,
                reason: limited ? l10n.forgotLimitReason : null,
              ),
              const SizedBox(height: 20),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Image.asset(
                      'assets/images/google_logo.png',
                      width: 15,
                      height: 15,
                      errorBuilder: (_, _, _) =>
                          Icon(Icons.info_outline_rounded, size: 15, color: c.textTertiary),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(l10n.forgotGoogleNote, style: ui.text.meta.copyWith(height: 1.45)),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${l10n.forgotRememberedPrompt} ', style: ui.text.support),
                  UiPressable(
                    onTap: back,
                    semanticLabel: l10n.signInTab,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        l10n.signInTab,
                        style: ui.text.support.copyWith(
                          color: c.primary,
                          fontWeight: FontWeight.w800,
                        ),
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
