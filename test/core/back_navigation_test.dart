import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/core/router/back_navigation.dart';

void main() {
  NavigationHistory walk(List<String> path) {
    final h = NavigationHistory();
    for (final l in path) {
      h.record(l, null);
    }
    return h;
  }

  group('NavigationHistory', () {
    test('apila las pantallas recorridas y regresa a la anterior', () {
      final h = walk(['/home', '/agenda', '/patients']);
      expect(h.locations, ['/home', '/agenda', '/patients']);
      expect(h.previous?.location, '/agenda');
    });

    test('volver a una pantalla de la pila la recorta hasta ella', () {
      final h = walk(['/home', '/agenda', '/patients', '/home']);
      expect(h.locations, ['/home']);
      expect(h.previous, isNull);
    });

    test('subir a la pantalla de arriba reemplaza la actual', () {
      final h = walk(['/home', '/patients/123', '/patients']);
      expect(h.locations, ['/home', '/patients']);
      expect(h.previous?.location, '/home');
    });

    test('bajar a un detalle se apila', () {
      final h = walk(['/home', '/patients', '/patients/123']);
      expect(h.previous?.location, '/patients');
    });

    test('la misma ruta con otra consulta es otra pantalla', () {
      final h = walk(['/home', '/directorio', '/directorio?tab=mis']);
      expect(h.locations, ['/home', '/directorio', '/directorio?tab=mis']);
    });

    test('entrar a la sesión empieza otra pila', () {
      final h = walk(['/', '/forgot-password', '/', '/splash', '/home']);
      expect(h.locations, ['/home']);
    });

    test('salir de la sesión no deja el inicio detrás del ingreso', () {
      final h = walk(['/home', '/agenda', '/']);
      expect(h.locations, ['/']);
    });

    test('conserva lo que viajó con la pantalla', () {
      final h = NavigationHistory()
        ..record('/home', null)
        ..record('/patients/1', 'Inicio')
        ..record('/agenda', null);
      expect(h.previous?.extra, 'Inicio');
    });
  });

  group('fallbackOf', () {
    test('en el inicio y en el ingreso pregunta si salir', () {
      expect(fallbackOf('/home'), isNull);
      expect(fallbackOf('/'), isNull);
      expect(fallbackOf('/onboarding/route-selection'), isNull);
    });

    test('sin historial sube a la pantalla de arriba', () {
      expect(fallbackOf('/agenda'), '/home');
      expect(fallbackOf('/patients/123'), '/patients');
      expect(fallbackOf('/citas/cita/9'), '/citas');
      expect(fallbackOf('/alertas/avisos'), '/alertas');
      expect(fallbackOf('/forgot-password'), '/');
      expect(fallbackOf('/onboarding/create-organization'), '/onboarding/route-selection');
    });
  });
}
