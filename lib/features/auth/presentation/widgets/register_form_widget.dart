import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../privacy/presentation/cubits/privacy_config_cubit.dart';
import '../../../privacy/presentation/cubits/privacy_config_state.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/full_name.dart';
import '../../domain/value_objects/password.dart';
import '../cubits/register_cubit.dart';
import '../cubits/register_state.dart';
import 'privacy_notice_dialog.dart';
import 'sign_in_layout.dart';

/// Crear cuenta, con el mismo marco que Ingresar: encabezado centrado, campos con
/// etiqueta, el aviso de privacidad como casilla cuadrada y los errores en un aviso
/// arriba de los campos, que conservan lo escrito.
class RegisterFormWidget extends HookWidget {
  const RegisterFormWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final name = useTextEditingController();
    final email = useTextEditingController();
    final password = useTextEditingController();
    final hidden = useState(true);
    final accepted = useState(false);
    final nameError = useState<String?>(null);
    final emailError = useState<String?>(null);
    final passwordError = useState<String?>(null);
    final privacyError = useState<String?>(null);
    final l10n = AppLocalizations.of(context)!;

    void submit() {
      final n = FullName(name.text).validate();
      final e = Email(email.text).validate();
      final p = Password(password.text).validate();
      final a = accepted.value ? null : l10n.privacyNoticeRequired;
      nameError.value = n;
      emailError.value = e;
      passwordError.value = p;
      privacyError.value = a;
      if (n != null || e != null || p != null || a != null) return;
      final privacy = context.read<PrivacyConfigCubit>().state;
      if (privacy is! PrivacyConfigLoaded) return;
      TextInput.finishAutofillContext();
      context.read<RegisterCubit>().submit(
        fullName: name.text.trim(),
        email: email.text.trim(),
        password: password.text,
        privacyVersion: privacy.config.version,
      );
    }

    return BlocConsumer<RegisterCubit, RegisterState>(
      listener: (context, state) {
        if (state is RegisterSucceeded) {
          context.go('/verify-email', extra: email.text.trim());
        }
      },
      builder: (context, state) {
        final loading = state is RegisterLoading;
        final serverError = state is RegisterFailed ? state.message : null;
        final privacy = context.watch<PrivacyConfigCubit>().state;
        final privacyReady = privacy is PrivacyConfigLoaded;
        final privacyFailure = privacy is PrivacyConfigFailure ? privacy.message : null;

        return AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SignInHeading(title: l10n.signUpTitle, help: Text(l10n.signUpSubtitle)),
              if (serverError != null) ...[
                UiNotice(
                  tone: UiTone.error,
                  icon: Icons.warning_amber_rounded,
                  title: l10n.signUpErrorTitle,
                  body: serverError,
                ),
                const SizedBox(height: 18),
              ],
              if (privacyFailure != null) ...[
                UiNotice(
                  tone: UiTone.warning,
                  icon: Icons.warning_amber_rounded,
                  title: l10n.privacyLoadErrorTitle,
                  body: privacyFailure,
                  action: UiButton(
                    label: l10n.retry,
                    variant: UiButtonVariant.text,
                    size: UiButtonSize.sm,
                    onPressed: context.read<PrivacyConfigCubit>().fetchCurrentConfig,
                  ),
                ),
                const SizedBox(height: 18),
              ],
              UiField(
                label: l10n.fullNameLabel,
                controller: name,
                hint: l10n.fullNameHint,
                prefixIcon: Icons.person_outline_rounded,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                error: nameError.value,
                onChanged: (_) => nameError.value = null,
              ),
              const SizedBox(height: 16),
              UiField(
                label: l10n.emailLabel,
                controller: email,
                hint: l10n.emailPlaceholder,
                prefixIcon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                error: emailError.value,
                onChanged: (_) => emailError.value = null,
              ),
              const SizedBox(height: 16),
              UiField(
                label: l10n.passwordLabel,
                controller: password,
                prefixIcon: Icons.lock_outline_rounded,
                obscureText: hidden.value,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                help: l10n.passwordRulesHelp,
                error: passwordError.value,
                onChanged: (_) => passwordError.value = null,
                onSubmitted: (_) => loading ? null : submit(),
                suffix: UiButton(
                  label: hidden.value ? l10n.showPassword : l10n.hidePassword,
                  variant: UiButtonVariant.text,
                  size: UiButtonSize.sm,
                  onPressed: () => hidden.value = !hidden.value,
                ),
              ),
              const SizedBox(height: 18),
              _PrivacyCheck(
                value: accepted.value,
                error: privacyError.value,
                onChanged: (v) {
                  accepted.value = v;
                  privacyError.value = null;
                },
              ),
              const SizedBox(height: 22),
              UiButton(
                label: l10n.signUpButton,
                expand: true,
                loading: loading,
                onPressed: loading || !privacyReady ? null : submit,
                reason: privacyReady || privacyFailure != null ? null : l10n.privacyLoadingReason,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Casilla cuadrada para aceptar el aviso de privacidad. Toda la frase marca la casilla;
/// el enlace abre el aviso.
class _PrivacyCheck extends StatelessWidget {
  const _PrivacyCheck({required this.value, required this.onChanged, this.error});

  final bool value;
  final ValueChanged<bool> onChanged;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final l10n = AppLocalizations.of(context)!;
    final hasError = error != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Semantics(
              checked: value,
              label: '${l10n.privacyNoticeCheckbox} ${l10n.privacyNoticeLink}',
              child: UiPressable(
                onTap: () => onChanged(!value),
                focusRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: value ? c.primary : c.surface,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: value ? c.primary : (hasError ? c.danger : c.border),
                        width: 1.6,
                      ),
                    ),
                    child: value ? Icon(Icons.check_rounded, size: 16, color: c.onPrimary) : null,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  GestureDetector(
                    onTap: () => onChanged(!value),
                    child: Text('${l10n.privacyNoticeCheckbox} ', style: ui.text.support),
                  ),
                  UiPressable(
                    onTap: () => PrivacyNoticeDialog.show(context),
                    semanticLabel: l10n.privacyNoticeLink,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        l10n.privacyNoticeLink,
                        style: ui.text.support.copyWith(
                          color: c.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(left: 38, top: 2),
            child: Text(error!, style: ui.text.meta.copyWith(color: c.danger)),
          ),
      ],
    );
  }
}
