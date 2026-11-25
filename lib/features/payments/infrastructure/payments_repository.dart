import 'package:dio/dio.dart';

import '../../../core/errors/dio_exception_extension.dart';
import '../../../core/result/app_result.dart';
import '../domain/payments_models.dart';

/// Acceso a la API de pagos electrónicos (Épica 11, HU-054..HU-061, AP-108..AP-120).
///
/// Las rutas organizacionales pasan `organizationId` en el path y el servidor vuelve a
/// validar membresía vigente y capacidades (`payments.read`, `payments.settings.manage`,
/// `payments.refund`, `appointments.manage`, D-07). Las escrituras de cobro y reembolso
/// envían `Idempotency-Key` (D-18).
class PaymentsRepository {
  PaymentsRepository(this._dio);

  final Dio _dio;

  Future<AppResult<T>> _call<T>(Future<T> Function() run) async {
    try {
      return Success(await run());
    } on DioException catch (e) {
      final data = e.response?.data;
      final code = data is Map<String, dynamic>
          ? data['code'] as String?
          : null;
      return FailureResult(
        PaymentsFailure(
          e.userFriendlyMessage ?? 'No se pudo completar la operación.',
          code: code,
        ),
      );
    } catch (_) {
      return const FailureResult(
        PaymentsFailure('Respuesta inesperada del servidor.'),
      );
    }
  }

  String _org(String org) => '/organizations/$org';

  String _subject(String? patientId) =>
      patientId == null ? '/users/me/patient' : '/users/me/represented/$patientId';

  // ── Configuración de cobros de la organización (AP-108, HU-054, HU-061) ──

  Future<AppResult<PaymentSettings>> getPaymentSettings(String org) =>
      _call(() async {
        final r = await _dio.get('${_org(org)}/payment-settings');
        final data = r.data as Map<String, dynamic>;
        return PaymentSettings.fromJson(
          (data['settings'] as Map<String, dynamic>?) ?? data,
        );
      });

  Future<AppResult<PaymentOnboardingResult>> startOnboarding(
    String org, {
    String? returnUrl,
    String? refreshUrl,
  }) => _call(() async {
    final r = await _dio.post(
      '${_org(org)}/payment-settings/onboarding',
      data: {
        'returnUrl': ?returnUrl,
        'refreshUrl': ?refreshUrl,
      },
    );
    return PaymentOnboardingResult.fromJson(r.data as Map<String, dynamic>);
  });

  Future<AppResult<PaymentSettings>> refreshPaymentSettings(String org) =>
      _call(() async {
        final r = await _dio.post('${_org(org)}/payment-settings/refresh');
        final data = r.data as Map<String, dynamic>;
        return PaymentSettings.fromJson(
          (data['settings'] as Map<String, dynamic>?) ?? data,
        );
      });

  // ── Inicio de cobro para citas con pago pendiente (AP-108..110, HU-055, HU-056) ──

  Future<AppResult<PaymentCheckoutResult>> createSubjectAppointmentPayment(
    String appointmentId, {
    String? patientId,
    required String idempotencyKey,
    String? successUrl,
    String? cancelUrl,
  }) => _call(() async {
    final r = await _dio.post(
      '${_subject(patientId)}/appointments/$appointmentId/payments',
      data: {
        'successUrl': ?successUrl,
        'cancelUrl': ?cancelUrl,
      },
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    return PaymentCheckoutResult.fromJson(r.data as Map<String, dynamic>);
  });

  Future<AppResult<PaymentCheckoutResult>> createOrgAppointmentPayment(
    String org,
    String appointmentId, {
    required String idempotencyKey,
    String? successUrl,
    String? cancelUrl,
  }) => _call(() async {
    final r = await _dio.post(
      '${_org(org)}/appointments/$appointmentId/payments',
      data: {
        'successUrl': ?successUrl,
        'cancelUrl': ?cancelUrl,
      },
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    return PaymentCheckoutResult.fromJson(r.data as Map<String, dynamic>);
  });

  // ── Pagos por cita (AP-112) ──

  Future<AppResult<List<PaymentView>>> subjectAppointmentPayments(
    String appointmentId, {
    String? patientId,
  }) => _call(() async {
    final r = await _dio.get(
      '${_subject(patientId)}/appointments/$appointmentId/payments',
    );
    final data = r.data as Map<String, dynamic>;
    return [
      for (final p in (data['payments'] as List<dynamic>? ?? const []))
        PaymentView.fromJson(p as Map<String, dynamic>),
    ];
  });

  Future<AppResult<List<PaymentView>>> orgAppointmentPayments(
    String org,
    String appointmentId,
  ) => _call(() async {
    final r = await _dio.get(
      '${_org(org)}/appointments/$appointmentId/payments',
    );
    final data = r.data as Map<String, dynamic>;
    return [
      for (final p in (data['payments'] as List<dynamic>? ?? const []))
        PaymentView.fromJson(p as Map<String, dynamic>),
    ];
  });

  // ── Historial y detalle del pagador (AP-113, AP-111, HU-058) ──

  Future<AppResult<PaymentsPageResult>> myPayments({
    int limit = 25,
    String? nextToken,
  }) => _call(() async {
    final r = await _dio.get(
      '/users/me/payments',
      queryParameters: {
        'limit': limit,
        'nextToken': ?nextToken,
      },
    );
    return PaymentsPageResult.fromJson(r.data as Map<String, dynamic>);
  });

  Future<AppResult<PaymentDetail>> myPaymentDetail(String paymentId) =>
      _call(() async {
        final r = await _dio.get('/users/me/payments/$paymentId');
        return PaymentDetail.fromJson(r.data as Map<String, dynamic>);
      });

  // ── Pagos, detalle y reembolsos de la organización (AP-120, AP-111, AP-118) ──

  Future<AppResult<PaymentsPageResult>> orgPayments(
    String org, {
    String? from,
    String? to,
    String? status,
    int limit = 25,
    String? nextToken,
  }) => _call(() async {
    final r = await _dio.get(
      '${_org(org)}/payments',
      queryParameters: {
        'from': ?from,
        'to': ?to,
        'status': ?status,
        'limit': limit,
        'nextToken': ?nextToken,
      },
    );
    return PaymentsPageResult.fromJson(r.data as Map<String, dynamic>);
  });

  Future<AppResult<PaymentDetail>> orgPaymentDetail(
    String org,
    String paymentId,
  ) => _call(() async {
    final r = await _dio.get('${_org(org)}/payments/$paymentId');
    return PaymentDetail.fromJson(r.data as Map<String, dynamic>);
  });

  Future<AppResult<RefundResult>> createRefund(
    String org,
    String paymentId, {
    int? amountMinor,
    required String reason,
    required String idempotencyKey,
  }) => _call(() async {
    final r = await _dio.post(
      '${_org(org)}/payments/$paymentId/refunds',
      data: {
        'amountMinor': ?amountMinor,
        'reason': reason,
      },
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    return RefundResult.fromJson(r.data as Map<String, dynamic>);
  });

  // ── Conciliación operativa (AP-119, AP-117, HU-060) ──

  Future<AppResult<ReconciliationView>> orgReconciliation(
    String org, {
    int limit = 25,
    String? nextToken,
  }) => _call(() async {
    final r = await _dio.get(
      '${_org(org)}/payments/reconciliation',
      queryParameters: {
        'limit': limit,
        'nextToken': ?nextToken,
      },
    );
    return ReconciliationView.fromJson(r.data as Map<String, dynamic>);
  });

  Future<AppResult<ReconcileResult>> reconcilePayment(
    String org,
    String paymentId, {
    required String reason,
  }) => _call(() async {
    final r = await _dio.post(
      '${_org(org)}/payments/$paymentId/reconcile',
      data: {'reason': reason},
    );
    return ReconcileResult.fromJson(r.data as Map<String, dynamic>);
  });
}
