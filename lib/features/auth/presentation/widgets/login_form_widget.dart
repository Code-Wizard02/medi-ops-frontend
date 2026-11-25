import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_loading.dart';
import '../../domain/entities/mfa_models.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/password.dart';
import '../cubits/auth_cubit.dart';
import '../cubits/auth_state.dart';
import 'auth_text_field.dart';

class LoginFormWidget extends HookWidget {
  const LoginFormWidget({super.key, this.tabSelector});

  final Widget? tabSelector;

  @override
  Widget build(BuildContext context) {
    final formKey = useMemoized(() => GlobalKey<FormState>());
    final mfaFormKey = useMemoized(() => GlobalKey<FormState>());
    final emailController = useTextEditingController();
    final passwordController = useTextEditingController();
    final totpController = useTextEditingController();

    final colors = AppColors.of(context);
    final l10n = AppLocalizations.of(context)!;

    void submit() {
      if (!formKey.currentState!.validate()) return;
      context.read<AuthCubit>().signIn(
            email: emailController.text.trim(),
            password: passwordController.text,
          );
    }

    void submitMfa() {
      if (!mfaFormKey.currentState!.validate()) return;
      context.read<AuthCubit>().verifyMfaChallenge(code: totpController.text);
    }

    return BlocListener<AuthCubit, AuthState>(
      listener: (context, state) {
        if (state is AccountNotVerified) {
          context.go('/verify-email', extra: state.email);
        } else if (state is MfaChallengeRequired &&
            !state.isSubmitting &&
            state.errorMessage == null) {
          totpController.clear();
        }
      },
      child: BlocBuilder<AuthCubit, AuthState>(
        builder: (context, state) {
          if (state is MfaChallengeRequired) {
            return _buildMfaChallengeForm(
              context: context,
              colors: colors,
              formKey: mfaFormKey,
              codeController: totpController,
              state: state,
              onSubmit: submitMfa,
              onCancel: () {
                totpController.clear();
                context.read<AuthCubit>().cancelMfaChallenge();
              },
            );
          }

          final isLoading = state is AuthLoading || state is Authenticated;
          final errorMessage = state is AuthFailureState ? state.message : null;

          return Form(
            key: formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.signInTab,
                  style: AppTypography.heading1(context),
                ),
                AppDimensions.gap8,
                Text(
                  l10n.signInSubtitle,
                  style: AppTypography.bodyMedium(context).copyWith(
                    color: colors.textMuted,
                  ),
                ),
                if (tabSelector != null) ...[
                  AppDimensions.gap24,
                  tabSelector!,
                ],
                AppDimensions.gap32,
                AuthTextField(
                  controller: emailController,
                  label: l10n.emailLabel,
                  hintText: l10n.emailHint,
                  prefixIcon: LucideIcons.mail,
                  keyboardType: TextInputType.emailAddress,
                  validator: (value) => Email(value).validate(),
                ),
                AppDimensions.gap16,
                AuthTextField(
                  controller: passwordController,
                  label: l10n.passwordLabel,
                  hintText: l10n.passwordHint,
                  prefixIcon: LucideIcons.lock,
                  isPassword: true,
                  validator: (value) => Password(value).validateNotEmpty(),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: ShadButton.ghost(
                    onPressed: () => context.push('/forgot-password'),
                    child: Text(l10n.forgotPasswordLink),
                  ),
                ),
                if (errorMessage != null) ...[
                  AppDimensions.gap16,
                  _ErrorBanner(message: errorMessage),
                ],
                AppDimensions.gap32,
                isLoading
                    ? const AppLoading()
                    : ShadButton(
                        onPressed: submit,
                        width: double.infinity,
                        child: Text(l10n.continueButton),
                      ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildMfaChallengeForm({
    required BuildContext context,
    required AppColors colors,
    required GlobalKey<FormState> formKey,
    required TextEditingController codeController,
    required MfaChallengeRequired state,
    required VoidCallback onSubmit,
    required VoidCallback onCancel,
  }) {
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppDimensions.space10),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: AppDimensions.borderRadiusMd,
                ),
                child: Icon(
                  LucideIcons.shieldCheck,
                  color: colors.primary,
                  size: 22,
                ),
              ),
              AppDimensions.hGap12,
              Expanded(
                child: Text(
                  'Verificación en dos pasos',
                  style: AppTypography.heading2(context),
                ),
              ),
            ],
          ),
          AppDimensions.gap12,
          Text(
            'Ingresa el código de 6 dígitos de tu aplicación autenticadora para ${state.challenge.email}.',
            style: AppTypography.bodyMedium(context).copyWith(
              color: colors.textMuted,
            ),
          ),
          AppDimensions.gap24,
          Text(
            'CÓDIGO DE VERIFICACIÓN',
            style: AppTypography.overline(context),
          ),
          AppDimensions.gap8,
          ShadInputFormField(
            controller: codeController,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            placeholder: const Text('000000'),
            leading: Padding(
              padding: const EdgeInsets.only(right: AppDimensions.space8),
              child: Icon(
                LucideIcons.keyRound,
                color: colors.textMuted,
                size: AppDimensions.iconMd,
              ),
            ),
            onSubmitted: (_) => onSubmit(),
            validator: (value) => isValidTotpCode(value)
                ? null
                : 'Ingresa un código numérico de 6 dígitos.',
          ),
          if (state.errorMessage != null) ...[
            AppDimensions.gap16,
            _ErrorBanner(message: state.errorMessage!),
          ],
          AppDimensions.gap24,
          state.isSubmitting
              ? const AppLoading()
              : ShadButton(
                  onPressed: onSubmit,
                  width: double.infinity,
                  child: const Text('Verificar e iniciar sesión'),
                ),
          AppDimensions.gap12,
          ShadButton.ghost(
            onPressed: state.isSubmitting ? null : onCancel,
            child: const Text('Volver al inicio de sesión'),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: AppDimensions.paddingCardCompact,
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Row(
        children: [
          Icon(
            LucideIcons.alertCircle,
            size: AppDimensions.iconSm,
            color: colors.error,
          ),
          AppDimensions.hGap8,
          Expanded(
            child: Text(
              message,
              style: AppTypography.bodySmall(context).copyWith(
                color: colors.onError,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
