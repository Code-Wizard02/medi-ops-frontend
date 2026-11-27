import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/features/payments/domain/payments_models.dart';
import 'package:medi_ops_frontend/features/payments/presentation/components/payment_widgets.dart';

import '../../ui/design_system/helpers.dart';

void main() {
  group('Formateo de dinero y utilidades (Épica 11)', () {
    test('formatMoneyMinor convierte unidades menores enteras sin drift', () {
      expect(formatMoneyMinor(50000), r'$500.00 MXN');
      expect(formatMoneyMinor(125050, 'MXN'), r'$1,250.50 MXN');
      expect(formatMoneyMinor(0, 'MXN'), r'$0.00 MXN');
      expect(formatMoneyMinor(99, 'usd'), r'$0.99 USD');
      expect(formatMoneyMinor(-5000, 'MXN'), r'-$50.00 MXN');
      expect(formatMoneyMinor(100, ''), r'$1.00 MXN');
    });

    test('parseMajorToMinor convierte entradas válidas y rechaza inválidas', () {
      expect(parseMajorToMinor('500'), 50000);
      expect(parseMajorToMinor('250.5'), 25050);
      expect(parseMajorToMinor('250.50'), 25050);
      expect(parseMajorToMinor('1,200.05'), 120005);
      expect(parseMajorToMinor('0'), isNull);
      expect(parseMajorToMinor('0.00'), isNull);
      expect(parseMajorToMinor('-10'), isNull);
      expect(parseMajorToMinor('12.345'), isNull);
      expect(parseMajorToMinor('abc'), isNull);
    });

    test('hasAnyPaymentCapability exige capacidades explícitas (D-03/D-07)', () {
      expect(hasAnyPaymentCapability(['payments.read']), isTrue);
      expect(hasAnyPaymentCapability(['payments.settings.manage']), isTrue);
      expect(hasAnyPaymentCapability(['payments.refund']), isTrue);
      expect(
        hasAnyPaymentCapability(['org.admin', 'dashboard.read', 'patients.read']),
        isFalse,
      );
      expect(hasAnyPaymentCapability(const []), isFalse);
    });

    test('detecta y construye ruta interna para mock checkout', () {
      const url =
          'https://dev.example.com/#/pagos/mock-checkout?paymentId=pay-123';
      expect(isMockCheckoutUrl(url), isTrue);
      expect(isMockCheckoutUrl('https://checkout.stripe.com/c/pay/cs_1'), isFalse);

      final loc = buildMockCheckoutLocation(
        url,
        fallbackPaymentId: 'pay-fallback',
        appointmentId: 'appt-9',
        patientId: 'pat-7',
      );
      final parsed = Uri.parse(loc);
      expect(parsed.path, '/pagos/mock-checkout');
      expect(parsed.queryParameters['paymentId'], 'pay-123');
      expect(parsed.queryParameters['appointmentId'], 'appt-9');
      expect(parsed.queryParameters['patientId'], 'pat-7');
    });
  });

  group('Modelos de pagos (HU-054..HU-061)', () {
    test('PaymentSettings y PaymentOnboardingResult parsean correctamente', () {
      final s = PaymentSettings.fromJson({
        'organizationId': 'org-1',
        'provider': 'stripe',
        'providerAccountId': 'acct_123',
        'chargesEnabled': true,
        'detailsSubmitted': true,
        'status': 'ACTIVE',
        'updatedAt': '2026-11-20T12:00:00Z',
      });
      expect(s.isActive, isTrue);
      expect(s.isConfigured, isTrue);
      expect(s.providerAccountId, 'acct_123');
      expect(s.updatedAt, isNotNull);

      final notCfg = PaymentSettings.fromJson({
        'organizationId': 'org-2',
        'provider': 'mock',
        'chargesEnabled': false,
        'detailsSubmitted': false,
        'status': 'NOT_CONFIGURED',
      });
      expect(notCfg.isActive, isFalse);
      expect(notCfg.isConfigured, isFalse);

      final onboarding = PaymentOnboardingResult.fromJson({
        'providerAccountId': 'acct_456',
        'onboardingUrl': 'https://connect.stripe.com/setup/s/123',
        'chargesEnabled': false,
      });
      expect(onboarding.providerAccountId, 'acct_456');
      expect(onboarding.onboardingUrl, contains('connect.stripe.com'));
      expect(onboarding.chargesEnabled, isFalse);
    });

    test('PaymentView, PaymentCheckoutResult y PaymentDetail parsean bien', () {
      final checkout = PaymentCheckoutResult.fromJson({
        'payment': {
          'paymentId': 'pay-1',
          'organizationId': 'org-1',
          'appointmentId': 'appt-1',
          'patientId': 'pat-1',
          'payerUserId': 'usr-1',
          'provider': 'stripe',
          'amountMinor': 75000,
          'currency': 'MXN',
          'status': 'PENDING',
          'checkoutUrl': 'https://checkout.stripe.com/c/pay/cs_test',
          'createdAt': '2026-11-20T12:00:00Z',
          'updatedAt': '2026-11-20T12:00:00Z',
          'refundedAmountMinor': 0,
        },
        'checkoutUrl': 'https://checkout.stripe.com/c/pay/cs_test',
        'expiresAt': '2026-11-20T12:30:00Z',
      });
      expect(checkout.payment.formattedAmount, r'$750.00 MXN');
      expect(checkout.payment.isPending, isTrue);
      expect(checkout.payment.canRefund, isFalse);
      expect(checkout.expiresAt, isNotNull);

      final detail = PaymentDetail.fromJson({
        'payment': {
          'paymentId': 'pay-1',
          'organizationId': 'org-1',
          'appointmentId': 'appt-1',
          'patientId': 'pat-1',
          'payerUserId': 'usr-1',
          'provider': 'stripe',
          'amountMinor': 75000,
          'currency': 'MXN',
          'status': 'SUCCEEDED',
          'confirmedAt': '2026-11-20T12:05:00Z',
          'refundedAmountMinor': 25000,
        },
        'events': [
          {
            'eventId': 'evt-1',
            'type': 'PAYMENT_SUCCEEDED',
            'occurredAt': '2026-11-20T12:05:00Z',
            'detail': 'Webhook stripe confirmado',
          },
        ],
        'refunds': [
          {
            'refundId': 'ref-1',
            'paymentId': 'pay-1',
            'amountMinor': 25000,
            'currency': 'MXN',
            'status': 'PENDING',
            'reason': 'Ajuste parcial autorizado',
            'createdAt': '2026-11-20T13:00:00Z',
          },
        ],
      });

      expect(detail.payment.canRefund, isTrue);
      expect(detail.payment.refundableMinor, 50000);
      expect(detail.events.single.type, 'PAYMENT_SUCCEEDED');
      expect(
        paymentEventLabel(detail.events.single.type),
        'Pago confirmado por proveedor',
      );
      expect(detail.refunds.single.formattedAmount, r'$250.00 MXN');
    });

    test('PaymentsPageResult, RefundResult, ReconciliationView y ReconcileResult', () {
      final page = PaymentsPageResult.fromJson({
        'payments': [
          {
            'paymentId': 'pay-1',
            'organizationId': 'org-1',
            'appointmentId': 'appt-1',
            'patientId': 'pat-1',
            'payerUserId': 'usr-1',
            'provider': 'mock',
            'amountMinor': 50000,
            'currency': 'MXN',
            'status': 'SUCCEEDED',
          },
        ],
        'nextToken': 'tok-2',
      });
      expect(page.payments.length, 1);
      expect(page.nextToken, 'tok-2');

      final refundRes = RefundResult.fromJson({
        'refund': {
          'refundId': 'ref-2',
          'paymentId': 'pay-1',
          'amountMinor': 50000,
          'currency': 'MXN',
          'status': 'PENDING',
          'reason': 'Cancelación clínica',
        },
        'payment': {
          'paymentId': 'pay-1',
          'organizationId': 'org-1',
          'appointmentId': 'appt-1',
          'patientId': 'pat-1',
          'payerUserId': 'usr-1',
          'provider': 'mock',
          'amountMinor': 50000,
          'currency': 'MXN',
          'status': 'SUCCEEDED',
        },
      });
      expect(refundRes.payment.status, 'SUCCEEDED');
      expect(refundRes.refund.status, 'PENDING');

      final rec = ReconciliationView.fromJson({
        'pendingPayments': [
          {
            'paymentId': 'pay-2',
            'organizationId': 'org-1',
            'appointmentId': 'appt-2',
            'patientId': 'pat-2',
            'payerUserId': 'usr-2',
            'provider': 'stripe',
            'amountMinor': 40000,
            'currency': 'MXN',
            'status': 'PENDING',
          },
        ],
        'pendingWebhooks': [
          {
            'provider': 'stripe',
            'providerEventId': 'evt_stripe_1',
            'status': 'PENDING',
            'receivedAt': '2026-11-20T12:10:00Z',
          },
        ],
        'mismatchedAppointments': [
          {
            'paymentId': 'pay-3',
            'appointmentId': 'appt-3',
            'paymentStatus': 'SUCCEEDED',
            'appointmentStatus': 'PENDING_PAYMENT',
          },
        ],
      });
      expect(rec.totalItems, 3);
      expect(rec.mismatchedAppointments.single.appointmentId, 'appt-3');

      final recAction = ReconcileResult.fromJson({
        'payment': {
          'paymentId': 'pay-3',
          'organizationId': 'org-1',
          'appointmentId': 'appt-3',
          'patientId': 'pat-3',
          'payerUserId': 'usr-3',
          'provider': 'stripe',
          'amountMinor': 40000,
          'currency': 'MXN',
          'status': 'SUCCEEDED',
        },
        'appointmentStatus': 'CONFIRMED',
        'actionTaken': 'APPOINTMENT_CONFIRMED',
      });
      expect(
        reconcileActionLabel(recAction.actionTaken),
        'Cita confirmada tras conciliación',
      );
    });
  });

  group('Widgets de pagos', () {
    testWidgets('PaymentSummaryTile muestra monto, estado y reembolso', (
      tester,
    ) async {
      var tapped = false;
      final payment = PaymentView.fromJson({
        'paymentId': 'pay-99',
        'organizationId': 'org-1',
        'appointmentId': 'appt-99',
        'patientId': 'pat-1',
        'payerUserId': 'usr-1',
        'provider': 'stripe',
        'amountMinor': 50000,
        'currency': 'MXN',
        'status': 'SUCCEEDED',
        'confirmedAt': '2026-11-20T12:00:00Z',
        'refundedAmountMinor': 10000,
      });

      await pumpUi(
        tester,
        PaymentSummaryTile(
          payment: payment,
          onTap: () => tapped = true,
        ),
      );

      expect(find.text(r'$500.00 MXN'), findsOneWidget);
      expect(find.text('Confirmado'), findsOneWidget);
      expect(find.textContaining('Cita appt-99'), findsOneWidget);
      expect(find.textContaining(r'Reembolsado: $100.00 MXN'), findsOneWidget);

      await tester.tap(find.text(r'$500.00 MXN'));
      expect(tapped, isTrue);
    });
  });
}
