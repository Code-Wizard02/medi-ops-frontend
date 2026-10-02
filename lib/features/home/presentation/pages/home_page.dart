import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../../shared/widgets/app_loading.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) =>
              serviceLocator<OrganizationsCubit>()..fetchActiveOrganizationId(),
        ),
      ],
      child: BlocListener<AuthCubit, AuthState>(
        listener: (context, state) {
          if (state is Unauthenticated) {
            context.go('/');
          }
        },
        child: const _HomeView(),
      ),
    );
  }
}

class _HomeView extends HookWidget {
  const _HomeView();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppDimensions.space6),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: AppDimensions.borderRadiusMd,
              ),
              child: Icon(
                Icons.monitor_heart,
                color: colors.primary,
                size: AppDimensions.iconMd,
              ),
            ),
            AppDimensions.hGap8,
            Text(
              'MediOps',
              style: AppTypography.heading3(context).copyWith(
                color: colors.primary,
              ),
            ),
          ],
        ),
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: colors.border),
        ),
        actions: [
          IconButton(
            icon: Icon(LucideIcons.bell,
                size: AppDimensions.iconMd, color: colors.textMuted),
            tooltip: 'Notificaciones',
            onPressed: () {
              ShadToaster.of(context).show(
                const ShadToast(title: Text('Próximamente')),
              );
            },
          ),
          AppDimensions.hGap4,
          IconButton(
            icon: Icon(LucideIcons.logOut,
                size: AppDimensions.iconMd, color: colors.textMuted),
            tooltip: 'Cerrar sesión',
            onPressed: () {
              context.read<AuthCubit>().signOut();
            },
          ),
          AppDimensions.hGap8,
        ],
      ),
      drawer: _buildDrawer(context),
      body: SafeArea(
        child: BlocConsumer<OrganizationsCubit, OrganizationsState>(
          listener: (context, state) {
            if (state is ActiveOrganizationLoaded) {
              if (state.organizationId != null) {
                context
                    .read<OrganizationsCubit>()
                    .fetchOrganizationDetails(state.organizationId!);
              }
            }
          },
          builder: (context, state) {
            if (state is OrganizationsLoading) {
              return const AppLoading.page(
                  message: 'Cargando dashboard...');
            }

            if (state is OrganizationsFailureState) {
              return _buildErrorState(context, state.message);
            }

            if (state is ActiveOrganizationLoaded &&
                state.organizationId == null) {
              return _buildEmptyState(context);
            }

            if (state is OrganizationLoaded) {
              return _buildDashboard(context, state);
            }

            return const AppLoading.page(
                message: 'Cargando dashboard...');
          },
        ),
      ),
    );
  }

  Widget _buildDrawer(BuildContext context) {
    final colors = AppColors.of(context);

    return Drawer(
      backgroundColor: colors.surface,
      child: Column(
        children: [
          // ── Drawer Header ──
          Container(
            width: double.infinity,
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + AppDimensions.space24,
              left: AppDimensions.space24,
              right: AppDimensions.space24,
              bottom: AppDimensions.space24,
            ),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(AppDimensions.space10),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: AppDimensions.borderRadiusLg,
                  ),
                  child: Icon(Icons.monitor_heart,
                      color: colors.primary, size: AppDimensions.iconXl),
                ),
                AppDimensions.gap12,
                Text('MediOps', style: AppTypography.heading2(context)),
                AppDimensions.gap4,
                Text('Panel de Gestión',
                    style: AppTypography.bodySmall(context)),
              ],
            ),
          ),

          // ── Menu Items ──
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(
                  vertical: AppDimensions.space8),
              children: [
                _DrawerItem(
                  icon: LucideIcons.layoutDashboard,
                  label: 'Dashboard',
                  isSelected: true,
                  onTap: () => Navigator.pop(context),
                ),
                _DrawerItem(
                  icon: LucideIcons.users,
                  label: 'Pacientes',
                  onTap: () {
                    Navigator.pop(context);
                    ShadToaster.of(context).show(
                        const ShadToast(title: Text('Próximamente')));
                  },
                ),
                _DrawerItem(
                  icon: LucideIcons.calendarDays,
                  label: 'Agenda',
                  onTap: () {
                    Navigator.pop(context);
                    ShadToaster.of(context).show(
                        const ShadToast(title: Text('Próximamente')));
                  },
                ),
                _DrawerItem(
                  icon: LucideIcons.fileText,
                  label: 'Expedientes',
                  onTap: () {
                    Navigator.pop(context);
                    ShadToaster.of(context).show(
                        const ShadToast(title: Text('Próximamente')));
                  },
                ),
                Divider(
                    color: colors.border,
                    height: AppDimensions.space32,
                    indent: AppDimensions.space16,
                    endIndent: AppDimensions.space16),
                _DrawerItem(
                  icon: LucideIcons.settings,
                  label: 'Configuración',
                  onTap: () {
                    Navigator.pop(context);
                    ShadToaster.of(context).show(
                        const ShadToast(title: Text('Próximamente')));
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDashboard(BuildContext context, OrganizationLoaded state) {
    final colors = AppColors.of(context);
    final org = state.organization;

    return SingleChildScrollView(
      padding: AppDimensions.paddingPage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Active Context Card ──
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Contexto Activo',
                      style: AppTypography.overline(context),
                    ),
                    const Spacer(),
                    const StatusBadge(
                      label: 'Activo',
                      type: StatusType.success,
                    ),
                  ],
                ),
                AppDimensions.gap12,
                Text(org.name, style: AppTypography.heading1(context)),
                if (org.taxId != null) ...[
                  AppDimensions.gap4,
                  Row(
                    children: [
                      Icon(LucideIcons.building2,
                          size: AppDimensions.iconSm,
                          color: colors.textMuted),
                      AppDimensions.hGap4,
                      Text('RFC/TaxID: ${org.taxId}',
                          style: AppTypography.bodySmall(context)),
                    ],
                  ),
                ],
              ],
            ),
          ),
          AppDimensions.gap24,

          // ── Welcome Section ──
          Text('Bienvenido al panel principal.',
              style: AppTypography.heading2(context)),
          AppDimensions.gap8,
          Text(
            'Aquí podrás gestionar tus citas, pacientes y equipo médico.',
            style: AppTypography.bodyMedium(context).copyWith(
              color: colors.textMuted,
            ),
          ),
          AppDimensions.gap32,

          // ── Quick Actions Grid ──
          Text('Acciones rápidas',
              style: AppTypography.labelLarge(context).copyWith(
                color: colors.textMuted,
              )),
          AppDimensions.gap16,
          Wrap(
            spacing: AppDimensions.space12,
            runSpacing: AppDimensions.space12,
            children: [
              _QuickAction(
                icon: LucideIcons.calendarPlus,
                label: 'Nueva Cita',
                onTap: () => ShadToaster.of(context).show(
                    const ShadToast(title: Text('Próximamente'))),
              ),
              _QuickAction(
                icon: LucideIcons.userPlus,
                label: 'Nuevo Paciente',
                onTap: () => ShadToaster.of(context).show(
                    const ShadToast(title: Text('Próximamente'))),
              ),
              _QuickAction(
                icon: LucideIcons.fileText,
                label: 'Expediente',
                onTap: () => ShadToaster.of(context).show(
                    const ShadToast(title: Text('Próximamente'))),
              ),
            ],
          ),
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

  Widget _buildEmptyState(BuildContext context) {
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
                color: colors.infoContainer,
                borderRadius: AppDimensions.borderRadiusXl,
              ),
              child: Icon(LucideIcons.building,
                  color: colors.info, size: AppDimensions.iconXl),
            ),
            AppDimensions.gap16,
            Text('Sin organización activa',
                style: AppTypography.heading3(context)),
            AppDimensions.gap8,
            Text(
              'No tienes una organización activa.\nPor favor, crea o únete a una clínica.',
              textAlign: TextAlign.center,
              style: AppTypography.bodyMedium(context).copyWith(
                color: colors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────── Private Widgets ──────────────────────

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isSelected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.space8,
        vertical: AppDimensions.space2,
      ),
      child: Material(
        color: isSelected
            ? colors.primaryContainer
            : Colors.transparent,
        borderRadius: AppDimensions.borderRadiusMd,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppDimensions.borderRadiusMd,
          hoverColor: colors.surfaceSubtle,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimensions.space16,
              vertical: AppDimensions.space12,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: AppDimensions.iconMd,
                  color: isSelected ? colors.primary : colors.textMuted,
                ),
                AppDimensions.hGap12,
                Text(
                  label,
                  style: AppTypography.bodyMedium(context).copyWith(
                    color: isSelected
                        ? colors.primary
                        : colors.textBody,
                    fontWeight:
                        isSelected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
            child: Icon(icon,
                size: AppDimensions.iconMd, color: colors.primary),
          ),
          AppDimensions.hGap12,
          Text(label, style: AppTypography.labelLarge(context)),
        ],
      ),
    );
  }
}