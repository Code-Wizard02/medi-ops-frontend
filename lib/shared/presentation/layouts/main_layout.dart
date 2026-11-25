import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/service_locator.dart';
import '../../../features/auth/presentation/cubits/auth_cubit.dart';
import '../../../features/auth/presentation/cubits/auth_state.dart';
import '../../../features/organizations/presentation/cubits/organizations_cubit.dart';
import '../../../features/organizations/presentation/cubits/organizations_state.dart';
import '../../../features/payments/domain/payments_models.dart'
    show hasAnyPaymentCapability;
import '../../../features/profile/domain/entities/organization_context.dart';
import '../../../ui/design_system/design_system.dart';

/// Marco de la app con `UiShell` del sistema de diseño: barra flotante de vidrio en
/// teléfonos y riel lateral en pantallas anchas (≥ 840 px), con las mismas entradas.
///
/// Cada entrada depende del rol en la organización activa. Lo clínico usa la
/// membresía sin el atajo de OWNER/ADMIN: gobernar no lo abre (D-03). La interfaz sólo
/// esconde; el servidor vuelve a autorizar cada petición (D-07).
class MainLayout extends StatefulWidget {
  const MainLayout({super.key, required this.child});

  final Widget child;

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  StreamSubscription<void>? _mfaSub;
  DateTime? _lastMfaRedirect;

  @override
  void initState() {
    super.initState();
    if (serviceLocator.isRegistered<StreamController<void>>(
      instanceName: 'mfa_required_controller',
    )) {
      _mfaSub = serviceLocator<StreamController<void>>(
        instanceName: 'mfa_required_controller',
      ).stream.listen((_) => _handleMfaRequired());
    }
  }

  @override
  void dispose() {
    _mfaSub?.cancel();
    super.dispose();
  }

  void _handleMfaRequired() {
    if (!mounted) return;
    final now = DateTime.now();
    if (_lastMfaRedirect != null &&
        now.difference(_lastMfaRedirect!) < const Duration(milliseconds: 1500)) {
      return;
    }
    _lastMfaRedirect = now;
    final path = GoRouterState.of(context).uri.path;
    if (path != '/profile/seguridad') {
      showUiToast(
        context,
        'Tu organización exige verificación en dos pasos (MFA). Configúrala para continuar.',
        icon: Icons.shield_outlined,
        accent: context.ui.colors.warning,
      );
      context.go('/profile/seguridad?required=1');
    }
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    final destinations = _destinations(context);
    final selected = destinations.lastIndexWhere((d) => d.matches(location));
    final wide = MediaQuery.sizeOf(context).width >= kUiShellRailBreakpoint;

    return Scaffold(
      backgroundColor: context.ui.colors.background,
      body: UiShell(
        items: [for (final d in destinations) d.item],
        selectedIndex: selected < 0 ? 0 : selected,
        onSelected: (i) => context.go(destinations[i].path),
        railLeading: const _RailLogo(),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _OrganizationBar(showLogo: !wide),
              // Las páginas fijan su propio padding, así que el espacio de la barra
              // flotante (que UiShell reserva en MediaQuery) se deja aquí.
              Expanded(
                child: Builder(
                  builder: (context) => Padding(
                    padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
                    child: MediaQuery.removePadding(
                      context: context,
                      removeBottom: true,
                      // En pantallas anchas el contenido no se estira de lado a lado.
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1100),
                          child: widget.child,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<_Destination> _destinations(BuildContext context) {
    final membership = _activeMembership(context);
    final caps = membership?.effectiveCapabilities ?? const <String>[];
    final governs = membership?.governanceRole == 'OWNER' || membership?.governanceRole == 'ADMIN';
    final isDoctor = membership?.operationalRole == 'DOCTOR';
    final independent = membership == null && _hasDoctorProfile(context);
    return [
      const _Destination(
        '/home',
        'Inicio',
        Icons.space_dashboard_outlined,
        Icons.space_dashboard_rounded,
      ),
      if (caps.contains('patients.read') || governs || independent)
        const _Destination(
          '/patients',
          'Pacientes',
          Icons.people_outline_rounded,
          Icons.people_rounded,
        ),
      if (isDoctor)
        const _Destination(
          '/clinical/my-patients',
          'Mis pacientes',
          Icons.medical_services_outlined,
          Icons.medical_services_rounded,
        ),
      if (isDoctor)
        const _Destination(
          '/recetas',
          'Recetas',
          Icons.medication_outlined,
          Icons.medication_rounded,
        ),
      if (isDoctor || caps.contains('appointments.manage') || caps.contains('org.admin'))
        const _Destination(
          '/agenda',
          'Agenda',
          Icons.calendar_month_outlined,
          Icons.calendar_month_rounded,
        ),
      // Paciente o tutor sin equipo: sus citas, pagos y directorio van en la barra;
      // al personal, en su perfil.
      if (membership == null && !independent) ...[
        const _Destination(
          '/citas',
          'Citas',
          Icons.event_available_outlined,
          Icons.event_available_rounded,
        ),
        const _Destination(
          '/mis-pagos',
          'Mis pagos',
          Icons.receipt_long_outlined,
          Icons.receipt_long_rounded,
        ),
        const _Destination(
          '/directorio',
          'Directorio',
          Icons.travel_explore_outlined,
          Icons.travel_explore_rounded,
        ),
      ],
      if (caps.contains('access.authorize'))
        const _Destination(
          '/clinical/access-requests',
          'Accesos',
          Icons.verified_user_outlined,
          Icons.verified_user_rounded,
        ),
      if (caps.contains('members.manage') || governs)
        const _Destination('/memberships', 'Equipo', Icons.groups_outlined, Icons.groups_rounded),
      // HU-042: la bandeja de alertas de pánico, sólo con panicAlerts.manage.
      if (caps.contains('panicAlerts.manage'))
        const _Destination(
          '/alertas',
          'Alertas',
          Icons.notification_important_outlined,
          Icons.notification_important_rounded,
        ),
      if (isDoctor)
        const _Destination(
          '/interconsultas',
          'Interconsultas',
          Icons.forum_outlined,
          Icons.forum_rounded,
        ),
      // Épica 9: bitácora y recordatorios organizacionales, sólo con notifications.read (HU-044/045).
      if (caps.contains('notifications.read'))
        const _Destination(
          '/notificaciones',
          'Notificaciones',
          Icons.notifications_outlined,
          Icons.notifications_rounded,
        ),
      // Épica 10: capacidades de gobierno; la política puede dárselas a un auditor (HU-049..HU-052).
      if (caps.contains('dashboard.read'))
        const _Destination(
          '/indicadores',
          'Indicadores',
          Icons.insights_outlined,
          Icons.insights_rounded,
        ),
      if (caps.contains('audit.read'))
        const _Destination(
          '/auditoria',
          'Auditoría',
          Icons.policy_outlined,
          Icons.policy_rounded,
        ),
      // Épica 11: pagos electrónicos de la organización (HU-054..HU-061, D-03/D-07).
      if (hasAnyPaymentCapability(caps))
        const _Destination(
          '/pagos',
          'Pagos',
          Icons.payments_outlined,
          Icons.payments_rounded,
        ),
      const _Destination('/profile', 'Perfil', Icons.person_outline_rounded, Icons.person_rounded),
    ];
  }
}

class _Destination {
  const _Destination(this.path, this.label, this.icon, this.activeIcon);

  final String path;
  final String label;
  final IconData icon;
  final IconData activeIcon;

  UiNavItem get item => UiNavItem(icon: icon, activeIcon: activeIcon, label: label);

  bool matches(String location) => location == path || location.startsWith('$path/');
}

OrganizationContext? _activeMembership(BuildContext context) {
  final auth = context.watch<AuthCubit>().state;
  if (auth is! Authenticated) return null;
  final id = _activeOrganizationId(context.watch<OrganizationsCubit>().state);
  return auth.profile.memberships
      .where((m) => m.organizationId == id && m.status == 'ACTIVE')
      .firstOrNull;
}

bool _hasDoctorProfile(BuildContext context) {
  final auth = context.watch<AuthCubit>().state;
  return auth is Authenticated && auth.profile.doctorProfile != null;
}

String? _activeOrganizationId(OrganizationsState state) => switch (state) {
  ActiveOrganizationLoaded(organizationId: final id) => id,
  OrganizationLoaded(organization: final org) => org.id,
  _ => null,
};

class _RailLogo extends StatelessWidget {
  const _RailLogo();

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [ui.colors.primary, ui.colors.accentAlt],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: ui.shape.groupRadius,
          boxShadow: [BoxShadow(color: ui.colors.primaryShadow, blurRadius: 16)],
        ),
        child: Icon(Icons.monitor_heart_rounded, color: ui.colors.onPrimary, size: 26),
      ),
    );
  }
}

/// Organización activa: se toca para cambiarla (HU-006b).
class _OrganizationBar extends StatelessWidget {
  const _OrganizationBar({required this.showLogo});

  final bool showLogo;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final auth = context.watch<AuthCubit>().state;
    final activeId = _activeOrganizationId(context.watch<OrganizationsCubit>().state);
    final memberships = auth is Authenticated
        ? auth.profile.memberships.where((m) => m.status == 'ACTIVE').toList()
        : const <OrganizationContext>[];
    final active = memberships.where((m) => m.organizationId == activeId).firstOrNull;
    final name =
        active?.name ??
        (auth is Authenticated && auth.profile.doctorProfile != null
            ? 'Práctica independiente'
            : 'MediOps');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          if (showLogo) ...[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: ui.colors.primarySoft,
                borderRadius: ui.shape.smallRadius,
              ),
              child: Icon(Icons.monitor_heart_rounded, color: ui.colors.primary, size: 20),
            ),
            const SizedBox(width: 10),
          ],
          if (memberships.isEmpty)
            // Paciente o tutor sin organización: no hay nada que elegir.
            Text('MediOps', style: ui.typography.strong(18, color: ui.colors.primary))
          else
            Flexible(
              child: UiPressable(
                semanticLabel: 'Cambiar de organización',
                onTap: () => _chooseOrganization(context, memberships, activeId),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: ui.colors.surface,
                    borderRadius: ui.shape.pillRadius,
                    border: Border.all(color: ui.colors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.local_hospital_outlined, size: 18, color: ui.colors.primary),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ui.typography.strong(15, color: ui.colors.text),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.expand_more_rounded, size: 20, color: ui.colors.textSecondary),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _chooseOrganization(
    BuildContext context,
    List<OrganizationContext> memberships,
    String? activeId,
  ) {
    const types = {
      'SOLO_PRACTICE': 'Consultorio independiente',
      'CLINIC': 'Clínica',
      'MEDICAL_CENTER': 'Centro médico',
    };
    showUiSheet<void>(
      context: context,
      builder: (sheetContext) => Padding(
        padding: uiSheetPadding(sheetContext),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const UiSheetHandle(),
            const UiSheetTitle('Mis organizaciones', subtitle: 'Elige con cuál trabajar ahora'),
            UiOptionGroup([
              for (final m in memberships)
                UiOption(
                  m.name,
                  detail: types[m.type] ?? m.type,
                  icon: Icons.local_hospital_outlined,
                  selected: m.organizationId == activeId,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    if (m.organizationId != activeId) {
                      context.read<OrganizationsCubit>().setActiveOrganization(m.organizationId);
                    }
                  },
                ),
              UiOption(
                'Agregar un consultorio',
                detail: 'Crea una clínica o tu práctica independiente',
                icon: Icons.add_rounded,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  context.push('/onboarding/route-selection');
                },
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
