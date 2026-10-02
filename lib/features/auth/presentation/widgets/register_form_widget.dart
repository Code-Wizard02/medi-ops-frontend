import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_loading.dart';
import '../../../privacy/presentation/cubits/privacy_config_cubit.dart';
import '../../../privacy/presentation/cubits/privacy_config_state.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/full_name.dart';
import '../../domain/value_objects/password.dart';
import '../cubits/register_cubit.dart';
import '../cubits/register_state.dart';
import 'auth_text_field.dart';
import 'privacy_notice_dialog.dart';

class RegisterFormWidget extends HookWidget {
  const RegisterFormWidget({super.key, this.tabSelector});

  final Widget? tabSelector;

  @override
  Widget build(BuildContext context) {
    final formKey = useMemoized(() => GlobalKey<FormState>());
    final nameController = useTextEditingController();
    final emailController = useTextEditingController();
    final passwordController = useTextEditingController();

    final colors = AppColors.of(context);
    final l10n = AppLocalizations.of(context)!;

    void submit() {
      if (!formKey.currentState!.validate()) return;

      final privacyState = context.read<PrivacyConfigCubit>().state;
      if (privacyState is! PrivacyConfigLoaded) return;

      context.read<RegisterCubit>().submit(
            fullName: nameController.text.trim(),
            email: emailController.text.trim(),
            password: passwordController.text,
            privacyVersion: privacyState.config.version,
          );
    }

    return BlocConsumer<RegisterCubit, RegisterState>(
      listener: (context, state) {
        if (state is RegisterSucceeded) {
          final registeredEmail = emailController.text.trim();
          nameController.clear();
          emailController.clear();
          passwordController.clear();
          context.go('/verify-email', extra: registeredEmail);
        }
      },
      builder: (context, state) {
        final isLoading = state is RegisterLoading;
        final errorMessage = state is RegisterFailed ? state.message : null;

        final privacyConfigState = context.watch<PrivacyConfigCubit>().state;
        final isPrivacyLoading = privacyConfigState is PrivacyConfigLoading ||
            privacyConfigState is PrivacyConfigInitial;
        final privacyVersion = privacyConfigState is PrivacyConfigLoaded
            ? privacyConfigState.config.version
            : null;
        final privacyError = privacyConfigState is PrivacyConfigFailure
            ? privacyConfigState.message
            : null;

        return Form(
          key: formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.signUpTitle,
                style: AppTypography.heading1(context),
              ),
              AppDimensions.gap8,
              Text(
                l10n.signUpSubtitle,
                style: AppTypography.bodyMedium(context).copyWith(
                  color: colors.textMuted,
                ),
              ),
              if (tabSelector != null) ...[
                AppDimensions.gap24,
                tabSelector!,
              ],
              AppDimensions.gap24,
              AuthTextField(
                controller: nameController,
                label: l10n.fullNameLabel,
                hintText: l10n.fullNameHint,
                prefixIcon: LucideIcons.user,
                validator: (value) => FullName(value).validate(),
              ),
              AppDimensions.gap16,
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
                validator: (value) => Password(value).validate(),
              ),
              AppDimensions.gap16,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FormField<bool>(
                    initialValue: false,
                    validator: (value) =>
                        value == true ? null : l10n.privacyNoticeRequired,
                    builder: (state) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              ShadCheckbox(
                                value: state.value ?? false,
                                onChanged: (value) => state.didChange(value),
                              ),
                              GestureDetector(
                                onTap: () => PrivacyNoticeDialog.show(context),
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '${l10n.privacyNoticeCheckbox} ',
                                        style: AppTypography.bodyMedium(context)
                                            .copyWith(
                                          color: colors.textMuted,
                                        ),
                                      ),
                                      TextSpan(
                                        text: l10n.privacyNoticeLink,
                                        style: AppTypography.bodyMedium(context)
                                            .copyWith(
                                          color: colors.primary,
                                          fontWeight: FontWeight.w600,
                                          decoration: TextDecoration.underline,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (state.hasError)
                            Padding(
                              padding: const EdgeInsets.only(
                                  left: AppDimensions.space12,
                                  top: AppDimensions.space4),
                              child: Text(
                                state.errorText!,
                                style: AppTypography.caption(context).copyWith(
                                  color: colors.error,
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
              if (errorMessage != null) ...[
                AppDimensions.gap16,
                Container(
                  padding: AppDimensions.paddingCardCompact,
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: AppDimensions.borderRadiusMd,
                  ),
                  child: Row(
                    children: [
                      Icon(LucideIcons.alertCircle,
                          size: AppDimensions.iconSm, color: colors.error),
                      AppDimensions.hGap8,
                      Expanded(
                        child: Text(
                          errorMessage,
                          style: AppTypography.bodySmall(context).copyWith(
                            color: colors.onError,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (privacyError != null) ...[
                AppDimensions.gap16,
                Container(
                  padding: AppDimensions.paddingCardCompact,
                  decoration: BoxDecoration(
                    color: colors.warningContainer,
                    borderRadius: AppDimensions.borderRadiusMd,
                  ),
                  child: Row(
                    children: [
                      Icon(LucideIcons.alertTriangle,
                          size: AppDimensions.iconSm, color: colors.warning),
                      AppDimensions.hGap8,
                      Expanded(
                        child: Text(
                          'Error cargando el aviso de privacidad: $privacyError',
                          style: AppTypography.bodySmall(context).copyWith(
                            color: colors.onWarning,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              AppDimensions.gap32,
              (isLoading || isPrivacyLoading)
                  ? const AppLoading()
                  : ShadButton(
                      onPressed: privacyVersion != null ? submit : null,
                      width: double.infinity,
                      child: Text(l10n.signUpButton),
                    ),
            ],
          ),
        );
      },
    );
  }
}