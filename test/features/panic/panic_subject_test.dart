import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/panic/domain/panic_models.dart';
import 'package:medi_ops_frontend/features/panic/infrastructure/panic_repository.dart';
import 'package:medi_ops_frontend/features/panic/presentation/components/panic_section.dart';
import 'package:medi_ops_frontend/l10n/app_localizations.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Panic extends Mock implements PanicRepository {}

const _phone = Size(412, 915);
const _wide = Size(1440, 1000);
final _now = DateTime(2026, 11, 27, 17);

late _Panic _repo;

String _iso(int day, int h, int m) => DateTime(2026, 11, day, h, m).toUtc().toIso8601String();

PanicAlert _alert(String status, {int retries = 0, String? message}) => PanicAlert.fromJson({
  'alertId': 'a1',
  'patientId': 'p1',
  'organizationId': 'o1',
  'organizationName': 'Clínica E3',
  'status': status,
  'createdAt': _iso(27, 16, 33),
  'retries': retries,
  'message': ?message,
  if (status != 'OPEN') ...{'acknowledgedAt': _iso(27, 16, 35), 'acknowledgedByName': 'QA Enfer'},
  if (status == 'CLOSED') ...{
    'closedAt': _iso(27, 16, 40),
    'closedByName': 'QA Director',
    'outcome': 'CONTACTED',
  },
});

SubjectPanic _subject({
  List<PanicAlert> alerts = const [],
  bool canRaise = true,
  List<(String, String)> orgs = const [('o1', 'Clínica E3')],
}) => SubjectPanic(
  patientId: 'p1',
  patientName: 'Ana',
  canRaise: canRaise,
  organizations: orgs,
  alerts: alerts,
  windowMinutes: 10,
  disclaimer: panicDisclaimer,
);

Future<void> _pump(WidgetTester tester, {bool compact = true, Size size = _phone}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildUiTheme(UiTheme.light),
      locale: const Locale('es'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en'), Locale('es')],
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: PanicSection(compact: compact, now: _now),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _answer(SubjectPanic s) => when(
  () => _repo.forSubject(patientId: any(named: 'patientId')),
).thenAnswer((_) async => Success(s));

void main() {
  setUp(() {
    _repo = _Panic();
    serviceLocator.registerSingleton<PanicRepository>(_repo);
    _answer(_subject());
  });
  tearDown(serviceLocator.reset);

  test('la hora se dice según el día', () {
    final today = DateTime(2026, 11, 27, 16, 33);
    final other = DateTime(2026, 11, 20, 9, 5);
    expect(panicAt(today, _now), 'a las 16:33');
    expect(panicAt(other, _now), 'el 20 nov, 09:05');
    expect(panicDay(today, _now), 'Hoy, 16:33');
    expect(panicDay(today, _now, lower: true), 'hoy, 16:33');
    expect(panicDay(other, _now), '20 nov, 09:05');
  });

  group('inicio', () {
    testWidgets('sin alerta en curso: la pregunta y el botón', (tester) async {
      await _pump(tester);
      expect(find.text('¿Necesitas ayuda ahora?'), findsOneWidget);
      expect(find.text('Avisamos a tu clínica. Si es grave, llama al 911.'), findsOneWidget);
      expect(find.text('Pedir ayuda'), findsOneWidget);
    });

    testWidgets('enviada: cuándo y dónde, sin quitar el botón', (tester) async {
      _answer(_subject(alerts: [_alert('OPEN')]));
      await _pump(tester);
      expect(find.text('Pediste ayuda a las 16:33'), findsOneWidget);
      expect(find.text('Está en la bandeja de Clínica E3; aún nadie la abre.'), findsOneWidget);
      expect(find.text('Enviada'), findsOneWidget);
      expect(find.text('911'), findsOneWidget);
      expect(find.text('Pedir ayuda'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('vista: quién y a qué hora', (tester) async {
      _answer(_subject(alerts: [_alert('ACKNOWLEDGED')]));
      await _pump(tester);
      expect(find.text('QA Enfer vio tu alerta'), findsOneWidget);
      expect(find.text('A las 16:35, en Clínica E3.'), findsOneWidget);
      expect(find.text('Vista'), findsOneWidget);
    });

    testWidgets('cerrada: la última y qué hicieron', (tester) async {
      _answer(_subject(alerts: [_alert('CLOSED')]));
      await _pump(tester);
      expect(find.text('¿Necesitas ayuda ahora?'), findsOneWidget);
      expect(find.text('Última: hoy, 16:33 ·'), findsOneWidget);
      expect(find.text('Cerrada'), findsOneWidget);
      expect(find.text('Te contactó el personal'), findsOneWidget);
    });
  });

  group('pedir ayuda', () {
    testWidgets('hoja con mensaje y el 911 una vez; envía a la clínica', (tester) async {
      when(
        () => _repo.raise(
          any(),
          message: any(named: 'message'),
          patientId: any(named: 'patientId'),
        ),
      ).thenAnswer(
        (_) async => Success(
          RaiseOutcome(
            alert: _alert('OPEN'),
            created: true,
            windowMinutes: 10,
            disclaimer: panicDisclaimer,
          ),
        ),
      );
      await _pump(tester);
      await tester.tap(find.text('Pedir ayuda'));
      await tester.pumpAndSettle();
      expect(find.text('¿Pedir ayuda?'), findsOneWidget);
      expect(find.text('Avisamos al personal de Clínica E3.'), findsOneWidget);
      expect(find.text('¿A qué clínica?'), findsNothing);
      expect(find.text('¿Es grave?'), findsOneWidget);
      expect(find.text('Llamar al 911'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Me duele el pecho');
      await tester.pump();
      expect(find.text('Lo lee el personal. 17/280'), findsOneWidget);
      await tester.tap(find.text('Enviar alerta'));
      await tester.pumpAndSettle();
      verify(() => _repo.raise('o1', message: 'Me duele el pecho', patientId: null)).called(1);
      expect(find.text('Avisamos a tu clínica'), findsOneWidget);
      expect(find.text('Enviada'), findsWidgets);
      expect(find.text('Hoy a las 16:33'), findsOneWidget);
      expect(find.text('Alguien del personal la ve'), findsOneWidget);
      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();
      expect(find.text('Avisamos a tu clínica'), findsNothing);
    });

    testWidgets('con dos clínicas se elige a cuál', (tester) async {
      _answer(_subject(orgs: const [('o1', 'Clínica E3'), ('o2', 'Consultorio Demo')]));
      when(
        () => _repo.raise(
          any(),
          message: any(named: 'message'),
          patientId: any(named: 'patientId'),
        ),
      ).thenAnswer(
        (_) async => Success(
          RaiseOutcome(
            alert: _alert('OPEN', retries: 1),
            created: false,
            windowMinutes: 10,
            disclaimer: panicDisclaimer,
          ),
        ),
      );
      await _pump(tester);
      await tester.tap(find.text('Pedir ayuda'));
      await tester.pumpAndSettle();
      expect(find.text('¿A qué clínica?'), findsOneWidget);
      await tester.tap(find.text('Consultorio Demo'));
      await tester.pump();
      await tester.tap(find.text('Enviar alerta'));
      await tester.pumpAndSettle();
      verify(() => _repo.raise('o2', message: '', patientId: null)).called(1);
      // El repetido lo dice tal cual, con los intentos.
      expect(find.text('Ya habías pedido ayuda'), findsOneWidget);
      expect(find.text('Hoy a las 16:33 · la pediste tú · 2 intentos'), findsOneWidget);
    });

    testWidgets('en ventana ancha la hoja va al lado', (tester) async {
      await _pump(tester, size: _wide);
      await tester.tap(find.text('Pedir ayuda'));
      await tester.pumpAndSettle();
      expect(find.text('¿Pedir ayuda?'), findsOneWidget);
      expect(tester.getTopLeft(find.text('¿Pedir ayuda?')).dx, greaterThan(_wide.width / 2));
      expect(tester.takeException(), isNull);
    });
  });

  group('Botón de pánico', () {
    testWidgets('cómo funciona, el botón y tus alertas', (tester) async {
      _answer(
        _subject(
          alerts: [
            _alert('ACKNOWLEDGED', retries: 1, message: 'Me siento mal'),
            _alert('CLOSED'),
          ],
        ),
      );
      await _pump(tester, compact: false);
      expect(find.text('Cómo funciona'), findsOneWidget);
      expect(find.text('Pedir ayuda'), findsOneWidget);
      expect(find.text('Tus alertas'), findsOneWidget);
      expect(find.text('QA Enfer la vio a las 16:35.'), findsOneWidget);
      expect(find.text('Tu mensaje: «Me siento mal»'), findsOneWidget);
      expect(find.text('Clínica E3 · 2 intentos'), findsOneWidget);
      expect(find.text('Te contactó el personal · QA Director, hoy, 16:40'), findsOneWidget);
    });

    testWidgets('sin permiso para enviar: lo dice', (tester) async {
      _answer(_subject(canRaise: false));
      await _pump(tester, compact: false);
      expect(find.text('Pedir ayuda'), findsNothing);
      expect(find.textContaining('hace falta el permiso'), findsOneWidget);
      expect(find.text('Aún no has pedido ayuda.'), findsOneWidget);
    });
  });
}
