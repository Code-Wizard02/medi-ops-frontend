import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/clinical/domain/clinical_models.dart';
import 'package:medi_ops_frontend/features/clinical/infrastructure/clinical_repository.dart';
import 'package:medi_ops_frontend/features/clinical/presentation/components/vitals_widgets.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements ClinicalRepository {}

late _Repo _repo;

/// Sábado 12 de diciembre de 2026, 10:24.
final _now = DateTime(2026, 12, 12, 10, 24);
const _phone = Size(412, 915);
const _wide = Size(1440, 1000);

const _types = [
  VitalTypeInfo(
    type: 'PRESION_SISTOLICA',
    label: 'Presión sistólica',
    unit: 'mmHg',
    technicalMin: 50,
    technicalMax: 300,
    referenceMin: 90,
    referenceMax: 140,
  ),
  VitalTypeInfo(
    type: 'PRESION_DIASTOLICA',
    label: 'Presión diastólica',
    unit: 'mmHg',
    technicalMin: 30,
    technicalMax: 200,
    referenceMin: 60,
    referenceMax: 90,
  ),
  VitalTypeInfo(
    type: 'FRECUENCIA_CARDIACA',
    label: 'Frecuencia cardiaca',
    unit: 'lpm',
    technicalMin: 20,
    technicalMax: 250,
    referenceMin: 50,
    referenceMax: 100,
  ),
  VitalTypeInfo(
    type: 'SATURACION_O2',
    label: 'Saturación de oxígeno',
    unit: '%',
    technicalMin: 50,
    technicalMax: 100,
    referenceMin: 94,
  ),
  VitalTypeInfo(
    type: 'PESO',
    label: 'Peso',
    unit: 'kg',
    technicalMin: 0.5,
    technicalMax: 400,
    decimals: 1,
  ),
];

VitalMeasurement _m(String type, double value, {bool out = false}) {
  final t = _types.firstWhere((t) => t.type == type);
  return VitalMeasurement(
    type: type,
    label: t.label,
    value: value,
    unit: t.unit,
    outOfReference: out,
  );
}

VitalSigns _take(
  String id,
  DateTime at,
  int sys,
  int dia, {
  String origin = 'NURSE',
  String author = 'QA Enfer',
  double? weight,
  String? note,
}) => VitalSigns(
  vitalId: id,
  organizationId: 'org',
  origin: origin,
  measuredAt: at,
  authorName: author,
  note: note,
  measurements: [
    _m('PRESION_SISTOLICA', sys.toDouble(), out: sys > 140),
    _m('PRESION_DIASTOLICA', dia.toDouble(), out: dia > 90),
    _m('FRECUENCIA_CARDIACA', 80),
    if (weight != null) _m('PESO', weight),
  ],
);

/// En orden cronológico, como llegan del servidor.
final _series = [
  _take('v1', DateTime(2026, 11, 3, 10, 20), 128, 82, weight: 68.9),
  _take('v2', DateTime(2026, 11, 10, 17, 5), 134, 86, origin: 'DOCTOR', author: 'QA Medico1'),
  _take('v3', DateTime(2026, 11, 17, 11, 30), 142, 90),
  _take('v4', DateTime(2026, 11, 24, 8, 10), 151, 94, origin: 'PATIENT', author: 'Ana'),
  _take('v5', DateTime(2026, 11, 27, 12, 46), 165, 98, weight: 68, note: 'En reposo'),
];

void _stub({VitalSigns? latest, List<VitalSigns>? series}) {
  when(() => _repo.latestVitals(any(), any())).thenAnswer((_) async => Success((latest, _types)));
  when(
    () => _repo.vitalsSeries(any(), any(), from: any(named: 'from')),
  ).thenAnswer((_) async => Success(series ?? const []));
}

Future<void> _pump(WidgetTester tester, {Size size = _phone, bool active = true}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildUiTheme(UiTheme.light),
      locale: const Locale('es'),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en'), Locale('es')],
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: VitalsSection(
            organizationId: 'org',
            patientId: 'p1',
            enrollmentActive: active,
            patientName: 'Ana Expediente',
            now: _now,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _input(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is UiField && w.label == label),
  matching: find.byType(EditableText),
);

void main() {
  setUpAll(() {
    registerFallbackValue(DateTime(2026));
    registerFallbackValue(<String, double>{});
  });

  setUp(() {
    _repo = _Repo();
    serviceLocator.registerSingleton<ClinicalRepository>(_repo);
    _stub(latest: _series.last, series: _series);
  });

  tearDown(() => serviceLocator.reset());

  group('pestaña Signos', () {
    testWidgets('última toma en rejilla, con lo alto en rojo y su leyenda', (tester) async {
      await _pump(tester);
      expect(find.text('Última toma'), findsOneWidget);
      expect(find.textContaining('nov a las 12:46 · Enfermería · QA Enfer'), findsOneWidget);
      expect(find.bySemanticsLabel('Presión arterial: 165/98 mmHg, alta'), findsOneWidget);
      expect(find.bySemanticsLabel('Pulso: 80 lpm'), findsWidgets);
      // La serie se elige con un solo control; la leyenda nombra los tres orígenes.
      expect(find.bySemanticsLabel('Gráfica: Presión arterial'), findsOneWidget);
      expect(find.text('Médico'), findsOneWidget);
      expect(find.text('Autorregistro'), findsOneWidget);
      expect(find.text('Referencia 90–140'), findsOneWidget);
    });

    testWidgets('tomas: la más reciente primero, lo fuera de rango marcado en el valor', (
      tester,
    ) async {
      await _pump(tester);
      await tester.ensureVisible(find.text('Tomas'));
      expect(find.text('27 nov · 12:46'), findsOneWidget);
      expect(find.text('TA 165/98 ↑'), findsOneWidget);
      expect(find.text('TA 134/86'), findsOneWidget);
      expect(find.text('«En reposo»'), findsOneWidget);
      expect(find.text('Autorregistro · Ana'), findsOneWidget);
      // En el teléfono caben cuatro; la quinta queda en «Ver todas».
      expect(find.text('3 nov · 10:20'), findsNothing);
      await _tap(tester, find.text('Ver todas'));
      expect(find.text('5 en el periodo'), findsOneWidget);
      expect(find.text('3 nov · 10:20'), findsOneWidget);
    });

    testWidgets('el periodo vuelve a pedir la serie desde esa fecha', (tester) async {
      await _pump(tester);
      await _tap(tester, find.text('90 días'));
      final from =
          verify(
                () => _repo.vitalsSeries('org', 'p1', from: captureAny(named: 'from')),
              ).captured.last
              as DateTime;
      expect(_now.difference(from).inDays, 90);
    });

    testWidgets('se elige qué graficar en una hoja', (tester) async {
      await _pump(tester);
      await _tap(tester, find.bySemanticsLabel('Gráfica: Presión arterial'));
      expect(find.text('Qué graficar'), findsOneWidget);
      await _tap(tester, find.descendant(of: find.byType(UiSheet), matching: find.text('Peso')));
      expect(find.bySemanticsLabel('Gráfica: Peso'), findsOneWidget);
    });

    testWidgets('periodo sin tomas: lo dice y ofrece ampliarlo', (tester) async {
      _stub(latest: _series.last, series: const []);
      await _pump(tester);
      expect(find.text('Sin tomas en los últimos 30 días'), findsOneWidget);
      await _tap(tester, find.text('Ver el último año'));
      final from =
          verify(
                () => _repo.vitalsSeries('org', 'p1', from: captureAny(named: 'from')),
              ).captured.last
              as DateTime;
      expect(_now.difference(from).inDays, 365);
    });

    testWidgets('sin ninguna toma: invita a registrar la primera', (tester) async {
      _stub();
      await _pump(tester);
      expect(find.text('Aún no hay signos registrados'), findsOneWidget);
      expect(find.textContaining('la primera toma de Ana'), findsOneWidget);
      expect(find.text('Registrar signos'), findsOneWidget);
    });

    testWidgets('ventana ancha: tomas en una columna a la derecha', (tester) async {
      await _pump(tester, size: _wide);
      final grid = tester.getTopLeft(find.text('Última toma'));
      final takes = tester.getTopLeft(find.text('Tomas'));
      expect(takes.dx, greaterThan(grid.dx + 300));
      expect(find.text('3 nov · 10:20'), findsOneWidget);
    });
  });

  group('registrar toma', () {
    Future<void> openSheet(WidgetTester tester) async {
      _stub();
      await _pump(tester);
      await _tap(tester, find.text('Registrar signos'));
      expect(find.text('Registrar signos vitales'), findsOneWidget);
      expect(find.text('Ana Expediente'), findsOneWidget);
    }

    testWidgets('cada campo dice su referencia; lo alto avisa en ámbar sin bloquear', (
      tester,
    ) async {
      when(
        () => _repo.recordVitals(
          any(),
          any(),
          values: any(named: 'values'),
          measuredAt: any(named: 'measuredAt'),
          idempotencyKey: any(named: 'idempotencyKey'),
          note: any(named: 'note'),
        ),
      ).thenAnswer((_) async => Success(_series.last));
      await openSheet(tester);
      expect(find.text('Ref. 50–100'), findsOneWidget);
      expect(find.text('Ref. 94 o más'), findsOneWidget);
      await tester.enterText(_input('Sistólica'), '165');
      await tester.enterText(_input('Diastólica'), '98');
      await tester.enterText(_input('Pulso'), '88');
      await tester.pump();
      expect(find.text('Alta · ref. 90–140'), findsOneWidget);
      expect(find.text('Alta · ref. 60–90'), findsOneWidget);
      await _tap(tester, find.text('Guardar toma'));
      final values =
          verify(
                () => _repo.recordVitals(
                  'org',
                  'p1',
                  values: captureAny(named: 'values'),
                  measuredAt: any(named: 'measuredAt'),
                  idempotencyKey: any(named: 'idempotencyKey'),
                  note: any(named: 'note'),
                ),
              ).captured.single
              as Map<String, double>;
      expect(values, {
        'PRESION_SISTOLICA': 165,
        'PRESION_DIASTOLICA': 98,
        'FRECUENCIA_CARDIACA': 88,
      });
      // El aviso al guardar dice qué quedó fuera de referencia.
      expect(find.text('Toma registrada'), findsOneWidget);
      expect(find.text('Presión arterial (165/98) fuera de referencia'), findsOneWidget);
    });

    testWidgets('fuera del rango posible es un error y no guarda', (tester) async {
      await openSheet(tester);
      await tester.enterText(_input('Pulso'), '400');
      await tester.pump();
      expect(find.text('Entre 20 y 250'), findsOneWidget);
      await _tap(tester, find.text('Guardar toma'));
      expect(find.text('Revisa los valores marcados.'), findsOneWidget);
      verifyNever(
        () => _repo.recordVitals(
          any(),
          any(),
          values: any(named: 'values'),
          measuredAt: any(named: 'measuredAt'),
          idempotencyKey: any(named: 'idempotencyKey'),
          note: any(named: 'note'),
        ),
      );
    });

    testWidgets('la presión va completa y vacío no se guarda', (tester) async {
      await openSheet(tester);
      await _tap(tester, find.text('Guardar toma'));
      expect(find.text('Registra al menos una medición.'), findsOneWidget);
      await tester.enterText(_input('Sistólica'), '120');
      await tester.pump();
      await _tap(tester, find.text('Guardar toma'));
      expect(find.text('Escribe la sistólica y la diastólica.'), findsOneWidget);
      expect(find.text('La presión lleva sistólica y diastólica juntas.'), findsOneWidget);
    });

    testWidgets('dentro de referencia: aviso de éxito normal', (tester) async {
      final ok = _take('v9', _now, 120, 80);
      when(
        () => _repo.recordVitals(
          any(),
          any(),
          values: any(named: 'values'),
          measuredAt: any(named: 'measuredAt'),
          idempotencyKey: any(named: 'idempotencyKey'),
          note: any(named: 'note'),
        ),
      ).thenAnswer((_) async => Success(ok));
      await openSheet(tester);
      await tester.enterText(_input('Sistólica'), '120');
      await tester.enterText(_input('Diastólica'), '80');
      await tester.pump();
      expect(find.textContaining('Alta'), findsNothing);
      await _tap(tester, find.text('Guardar toma'));
      expect(find.text('Toma registrada'), findsOneWidget);
      expect(find.textContaining('fuera de referencia'), findsNothing);
    });
  });
}
