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
    final emailController = useTextEditingController();
    final passwordController = useTextEditingController();

    final colors = AppColors.of(context);
    final l10n = AppLocalizations.of(context)!;

    void submit() {
      if (!formKey.currentState!.validate()) return;
      context.read<AuthCubit>().signIn(
            email: emailController.text.trim(),
            password: passwordController.text,
          );
    }

    return BlocListener<AuthCubit, AuthState>(
      listener: (context, state) {
        if (state is AccountNotVerified) {
          context.go('/verify-email', extra: state.email);
        }
      },
      child: BlocBuilder<AuthCubit, AuthState>(
        builder: (context, state) {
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
}