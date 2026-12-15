import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/service_locator.dart';
import '../../../features/auth/presentation/cubits/auth_cubit.dart';
import '../../../features/auth/presentation/cubits/auth_state.dart';
import '../../../features/organizations/presentation/cubits/organizations_cubit.dart';
import '../../../features/organizations/presentation/cubits/organizations_state.dart';
import '../../../features/payments/domain/payments_models.dart' show hasAnyPaymentCapability;
import '../../../features/profile/domain/entities/organization_context.dart';
import '../../../features/profile/presentation/components/sign_out.dart';
import '../../../ui/design_system/design_system.dart';

/// Marco de la app con `UiShell` del sistema de diseño (refacto aprobado el 12-dic-2026):
///
/// * Teléfono: barra flotante con las 4 entradas principales del rol + «Más» (hoja
///   agrupada: Clínica · Gestión · Cuenta). Con 5 o menos entradas van todas. Perfil
///   es el avatar de la barra superior, junto a la organización con el rol y la campana
///   de alertas de pánico.
/// * 840–1279 px: riel compacto con las mismas entradas + «Más» (panel junto al riel).
/// * 1280 px o más: barra lateral con todo el menú agrupado, el selector de
///   organización arriba y la cuenta abajo.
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
    final location = _visiblePath(context);
    final nav = _NavPlan.of(_destinations(context));
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= kUiShellRailBreakpoint;
    final extended = width >= kUiShellExtendedBreakpoint;

    // Barra y riel compacto: las 4 principales + «Más» (si hay más de 5).
    final items = [...nav.bar, if (nav.more.isNotEmpty) _Destination.more];
    var selected = items.lastIndexWhere((d) => d.matches(location));
    if (selected < 0 && nav.more.any((d) => d.matches(location))) selected = items.length - 1;

    // Barra lateral completa: todo, agrupado.
    final sections = nav.sections;
    final flat = [for (final s in sections) ...s.$2];
    final sidebarSelected = flat.lastIndexWhere((d) => d.matches(location));

    // Pantalla completa en el teléfono: todo lo que no es una entrada del menú del rol
    // (ni Perfil) va sin barras, y se sale con la flecha o el retroceso nativo.
    final menuRoute = location == '/profile' || nav.all.any((d) => d.path == location);
    final fullScreen = !wide && !menuRoute;
    final parent = menuRoute ? null : _parentOf(location);

    void onSelected(int i) {
      final d = items[i];
      if (identical(d, _Destination.more)) {
        wide ? _openMoreFlyout(context, nav.more) : _openMoreSheet(context, nav.more);
      } else {
        context.go(d.path);
      }
    }

    final scaffold = Scaffold(
      backgroundColor: context.ui.colors.background,
      body: UiShell(
        showNav: !fullScreen,
        items: [for (final d in items) d.item],
        selectedIndex: selected < 0 ? 0 : selected,
        onSelected: onSelected,
        railLeading: const UiBrandMark(size: 44),
        railTrailing: const Center(child: _AccountAvatar(size: 40)),
        sidebar: UiNavSidebar(
          sections: [
            for (final s in sections)
              UiNavSection(title: s.$1, items: [for (final d in s.$2) d.item]),
          ],
          selectedIndex: sidebarSelected,
          onSelected: (i) => context.go(flat[i].path),
          header: const _SidebarHeader(),
          top: const _OrganizationSelector(block: true),
          footer: const _AccountRow(),
        ),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              if (wide)
                _WideTopBar(showSelector: !extended)
              else if (!fullScreen)
                const _PhoneTopBar()
              // Las subpantallas ya traen su flecha; las de primer nivel que no son del
              // menú (p. ej. el resultado de un pago) la reciben aquí.
              else if (_topLevelRoutes.contains(location))
                _BackRow(onBack: () => _goBack(context, parent!)),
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
                          constraints: const BoxConstraints(maxWidth: 1180),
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

    // El retroceso nativo vuelve a la pantalla de arriba aunque no haya historial
    // (se llegó con `go`), en lugar de cerrar la app.
    if (parent == null || GoRouter.of(context).canPop()) return scaffold;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(parent);
      },
      child: scaffold,
    );
  }

  void _goBack(BuildContext context, String parent) {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      context.go(parent);
    }
  }

  void _openMoreSheet(BuildContext context, List<_Destination> more) {
    showUiSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.88),
        child: UiSheet(
          title: 'Más',
          child: _MoreMenu(
            more: more,
            onGo: (path) {
              Navigator.of(sheetContext).pop();
              context.go(path);
            },
            onSignOut: () {
              Navigator.of(sheetContext).pop();
              _confirmSignOut(context);
            },
          ),
        ),
      ),
    );
  }

  /// En el riel compacto, «Más» abre un panel junto al riel en lugar de una hoja.
  void _openMoreFlyout(BuildContext context, List<_Destination> more) {
    final ui = context.ui;
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Cerrar menú',
      barrierColor: const Color(0x38061418),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, _, _) => SafeArea(
        child: Stack(
          children: [
            Positioned(
              left: 108,
              top: 12,
              bottom: 12,
              width: 360,
              child: Material(
                color: ui.colors.surface,
                elevation: 0,
                borderRadius: BorderRadius.circular(24),
                clipBehavior: Clip.antiAlias,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: ui.colors.border),
                  ),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 0, 6, 14),
                        child: Text('Más', style: ui.text.section.copyWith(fontSize: 20)),
                      ),
                      _MoreMenu(
                        more: more,
                        onGo: (path) {
                          Navigator.of(dialogContext).pop();
                          context.go(path);
                        },
                        onSignOut: () {
                          Navigator.of(dialogContext).pop();
                          _confirmSignOut(context);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      transitionBuilder: (_, animation, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: SlideTransition(
          position: Tween(begin: const Offset(-0.02, 0), end: Offset.zero).animate(animation),
          child: child,
        ),
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context) => confirmSignOut(context);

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
          // «Directorio» no le dice nada al paciente: es donde busca su clínica.
          'Clínicas',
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
      // Épica 9: bitácora y recordatorios organizacionales (HU-044/045). La dueña y la dirección
      // la ven siempre; el resto, con notifications.read.
      if (governs || caps.contains('notifications.read'))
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
        const _Destination('/auditoria', 'Auditoría', Icons.policy_outlined, Icons.policy_rounded),
      // Épica 11: pagos electrónicos de la organización (HU-054..HU-061, D-03/D-07).
      if (hasAnyPaymentCapability(caps))
        const _Destination('/pagos', 'Pagos', Icons.payments_outlined, Icons.payments_rounded),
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

  /// La entrada «Más» de la barra y del riel compacto: no es una ruta.
  static const more = _Destination(
    '#more',
    'Más',
    Icons.more_horiz_rounded,
    Icons.more_horiz_rounded,
  );

  UiNavItem get item => UiNavItem(icon: icon, activeIcon: activeIcon, label: label);

  bool matches(String location) => location == path || location.startsWith('$path/');

  /// Grupo en el menú «Más» y en la barra lateral.
  String get group => _groups[path] ?? 'Clínica';

  /// Línea que explica la entrada en el menú «Más».
  String? get description => _descriptions[path];
}

/// Orden de importancia: las primeras 4 del rol van a la barra.
const _priority = [
  '/home',
  '/agenda',
  '/citas',
  '/patients',
  '/clinical/my-patients',
  '/mis-pagos',
  '/directorio',
  '/interconsultas',
  '/recetas',
  '/memberships',
  '/alertas',
  '/clinical/access-requests',
  '/indicadores',
  '/auditoria',
  '/pagos',
  '/notificaciones',
];

const _groups = {
  '/clinical/my-patients': 'Clínica',
  '/recetas': 'Clínica',
  '/interconsultas': 'Clínica',
  '/clinical/access-requests': 'Clínica',
  '/directorio': 'Clínica',
  '/memberships': 'Gestión',
  '/alertas': 'Gestión',
  '/indicadores': 'Gestión',
  '/auditoria': 'Gestión',
  '/pagos': 'Gestión',
  '/notificaciones': 'Gestión',
};

const _descriptions = {
  '/clinical/my-patients': 'Pacientes con acceso clínico vigente',
  '/recetas': 'Recetas que emitiste',
  '/interconsultas': 'Solicitudes de segunda opinión',
  '/clinical/access-requests': 'Solicitudes de acceso al expediente',
  '/memberships': 'Integrantes, roles e invitaciones',
  '/alertas': 'Botón de pánico de tus pacientes',
  '/indicadores': 'Citas, ocupación y pagos',
  '/auditoria': 'Quién hizo qué y cuándo',
  '/pagos': 'Cobros y conciliación',
  '/notificaciones': 'Avisos y recordatorios enviados',
  '/directorio': 'Clínicas a las que puedes unirte',
};

/// Reparto de las entradas del rol: hasta 5 caben en la barra; con más, las 4
/// principales van a la barra y el resto a «Más». Perfil no entra: es el avatar.
class _NavPlan {
  const _NavPlan(this.bar, this.more);

  factory _NavPlan.of(List<_Destination> all) {
    int rank(_Destination d) {
      final i = _priority.indexOf(d.path);
      return i < 0 ? _priority.length : i;
    }

    final sorted = all.where((d) => d.path != '/profile').toList()
      ..sort((a, b) => rank(a).compareTo(rank(b)));
    if (sorted.length <= 5) return _NavPlan(sorted, const []);
    return _NavPlan(sorted.sublist(0, 4), sorted.sublist(4));
  }

  List<_Destination> get all => [...bar, ...more];

  final List<_Destination> bar;
  final List<_Destination> more;

  /// Barra lateral: las principales sin título y el resto por grupo.
  List<(String?, List<_Destination>)> get sections => [
    (null, bar),
    for (final g in const ['Clínica', 'Gestión'])
      (
        g,
        [
          for (final d in more)
            if (d.group == g) d,
        ],
      ),
  ];
}

/// Rutas de primer nivel del marco (las de `ShellRoute` en app_router.dart). Sus
/// páginas no dibujan flecha de regreso; las subrutas (`/patients/:id`,
/// `/profile/seguridad`…) sí.
const _topLevelRoutes = {
  '/home',
  '/profile',
  '/patients',
  '/directorio',
  '/agenda',
  '/citas',
  '/recetas',
  '/indicadores',
  '/auditoria',
  '/pagos',
  '/pagos/mock-checkout',
  '/mis-pagos',
  '/clinical/my-patients',
  '/clinical/access-requests',
  '/memberships',
  '/alertas',
  '/interconsultas',
  '/notificaciones',
};

/// A dónde regresa una pantalla completa sin historial: la ruta de arriba
/// (`/patients/123` → `/patients`); las de primer nivel, al inicio.
/// La ruta que se ve. Con `push` el estado del shell sigue siendo el de la ruta base
/// (`/agenda`), así que se toma la última pantalla apilada (`/agenda/cita/…`).
String _visiblePath(BuildContext context) {
  final config = GoRouter.of(context).routerDelegate.currentConfiguration;
  final last = config.isEmpty ? null : config.last;
  if (last is ImperativeRouteMatch) return last.matches.uri.path;
  return GoRouterState.of(context).uri.path;
}

String _parentOf(String location) {
  if (_topLevelRoutes.contains(location)) return '/home';
  // Los resultados (cita agendada, pago) traen sus propias acciones y regresan a Citas.
  if (location == '/pagos/resultado' || location == '/citas/agendada') return '/citas';
  // El detalle de una cita: /citas/cita/… regresa a /citas, no a /citas/cita.
  if (location.startsWith('/citas/cita/') && !location.endsWith('/cambiar')) return '/citas';
  if (location.startsWith('/mis-pagos/pago/')) return '/mis-pagos';
  if (location.startsWith('/pagos/pago/')) return '/pagos';
  final cut = location.lastIndexOf('/');
  return cut <= 0 ? '/home' : location.substring(0, cut);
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

/// Nombre y correo de la cuenta, para el avatar y la fila de cuenta.
(String, String) _account(BuildContext context) {
  final auth = context.watch<AuthCubit>().state;
  if (auth is! Authenticated) return ('MediOps', '');
  final p = auth.profile;
  final full = [p.firstName, p.lastName].whereType<String>().join(' ').trim();
  final name = (p.displayName?.trim().isNotEmpty ?? false)
      ? p.displayName!.trim()
      : (full.isNotEmpty ? full : p.email);
  return (name, p.email);
}

/* ───────────── Piezas del marco ───────────── */

/// Logo: cuadro con degradado de marca.
class _SidebarHeader extends StatelessWidget {
  const _SidebarHeader();

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          const UiBrandMark(size: 38),
          const SizedBox(width: 10),
          Text(
            'MediOps',
            style: ui.typography.strong(
              19,
              weight: FontWeight.w800,
              color: ui.colors.primary,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Avatar con las iniciales de la cuenta; lleva a Perfil.
class _AccountAvatar extends StatelessWidget {
  const _AccountAvatar({this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    final (name, _) = _account(context);
    return UiPressable(
      onTap: () => context.go('/profile'),
      semanticLabel: 'Mi perfil',
      focusRadius: BorderRadius.circular(size),
      child: _Initials(name: name, size: size),
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials({required this.name, required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Color.alphaBlend(ui.colors.primarySoft, ui.colors.surface),
      ),
      child: Text(
        iniciales(name),
        style: ui.typography.strong(
          size * 0.36,
          weight: FontWeight.w800,
          color: ui.colors.primary,
          height: 1,
        ),
      ),
    );
  }
}

/// Pie de la barra lateral: la cuenta.
class _AccountRow extends StatelessWidget {
  const _AccountRow();

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final (name, email) = _account(context);
    return UiPressable(
      onTap: () => context.go('/profile'),
      semanticLabel: 'Mi perfil',
      scale: 0.98,
      focusRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            _Initials(name: name, size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui.typography.strong(14, weight: FontWeight.w800, color: ui.colors.text),
                  ),
                  if (email.isNotEmpty)
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ui.typography.strong(
                        12.5,
                        weight: FontWeight.w600,
                        color: ui.colors.textTertiary,
                      ),
                    ),
                ],
              ),
            ),
            Icon(Icons.more_horiz_rounded, size: 20, color: ui.colors.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// Campana de alertas de pánico (sólo con panicAlerts.manage).
class _AlertsButton extends StatelessWidget {
  const _AlertsButton();

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final caps = _activeMembership(context)?.effectiveCapabilities ?? const <String>[];
    if (!caps.contains('panicAlerts.manage')) return const SizedBox.shrink();
    return UiPressable(
      onTap: () => context.go('/alertas'),
      semanticLabel: 'Alertas de pánico',
      focusRadius: BorderRadius.circular(20),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: ui.colors.surface,
          border: Border.all(color: ui.colors.border),
        ),
        child: Icon(Icons.notification_important_outlined, size: 20, color: ui.colors.text),
      ),
    );
  }
}

/// Organización activa y el rol en ella; se toca para cambiarla (HU-006b).
/// [block] es la versión de la barra lateral (a todo lo ancho, 52 de alto).
class _OrganizationSelector extends StatelessWidget {
  const _OrganizationSelector({this.block = false, this.height = 44});

  final bool block;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final auth = context.watch<AuthCubit>().state;
    final activeId = _activeOrganizationId(context.watch<OrganizationsCubit>().state);
    final memberships = auth is Authenticated
        ? auth.profile.memberships.where((m) => m.status == 'ACTIVE').toList()
        : const <OrganizationContext>[];
    final active = memberships.where((m) => m.organizationId == activeId).firstOrNull;

    if (memberships.isEmpty) {
      // Paciente, tutor o práctica independiente: no hay organización que elegir.
      if (block) return const SizedBox.shrink();
      final independent = auth is Authenticated && auth.profile.doctorProfile != null;
      return Text(
        independent ? 'Práctica independiente' : 'MediOps',
        style: ui.typography.strong(18, weight: FontWeight.w800, color: ui.colors.primary),
      );
    }

    final name = active?.name ?? 'Elige una organización';
    final role = active == null ? null : rolLegible(active.governanceRole, active.operationalRole);
    final radius = BorderRadius.circular(block ? 16 : 999);
    return UiPressable(
      semanticLabel: 'Cambiar de organización',
      onTap: () => _chooseOrganization(context, memberships, activeId),
      scale: 0.98,
      focusRadius: radius,
      child: Container(
        height: block ? 52 : height,
        constraints: block ? null : const BoxConstraints(maxWidth: 320),
        padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
        decoration: BoxDecoration(
          color: ui.colors.surface,
          borderRadius: radius,
          border: Border.all(color: ui.colors.border),
        ),
        child: Row(
          mainAxisSize: block ? MainAxisSize.max : MainAxisSize.min,
          children: [
            Icon(Icons.local_hospital_outlined, size: 18, color: ui.colors.primary),
            const SizedBox(width: 10),
            Flexible(
              fit: block ? FlexFit.tight : FlexFit.loose,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui.typography.strong(14, weight: FontWeight.w800, color: ui.colors.text),
                  ),
                  if (role != null)
                    Text(
                      role,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ui.typography.strong(
                        block ? 12 : 11.5,
                        weight: FontWeight.w600,
                        color: ui.colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              block ? Icons.unfold_more_rounded : Icons.expand_more_rounded,
              size: block ? 18 : 20,
              color: ui.colors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

/// Fila con la flecha de regreso, arriba a la izquierda, para las pantallas completas
/// del teléfono que no traen la suya.
class _BackRow extends StatelessWidget {
  const _BackRow({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: UiPressable(
          onTap: onBack,
          semanticLabel: 'Regresar',
          focusRadius: BorderRadius.circular(22),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(Icons.arrow_back_rounded, size: 24, color: ui.colors.text),
          ),
        ),
      ),
    );
  }
}

/// Barra superior en el teléfono: logo, organización y rol, alertas y avatar.
class _PhoneTopBar extends StatelessWidget {
  const _PhoneTopBar();

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: ui.colors.primary,
              borderRadius: BorderRadius.circular(11),
              boxShadow: [
                BoxShadow(
                  color: ui.colors.primaryShadow,
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(Icons.monitor_heart_rounded, color: ui.colors.onPrimary, size: 20),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Align(alignment: Alignment.centerLeft, child: _OrganizationSelector(height: 40)),
          ),
          const SizedBox(width: 10),
          const _AlertsButton(),
          const SizedBox(width: 10),
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: ui.colors.border),
            ),
            child: const Padding(padding: EdgeInsets.all(2), child: _AccountAvatar(size: 34)),
          ),
        ],
      ),
    );
  }
}

/// Barra superior en ventana ancha: la organización (si el riel es compacto) y las
/// alertas. La cuenta vive en el riel o en la barra lateral.
class _WideTopBar extends StatelessWidget {
  const _WideTopBar({required this.showSelector});

  final bool showSelector;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 32, 6),
      child: SizedBox(
        height: 44,
        // Sin Spacer: junto a un Flexible flojo se reparten el sobrante a medias y la
        // campana no llega al borde derecho.
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            if (showSelector) const Flexible(child: _OrganizationSelector()) else const SizedBox(),
            const _AlertsButton(),
          ],
        ),
      ),
    );
  }
}

/// Menú agrupado de «Más» (hoja en el teléfono, panel junto al riel compacto).
class _MoreMenu extends StatelessWidget {
  const _MoreMenu({required this.more, required this.onGo, required this.onSignOut});

  final List<_Destination> more;
  final ValueChanged<String> onGo;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final (_, email) = _account(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final g in const ['Clínica', 'Gestión'])
          if (more.any((d) => d.group == g)) ...[
            _GroupTitle(g),
            _MoreGroup([
              for (final d in more.where((d) => d.group == g))
                _MoreRow(d.label, detail: d.description, icon: d.icon, onTap: () => onGo(d.path)),
            ]),
            const SizedBox(height: 18),
          ],
        const _GroupTitle('Cuenta'),
        _MoreGroup([
          _MoreRow(
            'Mi perfil',
            detail: email.isEmpty ? null : email,
            icon: Icons.person_outline_rounded,
            onTap: () => onGo('/profile'),
          ),
          _MoreRow(
            'Apariencia',
            detail: 'Tema y color',
            icon: Icons.palette_outlined,
            onTap: () => onGo('/profile/appearance-settings'),
          ),
          _MoreRow('Cerrar sesión', icon: Icons.logout_rounded, danger: true, onTap: onSignOut),
        ]),
      ],
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(6, 2, 6, 10), child: UiGroupLabel(label));
}

/// Grupo de «Más»: filas sobre el fondo alterno, separadas por una línea fina.
class _MoreGroup extends StatelessWidget {
  const _MoreGroup(this.rows);

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.ui.colors;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: c.surfaceAlt, borderRadius: BorderRadius.circular(22)),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Container(height: 1, color: uiSubtleBorder(c)),
            rows[i],
          ],
        ],
      ),
    );
  }
}

/// Fila de «Más»: ícono en caja, título, detalle y flecha (sin flecha si es peligrosa).
class _MoreRow extends StatelessWidget {
  const _MoreRow(
    this.label, {
    required this.icon,
    required this.onTap,
    this.detail,
    this.danger = false,
  });

  final String label;
  final String? detail;
  final IconData icon;
  final bool danger;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return UiPressable(
      onTap: onTap,
      scale: 0.99,
      focusRadius: BorderRadius.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            UiIconBox(icon: icon, tone: danger ? UiTone.error : UiTone.brand, size: 40),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui.text.item.copyWith(color: danger ? ui.colors.danger : null),
                  ),
                  if (detail != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      detail!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ui.text.support,
                    ),
                  ],
                ],
              ),
            ),
            if (!danger) ...[
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, size: 22, color: ui.colors.textTertiary),
            ],
          ],
        ),
      ),
    );
  }
}

void _chooseOrganization(
  BuildContext context,
  List<OrganizationContext> memberships,
  String? activeId,
) {
  showUiSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => OrganizationChooserSheet(
      memberships: memberships,
      activeId: activeId,
      onChoose: (id) => context.read<OrganizationsCubit>().setActiveOrganization(id),
      onAdd: () => context.push('/onboarding/route-selection'),
    ),
  );
}

/// «¿Con qué clínica trabajas?»: la que está en uso primero, el papel en cada una y, con
/// más de 6, un buscador. «Agregar un consultorio» queda fijo abajo.
class OrganizationChooserSheet extends StatefulWidget {
  const OrganizationChooserSheet({
    super.key,
    required this.memberships,
    required this.activeId,
    required this.onChoose,
    required this.onAdd,
  });

  final List<OrganizationContext> memberships;
  final String? activeId;
  final ValueChanged<String> onChoose;
  final VoidCallback onAdd;

  @override
  State<OrganizationChooserSheet> createState() => _OrganizationChooserSheetState();
}

class _OrganizationChooserSheetState extends State<OrganizationChooserSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _fold(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[áà]'), 'a')
      .replaceAll(RegExp('[éè]'), 'e')
      .replaceAll(RegExp('[íì]'), 'i')
      .replaceAll(RegExp('[óò]'), 'o')
      .replaceAll(RegExp('[úùü]'), 'u');

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final all = [
      ...widget.memberships.where((m) => m.organizationId == widget.activeId),
      ...widget.memberships.where((m) => m.organizationId != widget.activeId),
    ];
    final query = _fold(_search.text.trim());
    final shown = query.isEmpty ? all : all.where((m) => _fold(m.name).contains(query)).toList();
    return UiSheet(
      title: '¿Con qué clínica trabajas?',
      subtitle: 'Lo que ves en el menú depende de la clínica y de tu papel en ella.',
      actions: [
        UiButton(
          label: 'Agregar un consultorio',
          icon: Icons.add_rounded,
          variant: UiButtonVariant.secondary,
          expand: true,
          onPressed: () {
            Navigator.of(context).pop();
            widget.onAdd();
          },
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (all.length > 6) ...[
            UiSearchField(
              controller: _search,
              hint: 'Nombre de la clínica',
              color: ui.colors.background,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
          ],
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'Ninguna clínica se llama así.',
                style: ui.text.support,
                textAlign: TextAlign.center,
              ),
            )
          else
            UiItemList(
              children: [
                for (final m in shown)
                  UiListItem(
                    leading: UiAvatar(name: m.name, size: 40),
                    title: m.name,
                    detail: rolLegible(m.governanceRole, m.operationalRole),
                    trailing: m.organizationId == widget.activeId
                        ? const UiStatusChip('En uso', tone: UiTone.success)
                        : null,
                    onTap: () {
                      Navigator.of(context).pop();
                      if (m.organizationId != widget.activeId) widget.onChoose(m.organizationId);
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
