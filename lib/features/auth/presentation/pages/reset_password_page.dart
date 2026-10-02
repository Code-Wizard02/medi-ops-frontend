import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_loading.dart';
import '../../domain/value_objects/password.dart';
import '../../domain/value_objects/verification_code.dart';
import '../cubits/reset_password_cubit.dart';
import '../cubits/reset_password_state.dart';
import '../widgets/auth_hero_panel.dart';
import '../widgets/auth_text_field.dart';

class ResetPasswordPage extends StatelessWidget {
  const ResetPasswordPage({super.key, required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    final formContent = BlocProvider(
      create: (context) => serviceLocator<ResetPasswordCubit>(),
      child: _ResetPasswordForm(email: email),
    );

    return Scaffold(
      backgroundColor: colors.background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth > AppDimensions.breakpointTablet;
          if (isDesktop) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppDimensions.maxWidthDesktop,
                  maxHeight: 700,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: AppDimensions.borderRadius3xl,
                    border: Border.all(color: colors.border),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 32,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Row(
                    children: [
                      Expanded(flex: 5, child: formContent),
                      const Expanded(flex: 6, child: AuthHeroPanel()),
                    ],
                  ),
                ),
              ),
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppDimensions.maxWidthCompact),
              child: formContent,
            ),
          );
        },
      ),
    );
  }
}

class _ResetPasswordForm extends HookWidget {
  const _ResetPasswordForm({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    final formKey = useMemoized(() => GlobalKey<FormState>());
    final codeController = useTextEditingController();
    final newPasswordController = useTextEditingController();

    final colors = AppColors.of(context);
    final l10n = AppLocalizations.of(context)!;

    void submit() {
      if (!formKey.currentState!.validate()) return;
      context.read<ResetPasswordCubit>().resetPassword(
            email: email,
            code: codeController.text,
            newPassword: newPasswordController.text,
          );
    }

    return BlocConsumer<ResetPasswordCubit, ResetPasswordState>(
      listener: (context, state) {
        if (state is ResetPasswordSuccess) {
          ShadToaster.of(context).show(
            ShadToast(
              title: const Text('Éxito'),
              description: Text(l10n.resetSuccess),
            ),
          );
          context.go('/');
        }
      },
      builder: (context, state) {
        final isLoading = state is ResetPasswordLoading;
        final errorMessage =
            state is ResetPasswordFailure ? state.message : null;

        return Center(
          child: SingleChildScrollView(
            padding: AppDimensions.paddingFormDesktop,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                  maxWidth: AppDimensions.maxWidthCompact),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: AppDimensions.iconHero,
                      height: AppDimensions.iconHero,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: AppDimensions.borderRadiusXl,
                      ),
                      child: Icon(
                        LucideIcons.shieldCheck,
                        size: AppDimensions.iconXl,
                        color: colors.primary,
                      ),
                    ),
                    AppDimensions.gap24,
                    Text(
                      l10n.resetPasswordTitle,
                      style: AppTypography.heading1(context),
                    ),
                    AppDimensions.gap8,
                    Text(
                      l10n.resetPasswordSubtitle,
                      style: AppTypography.bodyMedium(context).copyWith(
                        color: colors.textMuted,
                      ),
                    ),
                    AppDimensions.gap32,
                    AuthTextField(
                      controller: codeController,
                      label: l10n.codeLabel,
                      hintText: l10n.codeHint,
                      prefixIcon: LucideIcons.hash,
                      keyboardType: TextInputType.number,
                      validator: (value) =>
                          VerificationCode(value).validate(),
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
                      Container(
                        padding: AppDimensions.paddingCardCompact,
                        decoration: BoxDecoration(
                          color: colors.errorContainer,
                          borderRadius: AppDimensions.borderRadiusMd,
                        ),
                        child: Row(
                          children: [
                            Icon(LucideIcons.alertCircle,
                                size: AppDimensions.iconSm,
                                color: colors.error),
                            AppDimensions.hGap8,
                            Expanded(
                              child: Text(
                                errorMessage,
                                style: AppTypography.bodySmall(context)
                                    .copyWith(color: colors.onError),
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
                            child: Text(l10n.resetButton),
                          ),
                    AppDimensions.gap24,
                    Center(
                      child: ShadButton.ghost(
                        onPressed: () => context.go('/'),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.arrowLeft,
                                size: AppDimensions.iconSm,
                                color: colors.textMuted),
                            AppDimensions.hGap4,
                            Text(
                              'Volver al inicio de sesión',
                              style: AppTypography.bodyMedium(context).copyWith(
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
