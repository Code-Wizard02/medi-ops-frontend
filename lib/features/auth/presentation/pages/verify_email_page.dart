import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/widgets/app_icon_badge.dart';
import '../../../../shared/widgets/app_loading.dart';
import '../../../../shared/widgets/app_primary_button.dart';
import '../../../../shared/widgets/app_toast.dart';
import '../cubits/verify_email_cubit.dart';
import '../cubits/verify_email_state.dart';
import '../widgets/auth_page_layout.dart';
import '../widgets/back_to_login_button.dart';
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

    void submit() {
      context.read<VerifyEmailCubit>().submit(
            email: email,
            code: codeController.text.trim(),
          );
    }

    void resendCode() {
      context.read<VerifyEmailCubit>().resendCode(email: email);
    }

    return AuthPageLayout(
      child: BlocConsumer<VerifyEmailCubit, VerifyEmailState>(
        listener: (context, state) {
          if (state is VerifyEmailSucceeded) {
            context.showSuccessToast(
              title: 'Éxito',
              message:
                  'Correo verificado exitosamente. Ya puedes iniciar sesión.',
            );
            context.go('/');
          } else if (state is VerifyEmailFailed) {
            context.showErrorToast(
              title: 'Error',
              message: state.message,
            );
          } else if (state is CodeResentSucceeded) {
            context.showSuccessToast(
              title: 'Código enviado',
              message: 'Se ha reenviado el código de verificación a tu correo.',
            );
          } else if (state is CodeResentFailed) {
            context.showErrorToast(
              title: 'Error al reenviar',
              message: state.message,
            );
          }
        },
        builder: (context, state) {
          final isVerifying = state is VerifyEmailLoading;
          final isResending = state is CodeResentLoading;
          final isAnyLoading = isVerifying || isResending;

          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(
                child: AppIconBadge(icon: LucideIcons.mailCheck),
              ),
              AppDimensions.gap24,
              Text(
                'Verificar correo electrónico',
                style: ShadTheme.of(context).textTheme.h1,
                textAlign: TextAlign.center,
              ),
              AppDimensions.gap8,
              Text(
                'Hemos enviado un código de 6 dígitos a $email.',
                style: ShadTheme.of(context).textTheme.muted,
                textAlign: TextAlign.center,
              ),
              AppDimensions.gap32,
              VerificationCodeInput(
                controller: codeController,
                length: 6,
                onCompleted: (val) => submit(),
              ),
              AppDimensions.gap24,
              AppPrimaryButton(
                onPressed: isAnyLoading ? null : submit,
                isLoading: isVerifying,
                label: 'Verificar Cuenta',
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
                            const Icon(LucideIcons.refreshCw,
                                size: AppDimensions.iconSm),
                            AppDimensions.hGap4,
                            const Text('Reenviar código'),
                          ],
                        ),
                ),
              ),
              AppDimensions.gap24,
              const BackToLoginButton(),
            ],
          );
        },
      ),
    );
  }
}