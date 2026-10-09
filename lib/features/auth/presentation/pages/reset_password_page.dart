import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/widgets/app_alert_banner.dart';
import '../../../../shared/widgets/app_icon_badge.dart';
import '../../../../shared/widgets/app_primary_button.dart';
import '../../../../shared/widgets/app_toast.dart';
import '../../domain/value_objects/password.dart';
import '../../domain/value_objects/verification_code.dart';
import '../cubits/reset_password_cubit.dart';
import '../cubits/reset_password_state.dart';
import '../widgets/auth_page_layout.dart';
import '../widgets/auth_text_field.dart';
import '../widgets/back_to_login_button.dart';

class ResetPasswordPage extends StatelessWidget {
  const ResetPasswordPage({super.key, required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => serviceLocator<ResetPasswordCubit>(),
      child: _ResetPasswordView(email: email),
    );
  }
}

class _ResetPasswordView extends HookWidget {
  const _ResetPasswordView({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    final formKey = useMemoized(() => GlobalKey<FormState>());
    final codeController = useTextEditingController();
    final newPasswordController = useTextEditingController();
    final l10n = AppLocalizations.of(context)!;

    void submit() {
      if (!formKey.currentState!.validate()) return;
      context.read<ResetPasswordCubit>().resetPassword(
            email: email,
            code: codeController.text,
            newPassword: newPasswordController.text,
          );
    }

    return AuthPageLayout(
      child: BlocConsumer<ResetPasswordCubit, ResetPasswordState>(
        listener: (context, state) {
          if (state is ResetPasswordSuccess) {
            context.showSuccessToast(
              title: 'Éxito',
              message: l10n.resetSuccess,
            );
            context.go('/');
          }
        },
        builder: (context, state) {
          final isLoading = state is ResetPasswordLoading;
          final errorMessage =
              state is ResetPasswordFailure ? state.message : null;

          return Form(
            key: formKey,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(
                  child: AppIconBadge(icon: LucideIcons.shieldCheck),
                ),
                AppDimensions.gap24,
                Text(
                  l10n.resetPasswordTitle,
                  style: ShadTheme.of(context).textTheme.h1,
                  textAlign: TextAlign.center,
                ),
                AppDimensions.gap8,
                Text(
                  l10n.resetPasswordSubtitle,
                  style: ShadTheme.of(context).textTheme.muted,
                  textAlign: TextAlign.center,
                ),
                AppDimensions.gap32,
                AuthTextField(
                  controller: codeController,
                  label: l10n.codeLabel,
                  hintText: l10n.codeHint,
                  prefixIcon: LucideIcons.hash,
                  keyboardType: TextInputType.number,
                  validator: (value) => VerificationCode(value).validate(),
                ),
                AppDimensions.gap16,
                AuthTextField(
                  controller: newPasswordController,
                  label: l10n.newPasswordLabel,
                  hintText: l10n.passwordHint,
                  prefixIcon: LucideIcons.lock,
                  isPassword: true,
                  validator: (value) => Password(value).validate(),
                ),
                if (errorMessage != null) ...[
                  AppDimensions.gap16,
                  AppAlertBanner.error(errorMessage),
                ],
                AppDimensions.gap32,
                AppPrimaryButton(
                  onPressed: submit,
                  isLoading: isLoading,
                  label: l10n.resetButton,
                ),
                AppDimensions.gap24,
                const BackToLoginButton(),
              ],
            ),
          );
        },
      ),
    );
  }
}