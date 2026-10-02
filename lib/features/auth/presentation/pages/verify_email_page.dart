import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_loading.dart';
import '../cubits/verify_email_cubit.dart';
import '../cubits/verify_email_state.dart';
import '../widgets/verification_code_input.dart';

class VerifyEmailPage extends StatelessWidget {
  const VerifyEmailPage({super.key, required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => serviceLocator<VerifyEmailCubit>(),
      child: _VerifyEmailView(email: email),
    );
  }
}

class _VerifyEmailView extends HookWidget {
  const _VerifyEmailView({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    final codeController = useTextEditingController();
    final colors = AppColors.of(context);

    void submit() {
      context.read<VerifyEmailCubit>().submit(
            email: email,
            code: codeController.text.trim(),
          );
    }

    void resendCode() {
      context.read<VerifyEmailCubit>().resendCode(email: email);
    }

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(
          'Verificar Correo',
          style: AppTypography.heading3(context),
        ),
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft),
          onPressed: () => context.go('/'),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: colors.border),
        ),
      ),
      body: BlocConsumer<VerifyEmailCubit, VerifyEmailState>(
        listener: (context, state) {
          if (state is VerifyEmailSucceeded) {
            ShadToaster.of(context).show(
              const ShadToast(
                title: Text('Éxito'),
                description: Text(
                    'Correo verificado exitosamente. Ya puedes iniciar sesión.'),
              ),
            );
            context.go('/');
          } else if (state is VerifyEmailFailed) {
            ShadToaster.of(context).show(
              ShadToast.destructive(
                title: const Text('Error'),
                description: Text(state.message),
              ),
            );
          } else if (state is CodeResentSucceeded) {
            ShadToaster.of(context).show(
              const ShadToast(
                title: Text('Código enviado'),
                description: Text(
                    'Se ha reenviado el código de verificación a tu correo.'),
              ),
            );
          } else if (state is CodeResentFailed) {
            ShadToaster.of(context).show(
              ShadToast.destructive(
                title: const Text('Error al reenviar'),
                description: Text(state.message),
              ),
            );
          }
        },
        builder: (context, state) {
          final isVerifying = state is VerifyEmailLoading;
          final isResending = state is CodeResentLoading;
          final isAnyLoading = isVerifying || isResending;

          return SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                    maxWidth: AppDimensions.maxWidthCompact),
                child: ListView(
                  padding: AppDimensions.paddingPage,
                  children: [
                    AppDimensions.gap16,
                    Container(
                      width: AppDimensions.iconHero,
                      height: AppDimensions.iconHero,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: AppDimensions.borderRadiusXl,
                      ),
                      child: Icon(
                        LucideIcons.mailCheck,
                        size: AppDimensions.iconXl,
                        color: colors.primary,
                      ),
                    ),
                    AppDimensions.gap24,
                    Text(
                      'Verificar correo electrónico',
                      style: AppTypography.heading1(context),
                      textAlign: TextAlign.center,
                    ),
                    AppDimensions.gap8,
                    Text(
                      'Hemos enviado un código de 6 dígitos a $email.',
                      style: AppTypography.bodyMedium(context).copyWith(
                        color: colors.textMuted,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    AppDimensions.gap32,
                    VerificationCodeInput(
                      controller: codeController,
                      length: 6,
                      onCompleted: (val) => submit(),
                    ),
                    AppDimensions.gap24,
                    isVerifying
                        ? const AppLoading()
                        : ShadButton(
                            onPressed: isAnyLoading ? null : submit,
                            width: double.infinity,
                            child: const Text('Verificar Cuenta'),
                          ),
                    AppDimensions.gap16,
                    Center(
                      child: ShadButton.ghost(
                        onPressed: isAnyLoading ? null : resendCode,
                        child: isResending
                            ? const AppLoading(size: 20)
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(LucideIcons.refreshCw,
                                      size: AppDimensions.iconSm,
                                      color: colors.primary),
                                  AppDimensions.hGap4,
                                  Text(
                                    'Reenviar código',
                                    style:
                                        AppTypography.bodyMedium(context)
                                            .copyWith(color: colors.primary),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
