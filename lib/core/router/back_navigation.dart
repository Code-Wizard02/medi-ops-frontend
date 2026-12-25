import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemNavigator;
import 'package:go_router/go_router.dart';

import '../../ui/design_system/design_system.dart';

/// Retroceso nativo (botón o gesto «atrás» de Android) con historial propio.
///
/// Casi toda la app navega con `go`, que reemplaza la pila del router: sin esto el
/// retroceso cerraba la app aunque se hubieran recorrido varias pantallas. Ahora:
///
/// 1. Un diálogo o una hoja abiertos se cierran primero.
/// 2. Una pantalla abierta con `push` vuelve con `pop`, para que la de abajo reciba su
///    resultado (p. ej. la bandeja de alertas se recarga).
/// 3. Si no, regresa a la pantalla anterior del historial.
/// 4. Sin historial (se entró por un enlace o un aviso) sube a la pantalla de arriba.
/// 5. En el inicio pregunta si quieres salir de la app.
class AppBackButtonDispatcher extends RootBackButtonDispatcher {
  AppBackButtonDispatcher(this._router, this._popups) {
    _router.routerDelegate.addListener(_record);
    _record();
  }

  final GoRouter _router;
  final PopupTracker _popups;
  final NavigationHistory history = NavigationHistory();
  bool _confirming = false;

  @override
  Future<bool> didPopRoute() async {
    if (_popups.open || _pushedOnTop) return super.didPopRoute();
    return back();
  }

  /// Lo mismo que el retroceso nativo, para las flechas que no tienen una pantalla de
  /// arriba fija.
  Future<bool> back() async {
    final current = _visible;
    final previous = history.previous;
    if (previous != null) {
      _router.go(previous.location, extra: previous.extra);
      return true;
    }
    final parent = fallbackOf(current.uri.path);
    if (parent != null) {
      _router.go(parent);
      return true;
    }
    if (kIsWeb) return false;
    await _confirmExit();
    return true;
  }

  bool get _pushedOnTop {
    final config = _router.routerDelegate.currentConfiguration;
    return config.isNotEmpty && config.last is ImperativeRouteMatch;
  }

  /// La ruta que se ve: con `push` la configuración conserva la ruta base y lo apilado
  /// va en la última coincidencia.
  ({Uri uri, Object? extra}) get _visible {
    final config = _router.routerDelegate.currentConfiguration;
    final last = config.isEmpty ? null : config.last;
    if (last is ImperativeRouteMatch) return (uri: last.matches.uri, extra: last.matches.extra);
    return (uri: config.uri, extra: config.extra);
  }

  void _record() {
    final config = _router.routerDelegate.currentConfiguration;
    if (config.isEmpty) return;
    final v = _visible;
    history.record(v.uri.toString(), v.extra);
  }

  Future<void> _confirmExit() async {
    final context = _router.routerDelegate.navigatorKey.currentContext;
    if (context == null || _confirming) return;
    _confirming = true;
    try {
      final leave = await showUiConfirm(
        context,
        title: '¿Salir de MediOps?',
        body: 'La app se cierra. Tu sesión sigue abierta para la próxima vez.',
        confirmLabel: 'Salir',
        cancelLabel: 'Seguir aquí',
        icon: Icons.logout_rounded,
      );
      if (leave) await SystemNavigator.pop();
    } finally {
      _confirming = false;
    }
  }
}

/// Las pantallas recorridas, de la más antigua a la actual.
///
/// * Volver a una pantalla que ya está en la pila la recorta hasta ella (así ir y venir
///   entre pestañas no deja una cola infinita).
/// * Subir a la pantalla de arriba (`/patients/123` → `/patients`, la flecha de la
///   página) reemplaza la actual en lugar de apilarse.
/// * Entrar o salir de la sesión empieza otra pila: el ingreso no queda detrás del inicio.
class NavigationHistory {
  static const _max = 40;

  final List<({String location, Object? extra})> _stack = [];

  @visibleForTesting
  List<String> get locations => [for (final e in _stack) e.location];

  /// La pantalla a la que regresa el retroceso, o `null` si no hay historial.
  ({String location, Object? extra})? get previous =>
      _stack.length < 2 ? null : _stack[_stack.length - 2];

  void record(String location, Object? extra) {
    final entry = (location: location, extra: extra);
    if (_stack.isEmpty || _signedIn(_stack.last.location) != _signedIn(location)) {
      _stack
        ..clear()
        ..add(entry);
      return;
    }
    final at = _stack.lastIndexWhere((e) => e.location == location);
    if (at >= 0) {
      _stack
        ..removeRange(at + 1, _stack.length)
        ..[at] = entry;
      return;
    }
    if (_isAncestor(location, _stack.last.location)) {
      _stack.last = entry;
      return;
    }
    _stack.add(entry);
    if (_stack.length > _max) _stack.removeAt(0);
  }

  static String _path(String location) => Uri.parse(location).path;

  static bool _isAncestor(String a, String b) {
    final pa = _path(a), pb = _path(b);
    return pa != pb && pb.startsWith(pa == '/' ? '/' : '$pa/');
  }

  static bool _signedIn(String location) => !_outsideSession(_path(location));
}

const _outside = [
  '/forgot-password',
  '/reset-password',
  '/verify-email',
  '/splash',
  '/privacy-consent',
  '/onboarding',
  '/invitaciones',
  '/verificar',
  '/auth',
];

bool _outsideSession(String path) =>
    path == '/' || _outside.any((p) => path == p || path.startsWith('$p/'));

/// A dónde sube el retroceso sin historial; `null` en la raíz (el inicio, el ingreso),
/// donde se pregunta si salir.
@visibleForTesting
String? fallbackOf(String path) {
  if (path == '/home' || path == '/' || path == '/splash' || path == '/privacy-consent') {
    return null;
  }
  if (path == '/onboarding/route-selection') return null;
  if (path.startsWith('/onboarding/')) return '/onboarding/route-selection';
  if (const ['/forgot-password', '/reset-password', '/verify-email'].contains(path)) return '/';
  if (_outsideSession(path)) return null;
  return parentLocationOf(path);
}

/// Las rutas de primer nivel dentro del marco: suben al inicio.
const topLevelRoutes = {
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
String parentLocationOf(String location) {
  if (topLevelRoutes.contains(location)) return '/home';
  // Los resultados (cita agendada, pago) traen sus propias acciones y regresan a Citas.
  if (location == '/pagos/resultado' || location == '/citas/agendada') return '/citas';
  // El detalle de una cita: /citas/cita/… regresa a /citas, no a /citas/cita.
  if (location.startsWith('/citas/cita/') && !location.endsWith('/cambiar')) return '/citas';
  if (location.startsWith('/mis-pagos/pago/')) return '/mis-pagos';
  if (location.startsWith('/pagos/pago/')) return '/pagos';
  final cut = location.lastIndexOf('/');
  return cut <= 0 ? '/home' : location.substring(0, cut);
}

/// Sabe si hay un diálogo, una hoja o un menú encima, en el navegador raíz o en el del
/// marco (cada uno lleva su propio observador).
class PopupTracker {
  final Set<Route<dynamic>> _popups = {};

  bool get open => _popups.isNotEmpty;

  NavigatorObserver observer() => _PopupObserver(_popups);
}

class _PopupObserver extends NavigatorObserver {
  _PopupObserver(this._popups);

  final Set<Route<dynamic>> _popups;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) _popups.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _popups.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _popups.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _popups.remove(oldRoute);
    if (newRoute is PopupRoute) _popups.add(newRoute);
  }
}
