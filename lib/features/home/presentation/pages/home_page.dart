import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_loading.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../components/staff_home.dart';
import '../components/staff_home_source.dart';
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

  static final _source = RepositoryStaffHomeSource();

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

          if (state is ActiveOrganizationLoaded && state.organizationId == null) {
            final authState = context.read<AuthCubit>().state;
            // Sólo una membresía vigente puede ser el contexto activo (HU-006b).
            final active = authState is Authenticated
                ? authState.profile.memberships.where((m) => m.status == 'ACTIVE').firstOrNull
                : null;
            if (active != null) {
              final orgId = active.organizationId;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) {
                  context.read<OrganizationsCubit>().setActiveOrganization(orgId);
                }
              });
              return const AppLoading.page(message: 'Asignando organización...');
            }

            if (authState is Authenticated && authState.profile.doctorProfile != null) {
              return _buildDashboard(context, state);
            }

            // Paciente o tutor: sus clínicas salen del expediente, no de una membresía.
            if (authState is Authenticated && authState.profile.memberships.isEmpty) {
              return SubjectHome(fallback: _buildEmptyState(context));
            }

            return _buildEmptyState(context);
          }

          if (state is ActiveOrganizationLoaded && state.organizationId != null) {
            return _buildDashboard(context, state);
          }

          return const AppLoading.page(message: 'Cargando dashboard...');
        },
      ),
    );
  }

  Widget _buildDashboard(BuildContext context, ActiveOrganizationLoaded state) {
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
    final independent = org == null && authState.profile.doctorProfile != null;
    final profile = StaffHomeProfile(
      userId: authState.profile.id,
      displayName: authState.profile.fullName ?? '',
      organizationId: state.organizationId,
      organizationName: org?.name ?? '',
      capabilities: org?.effectiveCapabilities ?? const <String>[],
      governs: org?.governanceRole == 'OWNER' || org?.governanceRole == 'ADMIN',
      isDoctor: org?.operationalRole == 'DOCTOR',
      isNurse: org?.operationalRole == 'NURSE',
      independent: independent,
      soloPractice: org?.type == 'SOLO_PRACTICE',
    );

    // La clave reinicia las secciones al cambiar de organización.
    return StaffHome(
      key: ValueKey(state.organizationId),
      profile: profile,
      source: _source,
      onGo: context.go,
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
              child: Icon(LucideIcons.alertCircle, color: colors.error, size: AppDimensions.iconXl),
            ),
            AppDimensions.gap16,
            Text('Error al cargar contexto', style: AppTypography.heading3(context)),
            AppDimensions.gap8,
            Text(
              message,
              style: AppTypography.bodyMedium(context).copyWith(color: colors.textMuted),
              textAlign: TextAlign.center,
            ),
            AppDimensions.gap24,
            ShadButton.outline(
              onPressed: () => context.read<OrganizationsCubit>().fetchActiveOrganizationId(),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.refreshCw, size: AppDimensions.iconSm, color: colors.primary),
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

  Widget _buildEmptyState(BuildContext context, {String? title, String? message}) {
    final colors = AppColors.of(context);
    final authState = context.read<AuthCubit>().state;
    final pending = authState is Authenticated
        ? authState.profile.memberships.where((m) => m.status == 'PENDING').toList()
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
              child: Icon(LucideIcons.building, color: colors.info, size: AppDimensions.iconXl),
            ),
            AppDimensions.gap16,
            Text(
              title ?? (pending.isNotEmpty ? 'Solicitud en revisión' : 'Sin organización activa'),
              style: AppTypography.heading3(context),
            ),
            AppDimensions.gap8,
            Text(
              message ??
                  (pending.isNotEmpty
                      ? 'Tu solicitud para unirte a ${pending.map((m) => m.name.isNotEmpty ? m.name : m.organizationId).join(', ')} está pendiente.\nTe avisaremos cuando un administrador la apruebe.'
                      : 'Tu cuenta está lista.\nCuando te unas a una clínica o crees tu consultorio, aparecerá aquí.'),
              textAlign: TextAlign.center,
              style: AppTypography.bodyMedium(context).copyWith(color: colors.textMuted),
            ),
            if (authState is Authenticated && authState.profile.memberships.isEmpty) ...[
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
