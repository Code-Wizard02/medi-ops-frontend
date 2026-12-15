import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/password.dart';
import '../cubits/auth_cubit.dart';
import '../cubits/auth_state.dart';
import '../pages/verify_email_page.dart';
import 'sign_in_layout.dart';

/// Formulario de ingreso (propuesta M01): un título, campos con etiqueta, «Ingresar»,
/// Google y el enlace para crear cuenta. El error del servidor va en un aviso arriba de
/// los campos, que conservan lo escrito.
class LoginFormWidget extends HookWidget {
  const LoginFormWidget({
    super.key,
    required this.onGoogle,
    required this.onCreateAccount,
    this.verifiedEmail,
    this.passwordChangedEmail,
  });

  final VoidCallback onGoogle;
  final VoidCallback onCreateAccount;

  /// Recién verificado: el correo va escrito y la contraseña lista para escribirse.
  final String? verifiedEmail;

  /// Recién cambiada la contraseña: igual que [verifiedEmail], con su aviso.
  final String? passwordChangedEmail;

  @override
  Widget build(BuildContext context) {
    final email = useTextEditingController(text: verifiedEmail ?? passwordChangedEmail ?? '');
    final password = useTextEditingController();
    final hidden = useState(true);
    final emailError = useState<String?>(null);
    final passwordError = useState<String?>(null);
    // Tras «No pudimos ingresar» la contraseña queda en rojo hasta que se corrige.
    final passwordEdited = useState(false);
    final l10n = AppLocalizations.of(context)!;

    void submit() {
      final e = Email(email.text).validate();
      final p = Password(password.text).validateNotEmpty();
      emailError.value = e;
      passwordError.value = p;
      if (e != null || p != null) return;
      passwordEdited.value = false;
      TextInput.finishAutofillContext();
      context.read<AuthCubit>().signIn(email: email.text.trim(), password: password.text);
    }

    return BlocConsumer<AuthCubit, AuthState>(
      listener: (context, state) {
        if (state is AccountNotVerified) {
          context.go('/verify-email', extra: VerifyEmailArgs(state.email, fromSignIn: true));
        }
      },
      builder: (context, state) {
        final loading = state is AuthSigningIn || state is Authenticated;
        final serverError = state is AuthFailureState ? state.message : null;
        return AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SignInHeading(title: l10n.signInHeading, help: Text(l10n.signInHelp)),
              if (serverError != null) ...[
                UiNotice(
                  tone: UiTone.error,
                  icon: Icons.warning_amber_rounded,
                  title: l10n.signInErrorTitle,
                  body: serverError,
                ),
                const SizedBox(height: 18),
              ] else if (passwordChangedEmail != null) ...[
                UiNotice(
                  tone: UiTone.success,
                  icon: Icons.check_circle_outline_rounded,
                  title: l10n.passwordChangedTitle,
                  body: l10n.passwordChangedBody,
                ),
                const SizedBox(height: 18),
              ] else if (verifiedEmail != null) ...[
                UiNotice(
                  tone: UiTone.success,
                  icon: Icons.check_circle_outline_rounded,
                  title: l10n.emailVerifiedTitle,
                  body: l10n.emailVerifiedBody,
                ),
                const SizedBox(height: 18),
              ],
              UiField(
                label: l10n.emailLabel,
                controller: email,
                hint: l10n.emailPlaceholder,
                prefixIcon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email, AutofillHints.username],
                error: emailError.value,
                onChanged: (_) => emailError.value = null,
              ),
              const SizedBox(height: 16),
              UiField(
                label: l10n.passwordLabel,
                controller: password,
                prefixIcon: Icons.lock_outline_rounded,
                obscureText: hidden.value,
                autofocus: verifiedEmail != null || passwordChangedEmail != null,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                error:
                    passwordError.value ??
                    (serverError != null && !passwordEdited.value ? '' : null),
                onChanged: (_) {
                  passwordError.value = null;
                  passwordEdited.value = true;
                },
                onSubmitted: (_) => loading ? null : submit(),
                suffix: UiButton(
                  label: hidden.value ? l10n.showPassword : l10n.hidePassword,
                  variant: UiButtonVariant.text,
                  size: UiButtonSize.sm,
                  onPressed: () => hidden.value = !hidden.value,
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: UiButton(
                    label: l10n.forgotPasswordLink,
                    variant: UiButtonVariant.text,
                    size: UiButtonSize.sm,
                    onPressed: () => context.push('/forgot-password', extra: email.text.trim()),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              UiButton(
                label: l10n.signInButton,
                expand: true,
                loading: loading,
                onPressed: loading ? null : submit,
              ),
              SignInAlternatives(
                onGoogle: onGoogle,
                prompt: l10n.firstTimePrompt,
                linkLabel: l10n.createAccountLink,
                onLink: onCreateAccount,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// «o» · Continuar con Google · y el enlace para cambiar entre ingresar y crear cuenta.
class SignInAlternatives extends StatelessWidget {
  const SignInAlternatives({
    super.key,
    required this.onGoogle,
    required this.prompt,
    required this.linkLabel,
    required this.onLink,
  });

  final VoidCallback onGoogle;
  final String prompt;
  final String linkLabel;
  final VoidCallback onLink;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final l10n = AppLocalizations.of(context)!;
    final line = Expanded(child: Container(height: 1, color: ui.colors.border));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Row(
            children: [
              line,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(l10n.orSeparator, style: ui.text.meta),
              ),
              line,
            ],
          ),
        ),
        GoogleSignInButton(onTap: onGoogle, label: l10n.continueWithGoogle),
        const SizedBox(height: 24),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('$prompt ', style: ui.text.support),
            UiPressable(
              onTap: onLink,
              semanticLabel: linkLabel,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  linkLabel,
                  style: ui.text.support.copyWith(
                    color: ui.colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Botón secundario de ancho completo con el logo de Google.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({super.key, required this.onTap, required this.label});

  /// Null lo muestra apagado (p. ej. mientras sale hacia Google).
  final VoidCallback? onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return UiPressable(
      onTap: onTap,
      semanticLabel: label,
      focusRadius: ui.shape.pillRadius,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: ui.colors.surface,
          borderRadius: ui.shape.pillRadius,
          border: Border.all(color: ui.colors.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              'assets/images/google_logo.png',
              width: 20,
              height: 20,
              errorBuilder: (_, _, _) =>
                  Icon(Icons.language_rounded, size: 20, color: ui.colors.text),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ui.typography.strong(15, weight: FontWeight.w700, color: ui.colors.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
