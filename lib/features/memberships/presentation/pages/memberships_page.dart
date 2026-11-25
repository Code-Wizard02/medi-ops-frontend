import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../components/create_invitation_dialog.dart';
import '../components/organization_admin_settings_view.dart';
import '../cubits/members_cubit.dart';
import 'members_view.dart';

class MembershipsPage extends StatefulWidget {
  const MembershipsPage({super.key});

  @override
  State<MembershipsPage> createState() => _MembershipsPageState();
}

class _MembershipsPageState extends State<MembershipsPage> {
  int _tab = 0; // 0 = Miembros, 1 = Configuración organizacional (org.admin)
  String? _getActiveOrganizationId(BuildContext context) {
    final orgState = context.read<OrganizationsCubit>().state;
    if (orgState is OrganizationLoaded) {
      return orgState.organization.id;
    } else if (orgState is ActiveOrganizationLoaded) {
      return orgState.organizationId;
    }
    return null;
  }

  void _load(String organizationId) {
    context.read<MembersCubit>().fetchMembers(organizationId: organizationId);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final activeId = _getActiveOrganizationId(context);
      if (activeId != null) _load(activeId);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Al recargar la página la organización activa llega después: se escucha
    // para cargar el equipo en cuanto se conoce, o al cambiar de organización.
    return BlocListener<OrganizationsCubit, OrganizationsState>(
      listenWhen: (previous, current) =>
          current is ActiveOrganizationLoaded &&
          current.organizationId != null &&
          (previous is! ActiveOrganizationLoaded ||
              previous.organizationId != current.organizationId),
      listener: (context, state) =>
          _load((state as ActiveOrganizationLoaded).organizationId!),
      child: _buildPage(context),
    );
  }

  Widget _buildPage(BuildContext context) {
    final orgState = context.watch<OrganizationsCubit>().state;
    final activeId = _getActiveOrganizationId(context);
    final authState = context.watch<AuthCubit>().state;

    if (orgState is OrganizationsInitial || orgState is OrganizationsLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (activeId == null || authState is! Authenticated) {
      return const Center(
        child: Text('Selecciona una organización activa para continuar.'),
      );
    }

    final membership = authState.profile.memberships
        .where((m) => m.organizationId == activeId)
        .firstOrNull;

    final caps = membership?.effectiveCapabilities ?? const <String>[];
    final canOrgAdmin = caps.contains('org.admin');
    final isManageable =
        (membership?.hasCapability('MANAGE_TEAM') ?? false) || canOrgAdmin;

    if (!isManageable) {
      return const Center(
        child: Text('No tienes permisos para administrar el equipo.'),
      );
    }

    final showSettings = canOrgAdmin && _tab == 1;

    // El personal entra sólo por invitación: no hay bandeja de solicitudes.
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppDimensions.space16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Equipo',
                            style: AppTypography.heading2(context).copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          AppDimensions.gap4,
                          Text(
                            'Gestiona los miembros de la organización, permisos y configuración.',
                            style: AppTypography.bodySmall(context),
                          ),
                        ],
                      ),
                    ),
                    if (!showSettings) ...[
                      AppDimensions.hGap16,
                      ShadButton(
                        onPressed: () async {
                          final link = await CreateInvitationDialog.show(
                            context,
                            activeId,
                          );
                          if (link != null && context.mounted) {
                            showInvitationLink(context, link);
                            context
                                .read<MembersCubit>()
                                .fetchMembers(organizationId: activeId);
                          }
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.userPlus, size: 16),
                            if (MediaQuery.of(context).size.width >= 600) ...[
                              AppDimensions.hGap8,
                              const Text('Invitar Miembro'),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                if (canOrgAdmin) ...[
                  AppDimensions.gap12,
                  Wrap(
                    spacing: AppDimensions.space8,
                    runSpacing: AppDimensions.space8,
                    children: [
                      !showSettings
                          ? ShadButton.secondary(
                              size: ShadButtonSize.sm,
                              onPressed: () {},
                              child: const Text('Miembros'),
                            )
                          : ShadButton.outline(
                              size: ShadButtonSize.sm,
                              onPressed: () => setState(() => _tab = 0),
                              child: const Text('Miembros'),
                            ),
                      showSettings
                          ? ShadButton.secondary(
                              size: ShadButtonSize.sm,
                              onPressed: () {},
                              child: const Text('Directorio y seguridad (MFA)'),
                            )
                          : ShadButton.outline(
                              size: ShadButtonSize.sm,
                              onPressed: () => setState(() => _tab = 1),
                              child: const Text('Directorio y seguridad (MFA)'),
                            ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: showSettings
                ? OrganizationAdminSettingsView(organizationId: activeId)
                : MembersView(organizationId: activeId),
          ),
        ],
      ),
    );
  }
}
