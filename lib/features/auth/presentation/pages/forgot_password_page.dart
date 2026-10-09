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
import '../../domain/value_objects/email.dart';
import '../cubits/forgot_password_cubit.dart';
import '../cubits/forgot_password_state.dart';
import '../widgets/auth_page_layout.dart';
import '../widgets/auth_text_field.dart';
import '../widgets/back_to_login_button.dart';

class ForgotPasswordPage extends StatelessWidget {
  const ForgotPasswordPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => serviceLocator<ForgotPasswordCubit>(),
      child: const _ForgotPasswordView(),
    );
  }
}

class _ForgotPasswordView extends HookWidget {
  const _ForgotPasswordView();

  @override
  Widget build(BuildContext context) {
    final formKey = useMemoized(() => GlobalKey<FormState>());
    final emailController = useTextEditingController();
    final l10n = AppLocalizations.of(context)!;

    void submit() {
      if (!formKey.currentState!.validate()) return;
      context.read<ForgotPasswordCubit>().requestPasswordReset(
            emailController.text.trim(),
          );
    }

    return AuthPageLayout(
      child: BlocConsumer<ForgotPasswordCubit, ForgotPasswordState>(
        listener: (context, state) {
          if (state is ForgotPasswordSuccess) {
            context.push('/reset-password', extra: state.email);
          }
        },
        builder: (context, state) {
          final isLoading = state is ForgotPasswordLoading;
          final errorMessage =
              state is ForgotPasswordFailure ? state.message : null;

          return Form(
            key: formKey,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(
                  child: AppIconBadge(icon: LucideIcons.keyRound),
                ),
                AppDimensions.gap24,
                Text(
                  l10n.forgotPasswordTitle,
                  style: ShadTheme.of(context).textTheme.h1,
                  textAlign: TextAlign.center,
                ),
                AppDimensions.gap8,
                Text(
                  l10n.forgotPasswordSubtitle,
                  style: ShadTheme.of(context).textTheme.muted,
                  textAlign: TextAlign.center,
                ),
                AppDimensions.gap32,
                AuthTextField(
                  controller: emailController,
                  label: l10n.emailLabel,
                  hintText: l10n.emailHint,
                  prefixIcon: LucideIcons.mail,
                  keyboardType: TextInputType.emailAddress,
                  validator: (value) => Email(value).validate(),
                ),
                if (errorMessage != null) ...[
                  AppDimensions.gap16,
                  AppAlertBanner.error(errorMessage),
                ],
                AppDimensions.gap32,
                AppPrimaryButton(
                  onPressed: submit,
                  isLoading: isLoading,
                  label: l10n.sendCodeButton,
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