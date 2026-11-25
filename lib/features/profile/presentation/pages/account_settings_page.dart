import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../auth/presentation/widgets/change_password_form_widget.dart';

class AccountSettingsPage extends StatelessWidget {
  const AccountSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: colors.textHeading),
          onPressed: () => context.pop(),
        ),
        title:
            Text('Cuenta y Seguridad', style: AppTypography.heading3(context)),
      ),
      body: BlocBuilder<AuthCubit, AuthState>(
        builder: (context, state) {
          if (state is! Authenticated) {
            return const Center(child: Text('Sesión no encontrada.'));
          }

          final profile = state.profile;

          return SingleChildScrollView(
            padding: AppDimensions.paddingPage,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSection(
                  context: context,
                  title: 'Información Personal',
                  child: Column(
                    children: [
                      _infoRow(
                          'Nombre', profile.fullName ?? 'Sin nombre', context),
                      _infoRow('Correo', profile.email, context),
                      if (profile.phoneNumber != null)
                        _infoRow('Teléfono', profile.phoneNumber!, context),
                    ],
                  ),
                ),
                AppDimensions.gap24,
                _buildSection(
                  context: context,
                  title: 'Verificación en dos pasos (MFA)',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Activa o desactiva tu autenticador TOTP y consulta si alguna '
                        'de tus organizaciones lo exige.',
                        style: AppTypography.bodySmall(context)
                            .copyWith(color: colors.textMuted),
                      ),
                      AppDimensions.gap12,
                      ShadButton.outline(
                        leading: const Icon(LucideIcons.shieldCheck, size: 16),
                        onPressed: () => context.push('/profile/seguridad'),
                        child: const Text('Configurar verificación en dos pasos'),
                      ),
                    ],
                  ),
                ),
                AppDimensions.gap24,
                const ChangePasswordFormWidget(),
                AppDimensions.gap32,
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSection({
    required BuildContext context,
    required String title,
    required Widget child,
  }) {
    final colors = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppDimensions.borderRadiusMd,
        border: Border.all(color: colors.border),
      ),
      padding: const EdgeInsets.all(AppDimensions.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: AppTypography.heading3(context)),
          AppDimensions.gap16,
          child,
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value, BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: AppTypography.bodySmall(context).copyWith(
                fontWeight: FontWeight.w600,
                color: colors.textMuted,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: AppTypography.bodySmall(context),
            ),
          ),
        ],
      ),
    );
  }
}