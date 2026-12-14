import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/app/di/service_locator.dart';
import 'package:medi_ops_frontend/core/errors/failure.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/payments/domain/payments_models.dart';
import 'package:medi_ops_frontend/features/payments/infrastructure/payments_repository.dart';
import 'package:medi_ops_frontend/features/payments/presentation/components/payment_settings_view.dart';
import 'package:medi_ops_frontend/features/scheduling/domain/scheduling_models.dart';
import 'package:medi_ops_frontend/features/scheduling/infrastructure/scheduling_repository.dart';
import 'package:mocktail/mocktail.dart';

import '../../ui/design_system/helpers.dart';

class _Payments extends Mock implements PaymentsRepository {}

class _Scheduling extends Mock implements SchedulingRepository {}

class _Fail extends Failure {
  const _Fail(super.message);
}

late _Payments _payments;
late _Scheduling _scheduling;
final _now = DateTime(2026, 12, 14, 12);

PaymentSettings _settings(String status, {bool charges = false, bool details = false}) =>
    PaymentSettings(
      organizationId: 'org',
      provider: 'stripe',
      providerAccountId: status == 'NOT_CONFIGURED' ? null : 'acct_1QxR7m',
      chargesEnabled: charges,
      detailsSubmitted: details,
      status: status,
      updatedAt: DateTime(2026, 12, 14, 8, 30),
    );

SchedulingCatalog _catalog(List<Service> services) => SchedulingCatalog(
  organizationId: 'org',
  organizationName: 'Clínica',
  timezone: 'America/Mexico_City',
  confirmation: 'AUTOMATICA',
  services: services,
  doctors: const [],
);

const _charged = Service(
  serviceId: 's2',
  name: 'Primera consulta',
  durationMin: 60,
  requiresPayment: true,
  price: '800.00',
);

Future<void> _pump(
  WidgetTester tester, {
  bool manage = true,
  Size size = const Size(412, 1400),
}) async {
  await pumpUi(
    tester,
    SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: PaymentSettingsView(org: 'org', canManage: manage, now: _now),
    ),
    center: false,
    size: size,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    _payments = _Payments();
    _scheduling = _Scheduling();
    serviceLocator
      ..registerSingleton<PaymentsRepository>(_payments)
      ..registerSingleton<SchedulingRepository>(_scheduling);
    when(() => _scheduling.catalog(any())).thenAnswer(
      (_) async => Success(
        _catalog(const [Service(serviceId: 's1', name: 'Consulta', durationMin: 30), _charged]),
      ),
    );
  });

  tearDown(() => serviceLocator.reset());

  test('fecha de revisión en palabras', () {
    expect(paymentCheckedAt(DateTime(2026, 12, 14, 8, 30), _now), 'Hoy a las 08:30');
    expect(paymentCheckedAt(DateTime(2026, 12, 13, 18, 5), _now), 'Ayer a las 18:05');
    expect(paymentCheckedAt(DateTime(2026, 11, 27, 8, 30), _now), '27 nov 2026, 08:30');
  });

  testWidgets('activa: el estado en una frase, los datos en español y qué se cobra', (
    tester,
  ) async {
    when(
      () => _payments.getPaymentSettings(any()),
    ).thenAnswer((_) async => Success(_settings('ACTIVE', charges: true, details: true)));
    await _pump(tester);
    expect(find.text('Puedes cobrar en línea'), findsOneWidget);
    expect(find.text('Abrir Stripe'), findsOneWidget);
    expect(find.text('Actualizar estado'), findsOneWidget);
    expect(find.text('Stripe'), findsOneWidget);
    expect(find.text('Enviados'), findsOneWidget);
    expect(find.text('Habilitados'), findsOneWidget);
    expect(find.text('Hoy a las 08:30'), findsOneWidget);
    expect(find.text('Primera consulta'), findsOneWidget);
    expect(find.text(r'$800'), findsOneWidget);
    expect(find.text('Consulta'), findsNothing);
    expect(find.textContaining('HU-061'), findsNothing);
    expect(find.textContaining('CFDI'), findsOneWidget);
  });

  testWidgets('registro sin terminar: «Continuar en Stripe»', (tester) async {
    when(
      () => _payments.getPaymentSettings(any()),
    ).thenAnswer((_) async => Success(_settings('PENDING')));
    await _pump(tester);
    expect(find.text('Falta terminar el registro'), findsOneWidget);
    expect(find.text('Continuar en Stripe'), findsOneWidget);
    expect(find.text('Faltan datos'), findsOneWidget);
    expect(find.text('Aún no'), findsOneWidget);
    expect(
      find.text('Hasta que puedas cobrar, estas citas quedan pendientes de pago.'),
      findsOneWidget,
    );
  });

  testWidgets('sin cuenta: sólo «Conectar con Stripe», sin datos de cuenta', (tester) async {
    when(
      () => _payments.getPaymentSettings(any()),
    ).thenAnswer((_) async => Success(_settings('NOT_CONFIGURED')));
    await _pump(tester);
    expect(find.text('Aún no cobras en línea'), findsOneWidget);
    expect(find.text('Conectar con Stripe'), findsOneWidget);
    expect(find.text('Actualizar estado'), findsNothing);
    expect(find.text('La cuenta'), findsNothing);
  });

  testWidgets('quien sólo consulta no ve acciones', (tester) async {
    when(
      () => _payments.getPaymentSettings(any()),
    ).thenAnswer((_) async => Success(_settings('PENDING')));
    await _pump(tester, manage: false);
    expect(find.text('Continuar en Stripe'), findsNothing);
    expect(find.text('Actualizar estado'), findsNothing);
  });

  testWidgets('«Actualizar estado» pregunta a Stripe y lo dice', (tester) async {
    when(
      () => _payments.getPaymentSettings(any()),
    ).thenAnswer((_) async => Success(_settings('PENDING')));
    when(
      () => _payments.refreshPaymentSettings(any()),
    ).thenAnswer((_) async => Success(_settings('ACTIVE', charges: true, details: true)));
    await _pump(tester);
    await tester.tap(find.text('Actualizar estado'));
    await tester.pumpAndSettle();
    expect(find.text('Puedes cobrar en línea'), findsWidgets);
    expect(find.text('Revisamos el estado con Stripe.'), findsOneWidget);
  });

  testWidgets('ningún servicio cobra: lo explica', (tester) async {
    when(
      () => _payments.getPaymentSettings(any()),
    ).thenAnswer((_) async => Success(_settings('ACTIVE', charges: true, details: true)));
    when(() => _scheduling.catalog(any())).thenAnswer(
      (_) async =>
          Success(_catalog(const [Service(serviceId: 's1', name: 'Consulta', durationMin: 30)])),
    );
    await _pump(tester);
    expect(find.textContaining('Ningún servicio se cobra al agendar'), findsOneWidget);
  });

  testWidgets('si no se puede leer, lo dice con «Reintentar»', (tester) async {
    when(
      () => _payments.getPaymentSettings(any()),
    ).thenAnswer((_) async => const FailureResult(_Fail('Sin conexión')));
    await _pump(tester);
    expect(find.text('No pudimos leer tu cuenta de cobros'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });

  testWidgets('en ventana ancha va en dos columnas', (tester) async {
    when(
      () => _payments.getPaymentSettings(any()),
    ).thenAnswer((_) async => Success(_settings('ACTIVE', charges: true, details: true)));
    await _pump(tester, size: const Size(1440, 1000));
    final status = tester.getTopLeft(find.text('Puedes cobrar en línea'));
    final services = tester.getTopLeft(find.text('Qué se cobra al agendar'));
    expect(services.dx, greaterThan(status.dx + 300));
  });
}
