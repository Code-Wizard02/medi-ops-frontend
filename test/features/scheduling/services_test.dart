import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/errors/failure.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/payments/domain/payments_models.dart';
import 'package:medi_ops_frontend/features/payments/infrastructure/payments_repository.dart';
import 'package:medi_ops_frontend/features/scheduling/domain/scheduling_models.dart';
import 'package:medi_ops_frontend/features/scheduling/infrastructure/scheduling_repository.dart';
import 'package:medi_ops_frontend/features/scheduling/presentation/components/service_sheet.dart';
import 'package:medi_ops_frontend/features/scheduling/presentation/pages/services_page.dart';
import 'package:mocktail/mocktail.dart';

import '../../ui/design_system/helpers.dart';

class _Repo extends Mock implements SchedulingRepository {}

class _Payments extends Mock implements PaymentsRepository {}

class _Fail extends Failure {
  const _Fail(super.message);
}

late _Repo _repo;
late _Payments _payments;

const _services = [
  Service(serviceId: 's1', name: 'Consulta presencial', durationMin: 30),
  Service(
    serviceId: 's2',
    name: 'Primera consulta',
    durationMin: 60,
    modalities: ['PRESENCIAL', 'VIDEOCONSULTA'],
    requiresPayment: true,
    price: '800.00',
  ),
  Service(serviceId: 's3', name: 'Certificado médico', durationMin: 15, active: false),
];

SchedulingCatalog _catalog({List<Service> services = _services, String policy = 'AUTOMATICA'}) =>
    SchedulingCatalog(
      organizationId: 'org',
      organizationName: 'Clínica E3',
      timezone: 'America/Mexico_City',
      confirmation: policy,
      services: services,
      doctors: const [],
    );

PaymentSettings _settings(String status, {bool charges = false}) => PaymentSettings(
  organizationId: 'org',
  provider: 'stripe',
  providerAccountId: 'acct_1',
  chargesEnabled: charges,
  detailsSubmitted: charges,
  status: status,
);

Future<void> _pump(WidgetTester tester, {bool payments = true, Size? size}) async {
  await pumpUi(
    tester,
    ServicesPage(organizationId: 'org', canSeePayments: payments),
    center: false,
    size: size ?? const Size(412, 1400),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => registerFallbackValue(<String>[]));

  setUp(() {
    _repo = _Repo();
    _payments = _Payments();
    serviceLocator
      ..registerSingleton<SchedulingRepository>(_repo)
      ..registerSingleton<PaymentsRepository>(_payments);
    when(() => _repo.catalog(any())).thenAnswer((_) async => Success(_catalog()));
    when(
      () => _payments.getPaymentSettings(any()),
    ).thenAnswer((_) async => Success(_settings('ACTIVE', charges: true)));
  });

  tearDown(() => serviceLocator.reset());

  test('duración, precio y resumen en palabras', () {
    expect(serviceDuration(15), '15 min');
    expect(serviceDuration(60), '1 h');
    expect(serviceDuration(90), '1 h 30 min');
    expect(servicePrice('800.00'), r'$800');
    expect(servicePrice('450.50'), r'$450.50');
    expect(serviceSummary(_services[1]), '1 h · Presencial o Videoconsulta');
  });

  testWidgets('lista: duración, modalidad, lo que se cobra y lo que no se ofrece', (tester) async {
    await _pump(tester);
    expect(find.text('Servicios · 3'), findsOneWidget);
    expect(find.text('30 min · Presencial'), findsOneWidget);
    expect(find.text(r'Se cobra · $800'), findsOneWidget);
    expect(find.text('No se ofrece'), findsOneWidget);
    expect(find.text('Nuevo servicio'), findsOneWidget);
    // La cuenta cobra: no hay aviso.
    expect(find.text('Aún no cobras en línea'), findsNothing);
  });

  testWidgets('avisa si un servicio cobra y la cuenta no está lista', (tester) async {
    when(
      () => _payments.getPaymentSettings(any()),
    ).thenAnswer((_) async => Success(_settings('PENDING')));
    await _pump(tester);
    expect(find.text('Aún no cobras en línea'), findsOneWidget);
    expect(find.textContaining('«Primera consulta»'), findsOneWidget);
    expect(find.text('Conectar cobros'), findsOneWidget);
  });

  testWidgets('sin permisos de pagos no consulta la cuenta ni avisa', (tester) async {
    await _pump(tester, payments: false);
    verifyNever(() => _payments.getPaymentSettings(any()));
    expect(find.text('Aún no cobras en línea'), findsNothing);
  });

  testWidgets('sin servicios explica y ofrece agregar el primero', (tester) async {
    when(() => _repo.catalog(any())).thenAnswer((_) async => Success(_catalog(services: [])));
    await _pump(tester);
    expect(find.text('Aún no tienes servicios'), findsOneWidget);
    expect(find.text('Agregar el primero'), findsOneWidget);
    expect(find.text('Nuevo servicio'), findsNothing);
  });

  testWidgets('la confirmación se guarda con «Guardar», no al tocar', (tester) async {
    when(() => _repo.setPolicy(any(), any())).thenAnswer((_) async => const Success(null));
    await _pump(tester);
    expect(find.text('Sin cambios'), findsOneWidget);
    await _tap(tester, find.text('Las confirma el equipo'));
    verifyNever(() => _repo.setPolicy(any(), any()));
    expect(find.text('Sin cambios'), findsNothing);
    await _tap(tester, find.text('Guardar'));
    verify(() => _repo.setPolicy('org', 'MANUAL')).called(1);
    expect(find.text('Las citas nuevas esperarán a que el equipo las confirme'), findsOneWidget);
    expect(find.text('Sin cambios'), findsOneWidget);
  });

  group('hoja del servicio', () {
    void stubSave({String? error}) =>
        when(
          () => _repo.saveService(
            any(),
            serviceId: any(named: 'serviceId'),
            name: any(named: 'name'),
            durationMin: any(named: 'durationMin'),
            modalities: any(named: 'modalities'),
            active: any(named: 'active'),
            requiresPayment: any(named: 'requiresPayment'),
            price: any(named: 'price'),
          ),
        ).thenAnswer(
          (_) async => error == null ? Success(_services.first) : FailureResult(_Fail(error)),
        );

    testWidgets('nuevo: valida nombre y precio, y guarda lo elegido', (tester) async {
      stubSave();
      await _pump(tester);
      await _tap(tester, find.text('Nuevo servicio'));
      expect(find.text('El paciente lo elige al pedir cita.'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'PC');
      await _tap(tester, find.bySemanticsLabel('Cobrar al agendar').last);
      await _tap(tester, find.text('Guardar servicio'));
      expect(find.text('Escribe un nombre de al menos 3 letras.'), findsOneWidget);
      expect(find.text('Escribe el precio, por ejemplo 500.'), findsOneWidget);
      expect(find.text('Revisa los campos marcados'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '  Primera   consulta ');
      await tester.enterText(find.byType(TextField).last, '800');
      await tester.pump();
      await _tap(tester, find.bySemanticsLabel('Cinco minutos más'));
      await _tap(tester, find.bySemanticsLabel(RegExp('^Videoconsulta')));
      await _tap(tester, find.text('Guardar servicio'));

      verify(
        () => _repo.saveService(
          'org',
          serviceId: null,
          name: 'Primera consulta',
          durationMin: 35,
          modalities: ['PRESENCIAL', 'VIDEOCONSULTA'],
          active: true,
          requiresPayment: true,
          price: '800.00',
        ),
      ).called(1);
      expect(find.text('Agregaste «Primera consulta»'), findsOneWidget);
    });

    testWidgets('pide al menos una modalidad', (tester) async {
      stubSave();
      await _pump(tester);
      await _tap(tester, find.text('Nuevo servicio'));
      await tester.enterText(find.byType(TextField).first, 'Consulta');
      await _tap(tester, find.bySemanticsLabel(RegExp('^Presencial')));
      await _tap(tester, find.text('Guardar servicio'));
      expect(find.text('Elige al menos una.'), findsOneWidget);
    });

    testWidgets('cobrar sin cuenta lista lo advierte en la hoja', (tester) async {
      when(
        () => _payments.getPaymentSettings(any()),
      ).thenAnswer((_) async => Success(_settings('NOT_CONFIGURED')));
      when(
        () => _repo.catalog(any()),
      ).thenAnswer((_) async => Success(_catalog(services: [_services.first])));
      await _pump(tester);
      await _tap(tester, find.text('Nuevo servicio'));
      expect(find.text('Aún no cobras en línea'), findsNothing);
      await _tap(tester, find.bySemanticsLabel('Cobrar al agendar').last);
      expect(find.text('Aún no cobras en línea'), findsOneWidget);
    });

    testWidgets('editar: «Guardar cambios» sólo con cambios; apagarlo lo dice', (tester) async {
      stubSave();
      await _pump(tester);
      await _tap(tester, find.text('Consulta presencial'));
      expect(find.text('Editar servicio'), findsOneWidget);
      expect(find.text('Sin cambios'), findsWidgets);
      await _tap(tester, find.bySemanticsLabel('Se ofrece al agendar').last);
      await _tap(tester, find.text('Guardar cambios'));
      verify(
        () => _repo.saveService(
          'org',
          serviceId: 's1',
          name: 'Consulta presencial',
          durationMin: 30,
          modalities: ['PRESENCIAL'],
          active: false,
          requiresPayment: false,
          price: null,
        ),
      ).called(1);
      expect(find.text('«Consulta presencial» ya no se ofrece'), findsOneWidget);
    });

    testWidgets('si el servidor rechaza, la hoja sigue abierta con el motivo', (tester) async {
      stubSave(error: 'La duración va de 5 a 240 minutos, en múltiplos de 5.');
      await _pump(tester);
      await _tap(tester, find.text('Nuevo servicio'));
      await tester.enterText(find.byType(TextField).first, 'Consulta');
      await _tap(tester, find.text('Guardar servicio'));
      expect(find.text('No se guardó el servicio'), findsOneWidget);
      expect(find.text('La duración va de 5 a 240 minutos, en múltiplos de 5.'), findsOneWidget);
    });
  });
}
