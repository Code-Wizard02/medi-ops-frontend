import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../../shared/widgets/app_loading.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../components/subject_home.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthCubit, AuthState>(
      listener: (context, state) {
        if (state is Unauthenticated) {
          context.go('/');
        }
      },
      child: const _HomeView(),
    );
  }
}

class _HomeView extends HookWidget {
  const _HomeView();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: BlocConsumer<OrganizationsCubit, OrganizationsState>(
        listener: (context, state) {},
        builder: (context, state) {
          if (state is OrganizationsLoading) {
            return const AppLoading.page(message: 'Cargando dashboard...');
          }

          if (state is OrganizationsFailureState) {
            return _buildErrorState(context, state.message);
          }

          if (state is ActiveOrganizationLoaded &&
              state.organizationId == null) {
            final authState = context.read<AuthCubit>().state;
            // Sólo una membresía vigente puede ser el contexto activo (HU-006b).
            final active = authState is Authenticated
                ? authState.profile.memberships
                    .where((m) => m.status == 'ACTIVE')
                    .firstOrNull
                : null;
            if (active != null) {
              final orgId = active.organizationId;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) {
                  context
                      .read<OrganizationsCubit>()
                      .setActiveOrganization(orgId);
                }
              });
              return const AppLoading.page(
                  message: 'Asignando organización...');
            }

            if (authState is Authenticated &&
                authState.profile.doctorProfile != null) {
              return _buildDashboard(context, state);
            }

            // Paciente o tutor: sus clínicas salen del expediente, no de una membresía.
            if (authState is Authenticated &&
                authState.profile.memberships.isEmpty) {
              return SubjectHome(fallback: _buildEmptyState(context));
            }

            return _buildEmptyState(context);
          }

          if (state is ActiveOrganizationLoaded &&
              state.organizationId != null) {
            return _buildDashboard(context, state);
          }

          return const AppLoading.page(message: 'Cargando dashboard...');
        },
      ),
    );
  }

  Widget _buildDashboard(BuildContext context, ActiveOrganizationLoaded state) {
    final colors = AppColors.of(context);

    final authState = context.read<AuthCubit>().state;
    if (authState is! Authenticated) return const SizedBox.shrink();

    final org = authState.profile.memberships
        .where((m) => m.organizationId == state.organizationId)
        .firstOrNull;

    if (org != null && org.status != 'ACTIVE') {
      return _buildEmptyState(
        context,
        title: 'Membresía no vigente',
        message:
            'Tu membresía en ${org.name} está ${_statusLabel(org.status)}.\nElige otra organización o contacta a su administrador.',
      );
    }
    final caps = org?.effectiveCapabilities ?? const <String>[];
    final governs =
        org?.governanceRole == 'OWNER' || org?.governanceRole == 'ADMIN';
    final isDoctor = org?.operationalRole == 'DOCTOR';
    final independent = org == null && authState.profile.doctorProfile != null;

    // Capacidades efectivas sin atajos de gobierno hacia módulos clínicos (D-03/D-07).
    final canAgenda =
        independent ||
        isDoctor ||
        caps.contains('appointments.manage') ||
        caps.contains('org.admin');
    final canPatients =
        independent ||
        caps.contains('patients.read') ||
        caps.contains('patients.write') ||
        governs;
    final canClinical = independent || isDoctor;
    final canJoinRequests = caps.contains('patients.write');

    return SingleChildScrollView(
      padding: AppDimensions.paddingPage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Welcome Section ──
          Text(
            org != null
                ? 'Bienvenido al panel principal de ${org.name}.'
                : 'Bienvenido, Dr. ${authState.profile.fullName ?? 'Médico Independiente'}.',
            style: AppTypography.heading2(context),
          ),
          AppDimensions.gap8,
          Text(
            org != null
                ? 'Aquí podrás gestionar tus citas, pacientes y equipo médico.'
                : 'Gestiona tu agenda de citas, expedientes médicos y pacientes de tu práctica privada.',
            style: AppTypography.bodyMedium(context).copyWith(
              color: colors.textMuted,
            ),
          ),
          AppDimensions.gap32,

          // ── Quick Actions Grid ──
          if (canAgenda || canPatients || canClinical || canJoinRequests) ...[
            Text('Acciones rápidas',
                style: AppTypography.labelLarge(context).copyWith(
                  color: colors.textMuted,
                )),
            AppDimensions.gap16,
            Wrap(
              spacing: AppDimensions.space12,
              runSpacing: AppDimensions.space12,
              children: [
                if (canAgenda)
                  _QuickAction(
                    icon: LucideIcons.calendarPlus,
                    label: 'Nueva Cita',
                    onTap: () => context.go('/agenda'),
                  ),
                if (canPatients)
                  _QuickAction(
                    icon: LucideIcons.userPlus,
                    label: 'Pacientes',
                    onTap: () => context.go('/patients'),
                  ),
                if (canClinical)
                  _QuickAction(
                    icon: LucideIcons.fileText,
                    label: 'Expediente',
                    onTap: () =>
                        context.go(isDoctor ? '/clinical/my-patients' : '/patients'),
                  ),
                if (canJoinRequests)
                  _QuickAction(
                    icon: LucideIcons.inbox,
                    label: 'Solicitudes de alta',
                    onTap: () => context.go('/patients/join-requests'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorState(BuildContext context, String message) {
    final colors = AppColors.of(context);

    return Center(
      child: Padding(
        padding: AppDimensions.paddingPage,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(AppDimensions.space16),
              decoration: BoxDecoration(
                color: colors.errorContainer,
                borderRadius: AppDimensions.borderRadiusXl,
              ),
              child: Icon(LucideIcons.alertCircle,
                  color: colors.error, size: AppDimensions.iconXl),
            ),
            AppDimensions.gap16,
            Text('Error al cargar contexto',
                style: AppTypography.heading3(context)),
            AppDimensions.gap8,
            Text(
              message,
              style: AppTypography.bodyMedium(context).copyWith(
                color: colors.textMuted,
              ),
              textAlign: TextAlign.center,
            ),
            AppDimensions.gap24,
            ShadButton.outline(
              onPressed: () => context
                  .read<OrganizationsCubit>()
                  .fetchActiveOrganizationId(),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.refreshCw,
                      size: AppDimensions.iconSm, color: colors.primary),
                  AppDimensions.hGap8,
                  const Text('Reintentar'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context, {
    String? title,
    String? message,
  }) {
    final colors = AppColors.of(context);
    final authState = context.read<AuthCubit>().state;
    final pending = authState is Authenticated
        ? authState.profile.memberships
            .where((m) => m.status == 'PENDING')
            .toList()
        : const [];

    return Center(
      child: Padding(
        padding: AppDimensions.paddingPage,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(AppDimensions.space16),
              decoration: BoxDecoration(
                color: colors.infoContainer,
                borderRadius: AppDimensions.borderRadiusXl,
              ),
              child: Icon(LucideIcons.building,
                  color: colors.info, size: AppDimensions.iconXl),
            ),
            AppDimensions.gap16,
            Text(
                title ??
                    (pending.isNotEmpty
                        ? 'Solicitud en revisión'
                        : 'Sin organización activa'),
                style: AppTypography.heading3(context)),
            AppDimensions.gap8,
            Text(
              message ??
                  (pending.isNotEmpty
                      ? 'Tu solicitud para unirte a ${pending.map((m) => m.name.isNotEmpty ? m.name : m.organizationId).join(', ')} está pendiente.\nTe avisaremos cuando un administrador la apruebe.'
                      : 'Tu cuenta está lista.\nCuando te unas a una clínica o crees tu consultorio, aparecerá aquí.'),
              textAlign: TextAlign.center,
              style: AppTypography.bodyMedium(context).copyWith(
                color: colors.textMuted,
              ),
            ),
            if (authState is Authenticated &&
                authState.profile.memberships.isEmpty) ...[
              AppDimensions.gap24,
              ShadButton(
                leading: const Icon(LucideIcons.search, size: 16),
                onPressed: () => context.go('/directorio'),
                child: const Text('Buscar clínicas en el directorio'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _statusLabel(String status) => switch (status) {
      'SUSPENDED' => 'suspendida',
      'PENDING' => 'pendiente de aprobación',
      'REJECTED' => 'rechazada',
      'ENDED' => 'finalizada',
      _ => status.toLowerCase(),
    };

// ─────────────────── Private Widgets ──────────────────────
class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.space20,
        vertical: AppDimensions.space16,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(AppDimensions.space8),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: AppDimensions.borderRadiusMd,
            ),
            child:
                Icon(icon, size: AppDimensions.iconMd, color: colors.primary),
          ),
          AppDimensions.hGap12,
          Text(label, style: AppTypography.labelLarge(context)),
        ],
      ),
    );
  }
}
