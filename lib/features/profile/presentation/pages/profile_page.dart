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
import '../../domain/entities/organization_context.dart';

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
                'Hola, ${profile.fullName ?? profile.email}',
                style: AppTypography.heading2(context),
              ),
              Text(
                'Configura tu cuenta y perfil profesional',
                style: AppTypography.bodySmall(context)
                    .copyWith(color: colors.textMuted),
              ),
              AppDimensions.gap32,

              // Mis organizaciones (HU-007a)
              if (profile.memberships.isNotEmpty) ...[
                Text('Mis organizaciones',
                    style: AppTypography.labelLarge(context)
                        .copyWith(color: colors.textMuted)),
                AppDimensions.gap12,
                for (final m in profile.memberships) ...[
                  _OrganizationTile(
                    membership: m,
                    isActive: m.organizationId == profile.activeOrganizationId,
                  ),
                  AppDimensions.gap8,
                ],
                AppDimensions.gap24,
              ],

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
                title: 'Mi expediente',
                subtitle: 'Mis datos como paciente y quién me representa',
                icon: LucideIcons.heartPulse,
                onTap: () => context.push('/profile/patient'),
              ),
              AppDimensions.gap16,
              _MenuContainer(
                title: 'Mis citas',
                subtitle: 'Agendar, cambiar o cancelar mis citas y las de mis representados',
                icon: LucideIcons.calendarDays,
                onTap: () => context.push('/citas'),
              ),
              AppDimensions.gap16,
              _MenuContainer(
                title: 'Mis pagos',
                subtitle: 'Historial de pagos electrónicos, recibos y reembolsos',
                icon: LucideIcons.creditCard,
                onTap: () => context.push('/mis-pagos'),
              ),
              AppDimensions.gap16,
              _MenuContainer(
                title: 'Mis representados',
                subtitle: 'Pacientes que represento y lo que puedo hacer por ellos',
                icon: LucideIcons.users,
                onTap: () => context.push('/profile/represented'),
              ),
              AppDimensions.gap16,
              _MenuContainer(
                title: 'Directorio de clínicas',
                subtitle: 'Busca organizaciones y consulta tus solicitudes de alta',
                icon: LucideIcons.building2,
                onTap: () => context.push('/directorio'),
              ),
              AppDimensions.gap16,
              _MenuContainer(
                title: 'Mis invitaciones',
                subtitle: 'Invitaciones recibidas para unirte a un equipo',
                icon: LucideIcons.mailOpen,
                onTap: () => context.push('/profile/invitations'),
              ),
              AppDimensions.gap16,
              _MenuContainer(
                title: 'Notificaciones y WhatsApp',
                subtitle: 'Canales de aviso, consentimiento de WhatsApp y recordatorios',
                icon: LucideIcons.bell,
                onTap: () => context.push('/notificaciones/preferencias'),
              ),
              AppDimensions.gap16,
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
                title: 'Seguridad y verificación en dos pasos',
                subtitle: 'Configura tu autenticador TOTP (2FA) y revisa requisitos',
                icon: LucideIcons.keyRound,
                onTap: () => context.push('/profile/seguridad'),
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

String _date(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

class _OrganizationTile extends StatelessWidget {
  const _OrganizationTile({required this.membership, required this.isActive});

  final OrganizationContext membership;
  final bool isActive;

  static const _types = {
    'SOLO_PRACTICE': 'Consultorio',
    'CLINIC': 'Clínica',
    'MEDICAL_CENTER': 'Centro médico',
  };
  static const _governance = {
    'OWNER': 'Propietario',
    'ADMIN': 'Administrador',
    'MEMBER': 'Miembro',
  };
  static const _operational = {
    'DOCTOR': 'Médico',
    'NURSE': 'Enfermería',
    'RECEPTIONIST': 'Recepción',
    'NONE': 'Sólo gestión',
  };
  static const _status = {
    'ACTIVE': 'Activa',
    'SUSPENDED': 'Suspendida',
    'PENDING': 'Pendiente',
  };

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final m = membership;
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        border: Border.all(color: isActive ? colors.primary : colors.border),
        borderRadius: AppDimensions.borderRadiusLg,
      ),
      child: Row(
        children: [
          Icon(LucideIcons.building,
              color: isActive ? colors.primary : colors.textMuted),
          AppDimensions.hGap12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.name.isNotEmpty ? m.name : m.organizationId,
                    style: AppTypography.labelLarge(context)),
                AppDimensions.gap4,
                Text(
                  '${_types[m.type] ?? m.type} · '
                  '${_governance[m.governanceRole] ?? m.governanceRole} · '
                  '${_operational[m.operationalRole] ?? m.operationalRole}',
                  style: AppTypography.bodySmall(context)
                      .copyWith(color: colors.textMuted),
                ),
                if (m.memberSince != null) ...[
                  AppDimensions.gap4,
                  Text(
                    'Miembro desde ${_date(m.memberSince!.toLocal())}',
                    style: AppTypography.bodySmall(context)
                        .copyWith(color: colors.textMuted),
                  ),
                ],
              ],
            ),
          ),
          Text(
            isActive ? 'En uso' : (_status[m.status] ?? m.status),
            style: AppTypography.bodySmall(context).copyWith(
              color: m.status == 'ACTIVE' ? colors.primary : colors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
