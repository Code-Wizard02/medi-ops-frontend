import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_loading.dart';
import '../cubits/change_password_cubit.dart';
import '../cubits/change_password_state.dart';

/// Card-based form for changing the current password.
class ChangePasswordFormWidget extends StatelessWidget {
  const ChangePasswordFormWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => serviceLocator<ChangePasswordCubit>(),
      child: const _ChangePasswordFormContent(),
    );
  }
}

class _ChangePasswordFormContent extends StatefulWidget {
  const _ChangePasswordFormContent();

  @override
  State<_ChangePasswordFormContent> createState() =>
      _ChangePasswordFormContentState();
}

class _ChangePasswordFormContentState
    extends State<_ChangePasswordFormContent> {
  final _oldPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  bool _obscureOldPassword = true;
  bool _obscureNewPassword = true;

  @override
  void dispose() {
    _oldPasswordController.dispose();
    _newPasswordController.dispose();
    super.dispose();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    context.read<ChangePasswordCubit>().changePassword(
          oldPassword: _oldPasswordController.text,
          newPassword: _newPasswordController.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return BlocConsumer<ChangePasswordCubit, ChangePasswordState>(
      listener: (context, state) {
        if (state is ChangePasswordSuccess) {
          ShadToaster.of(context).show(
            const ShadToast(
              title: Text('Éxito'),
              description: Text('Contraseña actualizada con éxito'),
            ),
          );
          _oldPasswordController.clear();
          _newPasswordController.clear();
        } else if (state is ChangePasswordFailure) {
          ShadToaster.of(context).show(
            ShadToast.destructive(
              title: const Text('Error'),
              description: Text(state.message),
            ),
          );
        }
      },
      builder: (context, state) {
        final isLoading = state is ChangePasswordLoading;

        return Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: AppDimensions.borderRadiusXl,
            border: Border.all(color: colors.border),
          ),
          child: Padding(
            padding: AppDimensions.paddingCard,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Cambiar contraseña',
                  style: AppTypography.heading2(context),
                  textAlign: TextAlign.center,
                ),
                AppDimensions.gap24,
                ShadInputFormField(
                  controller: _oldPasswordController,
                  obscureText: _obscureOldPassword,
                  enabled: !isLoading,
                  placeholder: const Text('Contraseña actual'),
                  leading: Padding(
                    padding:
                        const EdgeInsets.only(right: AppDimensions.space8),
                    child: Icon(LucideIcons.lock,
                        size: AppDimensions.iconMd, color: colors.textMuted),
                  ),
                  trailing: GestureDetector(
                    onTap: () {
                      setState(() {
                        _obscureOldPassword = !_obscureOldPassword;
                      });
                    },
                    child: Icon(
                      _obscureOldPassword
                          ? LucideIcons.eyeOff
                          : LucideIcons.eye,
                      size: AppDimensions.iconMd,
                      color: colors.textMuted,
                    ),
                  ),
                ),
                AppDimensions.gap16,
                ShadInputFormField(
                  controller: _newPasswordController,
                  obscureText: _obscureNewPassword,
                  enabled: !isLoading,
                  placeholder: const Text('Nueva contraseña'),
                  leading: Padding(
                    padding:
                        const EdgeInsets.only(right: AppDimensions.space8),
                    child: Icon(LucideIcons.keyRound,
                        size: AppDimensions.iconMd, color: colors.textMuted),
                  ),
                  trailing: GestureDetector(
                    onTap: () {
                      setState(() {
                        _obscureNewPassword = !_obscureNewPassword;
                      });
                    },
                    child: Icon(
                      _obscureNewPassword
                          ? LucideIcons.eyeOff
                          : LucideIcons.eye,
                      size: AppDimensions.iconMd,
                      color: colors.textMuted,
                    ),
                  ),
                ),
                AppDimensions.gap32,
                isLoading
                    ? const AppLoading()
                    : ShadButton(
                        onPressed: _submit,
                        width: double.infinity,
                        child: const Text('Actualizar contraseña'),
                      ),
              ],
            ),
          ),
        );
      },
    );
  }
}
