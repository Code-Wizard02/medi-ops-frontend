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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final activeId = _getActiveOrganizationId(context);
      if (activeId != null) {
        context.read<MembersCubit>().fetchMembers(organizationId: activeId);
        context
            .read<MembershipRequestsCubit>()
            .fetchRequests(organizationId: activeId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final activeId = _getActiveOrganizationId(context);
    final authState = context.watch<AuthCubit>().state;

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

    return SafeArea(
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
                    final result =
                        await CreateInvitationDialog.show(context, activeId);
                    if (result == true && context.mounted) {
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
                  content: MembersView(organizationId: activeId),
                  child: const Text('Miembros'),
                ),
                ShadTab(
                  value: 'requests',
                  content: MembershipRequestsView(organizationId: activeId),
                  child: const Text('Solicitudes'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}