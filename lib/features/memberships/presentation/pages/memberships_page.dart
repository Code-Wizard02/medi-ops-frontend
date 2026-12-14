import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../invitations/application/use_cases/create_invitation.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../domain/entities/membership.dart';
import '../components/organization_admin_settings_view.dart';
import '../components/team_sheets.dart';
import '../cubits/members_cubit.dart';
import '../cubits/members_state.dart';
import 'members_view.dart';

/// Equipo de la clínica: personas (invitar, gestionar) y, para administración,
/// la configuración (directorio y verificación en dos pasos). El personal entra sólo por
/// invitación: no hay bandeja de solicitudes.
class MembershipsPage extends StatefulWidget {
  const MembershipsPage({super.key, this.settings = false, this.createInvitation});

  /// Abre en «Configuración».
  final bool settings;

  /// Para pruebas; por omisión, el del contenedor.
  final CreateInvitation? createInvitation;

  @override
  State<MembershipsPage> createState() => _MembershipsPageState();
}

class _MembershipsPageState extends State<MembershipsPage> {
  late bool _settings = widget.settings;

  String? _activeId(BuildContext context) => switch (context.read<OrganizationsCubit>().state) {
    OrganizationLoaded(organization: final o) => o.id,
    ActiveOrganizationLoaded(organizationId: final id) => id,
    _ => null,
  };

  void _load(String organizationId) => context.read<MembersCubit>().load(organizationId);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final id = _activeId(context);
      if (id != null) _load(id);
    });
  }

  Future<void> _invite(String organizationId) async {
    final create = widget.createInvitation ?? serviceLocator<CreateInvitation>();
    await showUiSheet<bool>(
      context: context,
      isScrollControlled: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (_) => InviteSheet(
        send:
            ({
              required String email,
              required String governanceRole,
              required String operationalRole,
              required int expiresInDays,
            }) => create(
              CreateInvitationParams(
                organizationId: organizationId,
                email: email,
                governanceRole: governanceRole,
                operationalRole: operationalRole,
                expiresInDays: expiresInDays,
              ),
            ),
      ),
    );
  }

  Future<void> _open(
    String organizationId,
    Membership m, {
    required String selfId,
    required bool actorIsOwner,
    required int owners,
  }) async {
    final cubit = context.read<MembersCubit>();
    final change = await showUiSheet<MemberChange>(
      context: context,
      isScrollControlled: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (_) => MemberSheet(
        member: m,
        isSelf: m.userId == selfId,
        actorIsOwner: actorIsOwner,
        soleOwner: m.governanceRole == 'OWNER' && owners <= 1,
        saveRoles: ({governanceRole, operationalRole, reason}) => cubit.updateMemberRoles(
          organizationId: organizationId,
          userId: m.userId,
          governanceRole: governanceRole,
          operationalRole: operationalRole,
          reason: reason,
        ),
        saveStatus: (status, reason) => cubit.updateMemberStatus(
          organizationId: organizationId,
          userId: m.userId,
          status: status,
          reason: reason,
        ),
      ),
    );
    if (!mounted || change == null) return;
    showUiToast(context, switch (change) {
      MemberChange.saved => 'Guardaste los cambios de ${m.fullName}',
      MemberChange.suspended => 'Suspendiste el acceso de ${m.fullName}',
      MemberChange.reactivated => '${m.fullName} ya puede entrar otra vez',
    }, icon: Icons.check_circle_rounded);
  }

  @override
  Widget build(BuildContext context) {
    // Al recargar la página la organización activa llega después: se escucha para cargar el
    // equipo en cuanto se conoce, o al cambiar de organización.
    return BlocListener<OrganizationsCubit, OrganizationsState>(
      listenWhen: (previous, current) =>
          current is ActiveOrganizationLoaded &&
          current.organizationId != null &&
          (previous is! ActiveOrganizationLoaded ||
              previous.organizationId != current.organizationId),
      listener: (context, state) => _load((state as ActiveOrganizationLoaded).organizationId!),
      child: _page(context),
    );
  }

  Widget _page(BuildContext context) {
    final orgState = context.watch<OrganizationsCubit>().state;
    final auth = context.watch<AuthCubit>().state;
    final activeId = _activeId(context);
    if (orgState is OrganizationsInitial || orgState is OrganizationsLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (activeId == null || auth is! Authenticated) {
      return const Center(
        child: UiEmptyState(
          icon: Icons.apartment_rounded,
          title: 'Elige una clínica',
          body: 'El equipo se ve por clínica.',
        ),
      );
    }
    final membership = auth.profile.memberships
        .where((m) => m.organizationId == activeId)
        .firstOrNull;
    final caps = membership?.effectiveCapabilities ?? const <String>[];
    final canAdmin = caps.contains('org.admin');
    final canManage = (membership?.hasCapability('MANAGE_TEAM') ?? false) || canAdmin;
    if (!canManage) {
      return const Center(
        child: UiEmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'Sin acceso al equipo',
          body: 'Sólo administración y titulares gestionan el equipo.',
        ),
      );
    }
    final settings = canAdmin && _settings;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final selfId = auth.profile.id;

    return BlocBuilder<MembersCubit, MembersState>(
      builder: (context, state) {
        final loaded = state is MembersLoaded ? state : null;
        final active = loaded?.active ?? const <Membership>[];
        final alone = loaded != null && active.every((m) => m.userId == selfId);
        return ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            UiScreenHeader(
              title: 'Equipo',
              subtitle: loaded == null
                  ? null
                  : alone
                  ? 'Por ahora sólo estás tú'
                  : '${active.length} personas activas',
              titleSize: wide ? 28 : 24,
              actions: [
                if (!settings && loaded != null && !alone)
                  UiButton(
                    label: 'Invitar',
                    icon: Icons.person_add_alt_rounded,
                    size: wide ? UiButtonSize.md : UiButtonSize.sm,
                    onPressed: () => _invite(activeId),
                  ),
              ],
            ),
            if (canAdmin)
              UiTabs<bool>(
                tabs: [
                  UiTabItem(
                    id: false,
                    label: 'Personas',
                    count: loaded == null ? null : active.length,
                  ),
                  const UiTabItem(id: true, label: 'Configuración'),
                ],
                active: settings,
                onChanged: (v) => setState(() => _settings = v),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
              child: settings
                  ? OrganizationAdminSettingsView(organizationId: activeId)
                  : switch (state) {
                      MembersLoaded() => TeamPeopleView(
                        members: state.members,
                        selfId: selfId,
                        onInvite: () => _invite(activeId),
                        onOpen: (m) => _open(
                          activeId,
                          m,
                          selfId: selfId,
                          actorIsOwner: membership?.governanceRole == 'OWNER',
                          owners: active.where((x) => x.governanceRole == 'OWNER').length,
                        ),
                      ),
                      MembersFailureState(message: final message) => UiEmptyState(
                        icon: Icons.cloud_off_rounded,
                        title: 'No pudimos cargar el equipo',
                        body: message,
                        action: UiButton(
                          label: 'Reintentar',
                          variant: UiButtonVariant.secondary,
                          onPressed: () => _load(activeId),
                        ),
                      ),
                      _ => const _Loading(),
                    },
            ),
          ],
        );
      },
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Cargando el equipo',
      child: Column(
        children: [
          for (var i = 0; i < 4; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            const SizedBox(height: 72, child: UiShimmer()),
          ],
        ],
      ),
    );
  }
}
