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
import '../cubits/members_cubit.dart';
import '../cubits/membership_requests_cubit.dart';
import '../cubits/membership_requests_state.dart';
import 'members_view.dart';
import 'membership_requests_view.dart';

class MembershipsPage extends StatefulWidget {
  const MembershipsPage({super.key});

  @override
  State<MembershipsPage> createState() => _MembershipsPageState();
}

class _MembershipsPageState extends State<MembershipsPage> {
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
    context
        .read<MembershipRequestsCubit>()
        .fetchRequests(organizationId: organizationId);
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

    final isManageable = membership?.hasCapability('MANAGE_TEAM') ?? false;

    if (!isManageable) {
      return const Center(
        child: Text('No tienes permisos para administrar el equipo.'),
      );
    }

    return BlocListener<MembershipRequestsCubit, MembershipRequestsState>(
      listener: (context, state) {
        if (state is MembershipRequestActionSuccess) {
          // Aprobar da de alta al miembro: la lista de miembros cambia.
          context.read<MembersCubit>().fetchMembers(organizationId: activeId);
          ShadToaster.of(context)
              .show(const ShadToast(title: Text('Solicitud resuelta.')));
        } else if (state is MembershipRequestsFailureState) {
          ShadToaster.of(context).show(ShadToast.destructive(
            title: const Text('No se pudo resolver la solicitud'),
            description: Text(state.message),
          ));
        }
      },
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppDimensions.space16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Equipo y Solicitudes',
                          style: AppTypography.heading2(context).copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        AppDimensions.gap4,
                        Text(
                          'Gestiona los miembros de la organización y sus permisos.',
                          style: AppTypography.bodySmall(context),
                        ),
                      ],
                    ),
                  ),
                  AppDimensions.hGap16,
                  ShadButton(
                    onPressed: () async {
                      final link =
                          await CreateInvitationDialog.show(context, activeId);
                      if (link != null && context.mounted) {
                        showInvitationLink(context, link);
                        context
                            .read<MembersCubit>()
                            .fetchMembers(organizationId: activeId);
                        context
                            .read<MembershipRequestsCubit>()
                            .fetchRequests(organizationId: activeId);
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
              ),
            ),
            Expanded(
              child: ShadTabs(
                value: 'members',
                tabs: [
                  ShadTab(
                    value: 'members',
                    expandContent: true,
                    content: MembersView(organizationId: activeId),
                    child: const Text('Miembros'),
                  ),
                  ShadTab(
                    value: 'requests',
                    expandContent: true,
                    content: MembershipRequestsView(organizationId: activeId),
                    child: const Text('Solicitudes'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
