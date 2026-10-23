import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../features/auth/presentation/cubits/auth_cubit.dart';
import '../../../features/auth/presentation/cubits/auth_state.dart';
import '../../../features/organizations/presentation/cubits/organizations_cubit.dart';
import '../../../features/organizations/presentation/cubits/organizations_state.dart';
import '../../../features/organizations/presentation/widgets/active_organization_selector.dart';
import '../../../features/profile/domain/entities/organization_context.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimensions.dart';
import '../../theme/app_typography.dart';
import '../utils/modal_utils.dart';

class MainLayout extends StatelessWidget {
  const MainLayout({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 768;

        return Scaffold(
          backgroundColor: AppColors.of(context).background,
          appBar: _buildAppBar(context),
          drawer: isMobile ? _buildDrawer(context) : null,
          body: isMobile
              ? child
              : Row(
                  children: [
                    _buildSidebar(context),
                    Expanded(child: child),
                  ],
                ),
          bottomNavigationBar: isMobile ? _buildBottomBar(context) : null,
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    final colors = AppColors.of(context);
    final clinicName = _getActiveOrganizationName(context);
    final isMobile = MediaQuery.of(context).size.width < 768;

    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      title: GestureDetector(
        onTap: () {
          if (isMobile) {
            _showOrganizationSelector(context);
          }
        },
        behavior: HitTestBehavior.opaque,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppDimensions.space4),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: AppDimensions.borderRadiusMd,
              ),
              child: Icon(
                Icons.monitor_heart,
                color: colors.primary,
                size: AppDimensions.responsiveSize(context,
                    mobile: AppDimensions.iconLg,
                    desktop: AppDimensions.iconXl),
              ),
            ),
            AppDimensions.hGap12,
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      clinicName.toUpperCase(),
                      style: (isMobile
                              ? AppTypography.bodyLarge(context)
                              : AppTypography.heading3(context))
                          .copyWith(
                        fontWeight: FontWeight.w900,
                        color: colors.primary,
                        letterSpacing: 1.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (isMobile) ...[
                    AppDimensions.hGap4,
                    Icon(LucideIcons.chevronDown,
                        size: 16, color: colors.primary),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        IconButton(
          icon: Icon(
            LucideIcons.bell,
            color: colors.textBody,
            size: AppDimensions.responsiveSize(context,
                mobile: AppDimensions.iconMd, desktop: AppDimensions.iconLg),
          ),
          onPressed: () {},
        ),
        AppDimensions.hGap8,
        GestureDetector(
          onTap: () => context.go('/profile'),
          child: CircleAvatar(
            radius:
                AppDimensions.responsiveSize(context, mobile: 16, desktop: 20),
            backgroundColor: colors.primaryContainer,
            child: Icon(
              LucideIcons.user,
              color: colors.primary,
              size: AppDimensions.responsiveSize(context,
                  mobile: AppDimensions.iconSm, desktop: AppDimensions.iconMd),
            ),
          ),
        ),
        AppDimensions.hGap16,
      ],
    );
  }

  Widget _buildBottomBar(BuildContext context) {
    final colors = AppColors.of(context);
    final location = GoRouterState.of(context).uri.path;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 4,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _BottomBarItem(
                icon: LucideIcons.layoutDashboard,
                label: 'Home',
                isSelected: location == '/home',
                onTap: () => context.go('/home'),
              ),
              if (_hasCapability(context, 'MANAGE_TEAM'))
                _BottomBarItem(
                  icon: LucideIcons.users,
                  label: 'Equipo',
                  isSelected: location.startsWith('/memberships'),
                  onTap: () => context.go('/memberships'),
                ),
              if (_hasCapability(context, 'MANAGE_PATIENTS'))
                _BottomBarItem(
                  icon: LucideIcons.contact,
                  label: 'Pacientes',
                  isSelected: location.startsWith('/patients'),
                  onTap: () => context.go('/patients'),
                ),
              if (_isDoctor(context))
                _BottomBarItem(
                  icon: LucideIcons.stethoscope,
                  label: 'Mis pacientes',
                  isSelected: location.startsWith('/clinical/my-patients'),
                  onTap: () => context.go('/clinical/my-patients'),
                ),
              if (_hasCapability(context, 'MANAGE_APPOINTMENTS'))
                _BottomBarItem(
                  icon: LucideIcons.calendarDays,
                  label: 'Agenda',
                  isSelected: location.startsWith('/appointments'),
                  onTap: () {
                    ShadToaster.of(context).show(
                      const ShadToast(title: Text('Próximamente')),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDrawer(BuildContext context) {
    final colors = AppColors.of(context);

    return Drawer(
      backgroundColor: colors.surface,
      child: SafeArea(
        child: Column(
          children: [
            _buildDrawerHeader(context),
            Expanded(child: _buildNavItems(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebar(BuildContext context) {
    final colors = AppColors.of(context);

    return Container(
      width: 280,
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            _buildDrawerHeader(context),
            Expanded(child: _buildNavItems(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawerHeader(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppDimensions.space24),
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
          Text('Panel de Gestión', style: AppTypography.bodySmall(context)),
          AppDimensions.gap16,
          const ActiveOrganizationSelector(),
        ],
      ),
    );
  }

  Widget _buildNavItems(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
      children: [
        _DrawerItem(
          icon: LucideIcons.layoutDashboard,
          label: 'Dashboard',
          isSelected: location == '/home',
          onTap: () {
            if (Scaffold.maybeOf(context)?.hasDrawer ?? false) {
              Navigator.pop(context);
            }
            context.go('/home');
          },
        ),
        if (_hasCapability(context, 'MANAGE_TEAM'))
          _DrawerItem(
            icon: LucideIcons.users,
            label: 'Equipo y Miembros',
            isSelected: location.startsWith('/memberships'),
            onTap: () {
              if (Scaffold.maybeOf(context)?.hasDrawer ?? false) {
                Navigator.pop(context);
              }
              context.go('/memberships');
            },
          ),
        if (_hasCapability(context, 'MANAGE_PATIENTS'))
          _DrawerItem(
            icon: LucideIcons.contact,
            label: 'Pacientes',
            isSelected: location.startsWith('/patients'),
            onTap: () {
              if (Scaffold.maybeOf(context)?.hasDrawer ?? false) {
                Navigator.pop(context);
              }
              context.go('/patients');
            },
          ),
        if (_isDoctor(context))
          _DrawerItem(
            icon: LucideIcons.stethoscope,
            label: 'Mis pacientes',
            isSelected: location.startsWith('/clinical/my-patients'),
            onTap: () {
              if (Scaffold.maybeOf(context)?.hasDrawer ?? false) {
                Navigator.pop(context);
              }
              context.go('/clinical/my-patients');
            },
          ),
        if (_canAuthorizeAccess(context))
          _DrawerItem(
            icon: LucideIcons.shieldCheck,
            label: 'Solicitudes de acceso',
            isSelected: location.startsWith('/clinical/access-requests'),
            onTap: () {
              if (Scaffold.maybeOf(context)?.hasDrawer ?? false) {
                Navigator.pop(context);
              }
              context.go('/clinical/access-requests');
            },
          ),
        if (_hasCapability(context, 'MANAGE_APPOINTMENTS'))
          _DrawerItem(
            icon: LucideIcons.calendarDays,
            label: 'Agenda',
            isSelected: location.startsWith('/appointments'),
            onTap: () {
              if (Scaffold.maybeOf(context)?.hasDrawer ?? false) {
                Navigator.pop(context);
              }
              ShadToaster.of(context).show(
                const ShadToast(title: Text('Próximamente')),
              );
            },
          ),
      ],
    );
  }

  /// Membresía activa en la organización del contexto, sin el atajo de OWNER/ADMIN de
  /// [OrganizationContext.hasCapability]: lo clínico no se abre por gobernar (D-03).
  OrganizationContext? _activeMembership(BuildContext context) {
    final authState = context.watch<AuthCubit>().state;
    if (authState is! Authenticated) return null;
    final orgState = context.watch<OrganizationsCubit>().state;
    String? activeId;
    if (orgState is OrganizationLoaded) {
      activeId = orgState.organization.id;
    } else if (orgState is ActiveOrganizationLoaded) {
      activeId = orgState.organizationId;
    }
    return authState.profile.memberships
        .where((m) => m.organizationId == activeId && m.status == 'ACTIVE')
        .firstOrNull;
  }

  bool _isDoctor(BuildContext context) =>
      _activeMembership(context)?.operationalRole == 'DOCTOR';

  bool _canAuthorizeAccess(BuildContext context) =>
      _activeMembership(context)?.effectiveCapabilities.contains('access.authorize') ?? false;

  bool _hasCapability(BuildContext context, String cap) {
    final authState = context.watch<AuthCubit>().state;
    if (authState is! Authenticated) return false;
    final orgState = context.watch<OrganizationsCubit>().state;
    String? activeId;
    if (orgState is OrganizationLoaded) {
      activeId = orgState.organization.id;
    } else if (orgState is ActiveOrganizationLoaded) {
      activeId = orgState.organizationId;
    }
    final membership = authState.profile.memberships
        .where((m) => m.organizationId == activeId)
        .firstOrNull;
    if (membership == null) {
      if (authState.profile.doctorProfile != null) {
        return cap == 'MANAGE_APPOINTMENTS' ||
            cap == 'MANAGE_PATIENTS' ||
            cap == 'VIEW_MEDICAL_RECORDS';
      }
      return false;
    }
    return membership.hasCapability(cap);
  }

  String _getActiveOrganizationName(BuildContext context) {
    final authState = context.watch<AuthCubit>().state;
    if (authState is! Authenticated) return 'MediOps';

    final orgState = context.watch<OrganizationsCubit>().state;
    String? activeId;
    if (orgState is ActiveOrganizationLoaded) {
      activeId = orgState.organizationId;
    } else if (orgState is OrganizationLoaded) {
      activeId = orgState.organization.id;
    }

    if (activeId == null) {
      if (authState.profile.doctorProfile != null) {
        return 'Práctica Independiente';
      }
      return 'MediOps';
    }

    final memberships =
        authState.profile.memberships.cast<OrganizationContext?>();
    final active = memberships.firstWhere((m) => m?.organizationId == activeId,
        orElse: () => null);

    return active?.name ??
        (authState.profile.doctorProfile != null
            ? 'Práctica Independiente'
            : 'MediOps');
  }

  void _showOrganizationSelector(BuildContext context) {
    final colors = AppColors.of(context);
    final authState = context.read<AuthCubit>().state;
    if (authState is! Authenticated) return;

    final orgState = context.read<OrganizationsCubit>().state;
    String? activeId;
    if (orgState is ActiveOrganizationLoaded) {
      activeId = orgState.organizationId;
    } else if (orgState is OrganizationLoaded) {
      activeId = orgState.organization.id;
    }

    // Sólo se puede activar una organización con membresía vigente (HU-006b).
    final memberships = authState.profile.memberships
        .where((m) => m.status == 'ACTIVE')
        .cast<OrganizationContext?>()
        .toList();

    AppModalUtils.showResponsiveModal(
      context: context,
      title: 'Mis Consultorios',
      icon: LucideIcons.building,
      builder: (modalContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: memberships.length,
              itemBuilder: (context, index) {
                final m = memberships.elementAt(index);
                if (m == null) return const SizedBox.shrink();

                final isSelected = m.organizationId == activeId;

                return ListTile(
                  tileColor: isSelected
                      ? colors.primaryContainer.withValues(alpha: 0.5)
                      : null,
                  title: Text(
                    m.name,
                    style: AppTypography.bodyLarge(context).copyWith(
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.normal,
                      color: isSelected ? colors.primary : colors.textHeading,
                    ),
                  ),
                  subtitle: Text(
                    m.type,
                    style: AppTypography.bodySmall(context).copyWith(
                      color: isSelected ? colors.primary : colors.textMuted,
                    ),
                  ),
                  trailing: isSelected
                      ? Icon(LucideIcons.checkCircle2,
                          color: colors.primary, size: 20)
                      : Icon(LucideIcons.chevronRight,
                          color: colors.textMuted, size: 16),
                  onTap: isSelected
                      ? null
                      : () {
                          context
                              .read<OrganizationsCubit>()
                              .setActiveOrganization(m.organizationId);
                          Navigator.of(modalContext).pop();
                        },
                );
              },
            ),
          ),
          Divider(height: 1, color: colors.border),
          InkWell(
            onTap: () {
              Navigator.of(modalContext).pop();
              context.push('/onboarding/route-selection');
            },
            child: Padding(
              padding: const EdgeInsets.all(AppDimensions.space16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppDimensions.space8),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: AppDimensions.borderRadiusMd,
                    ),
                    child:
                        Icon(LucideIcons.plus, color: colors.primary, size: 20),
                  ),
                  AppDimensions.hGap12,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Agregar un nuevo consultorio',
                          style: AppTypography.bodyLarge(context).copyWith(
                            fontWeight: FontWeight.bold,
                            color: colors.primary,
                          ),
                        ),
                        Text(
                          'Crea o únete a una clínica',
                          style: AppTypography.bodySmall(context).copyWith(
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (MediaQuery.of(context).size.width < 768) AppDimensions.gap16,
        ],
      ),
    );
  }
}

class _BottomBarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _BottomBarItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? colors.primary.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: AppDimensions.borderRadiusLg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: isSelected ? colors.primary : colors.textBody,
              size: 20,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: AppTypography.bodySmall(context).copyWith(
                color: isSelected ? colors.primary : colors.textBody,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _DrawerItem({
    required this.icon,
    required this.label,
    this.isSelected = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return ListTile(
      leading: Icon(
        icon,
        color: isSelected ? colors.primary : colors.textBody,
      ),
      title: Text(
        label,
        style: AppTypography.bodyLarge(context).copyWith(
          color: isSelected ? colors.primary : colors.textHeading,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      selected: isSelected,
      selectedTileColor: colors.primaryContainer.withValues(alpha: 0.5),
      onTap: onTap,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: AppDimensions.space24),
      shape: RoundedRectangleBorder(
        borderRadius: AppDimensions.borderRadiusMd,
      ),
    );
  }
}
