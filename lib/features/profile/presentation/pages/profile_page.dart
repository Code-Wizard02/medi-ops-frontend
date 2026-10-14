import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/presentation/utils/modal_utils.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const _ProfileView();
  }
}

class _ProfileView extends StatelessWidget {
  const _ProfileView();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return BlocBuilder<AuthCubit, AuthState>(
      builder: (context, state) {
        if (state is! Authenticated) {
          return const Center(child: Text('Sesión no encontrada.'));
        }

        final profile = state.profile;
        final doctor = profile.doctorProfile;

        return SingleChildScrollView(
          padding: AppDimensions.paddingPage,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Welcome Header
              Text(
                'Hola, ${profile.fullName ?? 'Doctor'}',
                style: AppTypography.heading2(context),
              ),
              Text(
                'Configura tu cuenta y perfil profesional',
                style: AppTypography.bodySmall(context)
                    .copyWith(color: colors.textMuted),
              ),
              AppDimensions.gap32,

              // Menu Items
              if (doctor != null) ...[
                _MenuContainer(
                  title: 'Información Profesional',
                  subtitle: 'Cédula, especialidad, estado y biografía',
                  icon: LucideIcons.stethoscope,
                  onTap: () => context.push('/profile/professional-info'),
                ),
                AppDimensions.gap16,
              ],
              _MenuContainer(
                title: 'Acuerdos de Privacidad',
                subtitle: 'Historial de consentimientos y términos',
                icon: LucideIcons.shieldCheck,
                onTap: () => context.push('/profile/privacy-history'),
              ),
              AppDimensions.gap16,
              _MenuContainer(
                title: 'Apariencia y Accesibilidad',
                subtitle: 'Tema, colores e idioma',
                icon: LucideIcons.palette,
                onTap: () => context.push('/profile/appearance-settings'),
              ),
              AppDimensions.gap16,
              _MenuContainer(
                title: 'Cuenta y Seguridad',
                subtitle: 'Información personal y cambio de contraseña',
                icon: LucideIcons.userCog,
                onTap: () => context.push('/profile/account-settings'),
              ),
              AppDimensions.gap32,

              // Logout Button
              SizedBox(
                width: double.infinity,
                child: ShadButton.destructive(
                  child: const Text('Cerrar Sesión'),
                  onPressed: () {
                    _showLogoutDialog(context);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showLogoutDialog(BuildContext context) {
    final authCubit = context.read<AuthCubit>();

    AppModalUtils.showResponsiveModal<void>(
      context: context,
      title: 'Cerrar sesión',
      description:
          '¿Deseas cerrar sesión en este dispositivo o en todos los dispositivos?',
      icon: LucideIcons.logOut,
      builder: (modalContext) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDimensions.space16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDimensions.gap16,
            ShadButton(
              onPressed: () {
                Navigator.of(modalContext).pop();
                authCubit.signOut(allDevices: false);
              },
              child: const Text('Solo en este dispositivo'),
            ),
            AppDimensions.gap8,
            ShadButton.outline(
              onPressed: () {
                Navigator.of(modalContext).pop();
                authCubit.signOut(allDevices: true);
              },
              child: const Text('En todos los dispositivos'),
            ),
            AppDimensions.gap16,
            ShadButton.ghost(
              onPressed: () => Navigator.of(modalContext).pop(),
              child: const Text('Cancelar'),
            ),
            if (MediaQuery.of(modalContext).size.width < 768)
              AppDimensions.gap16,
          ],
        ),
      ),
    );
  }
}

class _MenuContainer extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const _MenuContainer({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(AppDimensions.space16),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: AppDimensions.borderRadiusMd,
          border: Border.all(color: colors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppDimensions.space12),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: AppDimensions.borderRadiusMd,
              ),
              child: Icon(icon, color: colors.primary, size: 24),
            ),
            AppDimensions.hGap16,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.bodyLarge(context).copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: AppTypography.bodySmall(context).copyWith(
                      color: colors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, color: colors.textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}