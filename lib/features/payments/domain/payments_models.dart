import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../../../core/errors/failure.dart';
import '../../../shared/widgets/status_badge.dart';

/// Pagos electrónicos directos a la organización médica (Épica 11, HU-054..HU-061,
/// D-17, D-18, D-22).
///
/// Todos los importes se transportan en unidades menores enteras (`amountMinor`, p. ej.
/// `50000` = `$500.00 MXN`) para evitar errores de punto flotante. Ningún modelo almacena
/// datos de tarjeta ni cuentas bancarias (D-17).

class PaymentsFailure extends Failure {
  const PaymentsFailure(super.message, {this.code});

  final String? code;

  @override
  List<Object?> get props => [message, code];
}

/// Capacidades organizacionales de la Épica 11 (D-03, D-07).
class PaymentCaps {
  static const read = 'payments.read';
  static const settingsManage = 'payments.settings.manage';
  static const refund = 'payments.refund';
}

bool hasAnyPaymentCapability(Iterable<String> caps) {
  for (final c in caps) {
    if (c == PaymentCaps.read ||
        c == PaymentCaps.settingsManage ||
        c == PaymentCaps.refund) {
      return true;
    }
  }
  return false;
}

DateTime? _dt(dynamic v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;

/// Formatea un importe entero en unidades menores (`50000`, `'MXN'` → `'$500.00 MXN'`).
String formatMoneyMinor(int amountMinor, [String currency = 'MXN']) {
  final sign = amountMinor < 0 ? '-' : '';
  final absMinor = amountMinor.abs();
  final whole = absMinor ~/ 100;
  final cents = (absMinor % 100).toString().padLeft(2, '0');
  final grouped = NumberFormat('#,##0', 'en_US').format(whole);
  final code = currency.trim().isEmpty ? 'MXN' : currency.trim().toUpperCase();
  return '$sign\$$grouped.$cents $code';
}

/// Convierte un monto en unidades mayores (`'250.50'`, `'500'`) a unidades menores enteras
/// sin usar punto flotante. Devuelve `null` si el formato no es válido o es <= 0.
int? parseMajorToMinor(String raw) {
  final cleaned = raw.trim().replaceAll(',', '');
  final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(cleaned);
  if (match == null) return null;
  final major = int.tryParse(match.group(1)!);
  if (major == null) return null;
  final fracRaw = match.group(2) ?? '';
  final minor = fracRaw.isEmpty
      ? 0
      : int.parse(fracRaw.padRight(2, '0'));
  final total = major * 100 + minor;
  return total > 0 ? total : null;
}

String formatPaymentTimestamp(DateTime? d) {
  if (d == null) return '—';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

String paymentIsoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Detecta si el `checkoutUrl` apunta a la pantalla local de pruebas (`mock`).
bool isMockCheckoutUrl(String url) =>
    url.contains('/pagos/mock-checkout');

/// Extrae el destino interno de GoRouter para una URL de mock checkout.
String buildMockCheckoutLocation(
  String checkoutUrl, {
  required String fallbackPaymentId,
  String? appointmentId,
  String? patientId,
}) {
  final params = <String, String>{};
  final parsed = Uri.tryParse(checkoutUrl);
  if (parsed != null) {
    params.addAll(parsed.queryParameters);
    if (parsed.fragment.contains('?')) {
      final fragQuery = parsed.fragment.split('?').last;
      params.addAll(Uri.splitQueryString(fragQuery));
    }
  }
  params.putIfAbsent('paymentId', () => fallbackPaymentId);
  if (appointmentId != null && appointmentId.isNotEmpty) {
    params.putIfAbsent('appointmentId', () => appointmentId);
  }
  if (patientId != null && patientId.isNotEmpty) {
    params.putIfAbsent('patientId', () => patientId);
  }
  return Uri(path: '/pagos/mock-checkout', queryParameters: params).toString();
}

const paymentStatusLabels = <String, (String, StatusType)>{
  'CREATED': ('Creado', StatusType.neutral),
  'PENDING': ('Pendiente', StatusType.warning),
  'SUCCEEDED': ('Confirmado', StatusType.success),
  'FAILED': ('Fallido', StatusType.error),
  'CANCELLED': ('Cancelado', StatusType.neutral),
  'REFUNDED': ('Reembolsado', StatusType.info),
};

const paymentSettingsStatusLabels = <String, (String, StatusType)>{
  'NOT_CONFIGURED': ('Sin configurar', StatusType.neutral),
  'PENDING': ('Configuración pendiente', StatusType.warning),
  'ACTIVE': ('Activo para cobros', StatusType.success),
};

const refundStatusLabels = <String, (String, StatusType)>{
  'PENDING': ('En proceso', StatusType.warning),
  'SUCCEEDED': ('Confirmado', StatusType.success),
  'FAILED': ('Fallido', StatusType.error),
  'CANCELLED': ('Cancelado', StatusType.neutral),
};

const paymentEventLabels = <String, String>{
  'PAYMENT_CREATED': 'Pago creado',
  'CHECKOUT_CREATED': 'Sesión de cobro generada',
  'PAYMENT_PENDING': 'Pago en proceso',
  'PAYMENT_SUCCEEDED': 'Pago confirmado por proveedor',
  'PAYMENT_FAILED': 'Pago fallido',
  'PAYMENT_CANCELLED': 'Pago cancelado',
  'REFUND_REQUESTED': 'Reembolso solicitado',
  'REFUND_SUCCEEDED': 'Reembolso confirmado por proveedor',
  'REFUND_FAILED': 'Reembolso fallido',
  'PAYMENT_REFUNDED': 'Pago reembolsado',
  'MANUAL_RECONCILIATION': 'Conciliación manual ejecutada',
  'APPOINTMENT_CONFIRMED': 'Cita confirmada automáticamente',
  'RECONCILIATION_FLAGGED': 'Marcado para conciliación',
};

const reconcileActionLabels = <String, String>{
  'APPOINTMENT_CONFIRMED': 'Cita confirmada tras conciliación',
  'NO_OP': 'Sin cambios necesarios',
  'REQUEUED': 'Evento reencolado para procesamiento',
};

String paymentEventLabel(String type) => paymentEventLabels[type] ?? type;

String reconcileActionLabel(String action) =>
    reconcileActionLabels[action] ?? action;

/// Configuración de cobros de la organización (AP-108, HU-054, D-17).
class PaymentSettings {
  const PaymentSettings({
    required this.organizationId,
    required this.provider,
    this.providerAccountId,
    required this.chargesEnabled,
    required this.detailsSubmitted,
    required this.status,
    this.updatedAt,
  });

  factory PaymentSettings.fromJson(Map<String, dynamic> j) => PaymentSettings(
    organizationId: j['organizationId'] as String? ?? '',
    provider: j['provider'] as String? ?? 'stripe',
    providerAccountId: j['providerAccountId'] as String?,
    chargesEnabled: j['chargesEnabled'] as bool? ?? false,
    detailsSubmitted: j['detailsSubmitted'] as bool? ?? false,
    status: j['status'] as String? ?? 'NOT_CONFIGURED',
    updatedAt: _dt(j['updatedAt']),
  );

  final String organizationId;
  final String provider;
  final String? providerAccountId;
  final bool chargesEnabled;
  final bool detailsSubmitted;

  /// `NOT_CONFIGURED` | `PENDING` | `ACTIVE`
  final String status;
  final DateTime? updatedAt;

  bool get isActive => status == 'ACTIVE' && chargesEnabled;
  bool get isConfigured => status != 'NOT_CONFIGURED';
}

/// Respuesta al iniciar/continuar el onboarding de cobros (AP-108, HU-054).
class PaymentOnboardingResult {
  const PaymentOnboardingResult({
    required this.providerAccountId,
    required this.onboardingUrl,
    required this.chargesEnabled,
  });

  factory PaymentOnboardingResult.fromJson(Map<String, dynamic> j) =>
      PaymentOnboardingResult(
        providerAccountId: j['providerAccountId'] as String? ?? '',
        onboardingUrl: j['onboardingUrl'] as String? ?? '',
        chargesEnabled: j['chargesEnabled'] as bool? ?? false,
      );

  final String providerAccountId;
  final String onboardingUrl;
  final bool chargesEnabled;
}

/// Vista principal de un pago (AP-109..120, sin datos de tarjeta ni banco, D-17).
class PaymentView {
  const PaymentView({
    required this.paymentId,
    required this.organizationId,
    required this.appointmentId,
    required this.patientId,
    required this.payerUserId,
    required this.provider,
    required this.amountMinor,
    required this.currency,
    required this.status,
    this.checkoutUrl,
    this.createdAt,
    this.updatedAt,
    this.confirmedAt,
    this.refundedAmountMinor = 0,
  });

  factory PaymentView.fromJson(Map<String, dynamic> j) => PaymentView(
    paymentId: j['paymentId'] as String? ?? '',
    organizationId: j['organizationId'] as String? ?? '',
    appointmentId: j['appointmentId'] as String? ?? '',
    patientId: j['patientId'] as String? ?? '',
    payerUserId: j['payerUserId'] as String? ?? '',
    provider: j['provider'] as String? ?? '',
    amountMinor: (j['amountMinor'] as num?)?.toInt() ?? 0,
    currency: j['currency'] as String? ?? 'MXN',
    status: j['status'] as String? ?? 'CREATED',
    checkoutUrl: j['checkoutUrl'] as String?,
    createdAt: _dt(j['createdAt']),
    updatedAt: _dt(j['updatedAt']),
    confirmedAt: _dt(j['confirmedAt']),
    refundedAmountMinor: (j['refundedAmountMinor'] as num?)?.toInt() ?? 0,
  );

  final String paymentId;
  final String organizationId;
  final String appointmentId;
  final String patientId;
  final String payerUserId;
  final String provider;
  final int amountMinor;
  final String currency;

  /// `CREATED` | `PENDING` | `SUCCEEDED` | `FAILED` | `CANCELLED` | `REFUNDED`
  final String status;
  final String? checkoutUrl;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? confirmedAt;
  final int refundedAmountMinor;

  String get formattedAmount => formatMoneyMinor(amountMinor, currency);
  String get formattedRefunded =>
      formatMoneyMinor(refundedAmountMinor, currency);
  int get refundableMinor => math.max(0, amountMinor - refundedAmountMinor);
  bool get canRefund => status == 'SUCCEEDED' && refundableMinor > 0;
  bool get isPending => status == 'CREATED' || status == 'PENDING';
  bool get isTerminal =>
      const {'SUCCEEDED', 'FAILED', 'CANCELLED', 'REFUNDED'}.contains(status);
}

/// Resultado de crear una sesión de cobro (AP-109, AP-110, HU-055, HU-056).
class PaymentCheckoutResult {
  const PaymentCheckoutResult({
    required this.payment,
    required this.checkoutUrl,
    this.expiresAt,
  });

  factory PaymentCheckoutResult.fromJson(Map<String, dynamic> j) =>
      PaymentCheckoutResult(
        payment: PaymentView.fromJson(
          (j['payment'] as Map<String, dynamic>?) ?? const {},
        ),
        checkoutUrl: j['checkoutUrl'] as String? ?? '',
        expiresAt: _dt(j['expiresAt']),
      );

  final PaymentView payment;
  final String checkoutUrl;
  final DateTime? expiresAt;
}

/// Evento inmutable (append-only) del historial de un pago (AP-116, AP-117).
class PaymentEventView {
  const PaymentEventView({
    required this.eventId,
    required this.type,
    this.status,
    this.detail,
    this.actorId,
    this.actorName,
    this.occurredAt,
  });

  factory PaymentEventView.fromJson(Map<String, dynamic> j) => PaymentEventView(
    eventId: j['eventId'] as String? ?? '',
    type:
        (j['type'] as String?) ??
        (j['eventType'] as String?) ??
        (j['action'] as String?) ??
        '',
    status: j['status'] as String?,
    detail: (j['detail'] as String?) ?? (j['reason'] as String?),
    actorId: j['actorId'] as String?,
    actorName: j['actorName'] as String?,
    occurredAt: _dt(j['occurredAt'] ?? j['createdAt'] ?? j['at']),
  );

  final String eventId;
  final String type;
  final String? status;
  final String? detail;
  final String? actorId;
  final String? actorName;
  final DateTime? occurredAt;

  String get actorLabel {
    if ((actorName ?? '').isNotEmpty) return actorName!;
    if ((actorId ?? '').isNotEmpty) return actorId!;
    return '';
  }
}

/// Reembolso append-only asociado a un pago (AP-118, HU-059).
class RefundView {
  const RefundView({
    required this.refundId,
    required this.paymentId,
    this.providerRefundId,
    required this.amountMinor,
    required this.currency,
    required this.status,
    required this.reason,
    this.requestedBy,
    this.requestedByName,
    this.createdAt,
    this.updatedAt,
  });

  factory RefundView.fromJson(Map<String, dynamic> j) => RefundView(
    refundId: j['refundId'] as String? ?? '',
    paymentId: j['paymentId'] as String? ?? '',
    providerRefundId: j['providerRefundId'] as String?,
    amountMinor: (j['amountMinor'] as num?)?.toInt() ?? 0,
    currency: j['currency'] as String? ?? 'MXN',
    status: j['status'] as String? ?? 'PENDING',
    reason: j['reason'] as String? ?? '',
    requestedBy: j['requestedBy'] as String?,
    requestedByName: j['requestedByName'] as String?,
    createdAt: _dt(j['createdAt']),
    updatedAt: _dt(j['updatedAt']),
  );

  final String refundId;
  final String paymentId;
  final String? providerRefundId;
  final int amountMinor;
  final String currency;
  final String status;
  final String reason;
  final String? requestedBy;
  final String? requestedByName;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get formattedAmount => formatMoneyMinor(amountMinor, currency);
}

/// Detalle completo de un pago con sus eventos y reembolsos inmutables (AP-111).
class PaymentDetail {
  const PaymentDetail({
    required this.payment,
    required this.events,
    required this.refunds,
  });

  factory PaymentDetail.fromJson(Map<String, dynamic> j) => PaymentDetail(
    payment: PaymentView.fromJson(
      (j['payment'] as Map<String, dynamic>?) ?? const {},
    ),
    events: [
      for (final e in (j['events'] as List<dynamic>? ?? const []))
        PaymentEventView.fromJson(e as Map<String, dynamic>),
    ],
    refunds: [
      for (final r in (j['refunds'] as List<dynamic>? ?? const []))
        RefundView.fromJson(r as Map<String, dynamic>),
    ],
  );

  final PaymentView payment;
  final List<PaymentEventView> events;
  final List<RefundView> refunds;
}

/// Página explícitamente paginada de pagos (AP-113, AP-120).
class PaymentsPageResult {
  const PaymentsPageResult({required this.payments, this.nextToken});

  factory PaymentsPageResult.fromJson(Map<String, dynamic> j) =>
      PaymentsPageResult(
        payments: [
          for (final p in (j['payments'] as List<dynamic>? ?? const []))
            PaymentView.fromJson(p as Map<String, dynamic>),
        ],
        nextToken: j['nextToken'] as String?,
      );

  final List<PaymentView> payments;
  final String? nextToken;
}

/// Resultado de solicitar un reembolso (AP-118, HU-059).
class RefundResult {
  const RefundResult({required this.refund, required this.payment});

  factory RefundResult.fromJson(Map<String, dynamic> j) => RefundResult(
    refund: RefundView.fromJson(
      (j['refund'] as Map<String, dynamic>?) ?? const {},
    ),
    payment: PaymentView.fromJson(
      (j['payment'] as Map<String, dynamic>?) ?? const {},
    ),
  );

  final RefundView refund;
  final PaymentView payment;
}

/// Evento de webhook pendiente de procesar (AP-119, HU-060).
class PendingWebhookView {
  const PendingWebhookView({
    required this.provider,
    required this.providerEventId,
    required this.status,
    this.receivedAt,
    this.error,
  });

  factory PendingWebhookView.fromJson(Map<String, dynamic> j) =>
      PendingWebhookView(
        provider: j['provider'] as String? ?? '',
        providerEventId: j['providerEventId'] as String? ?? '',
        status: j['status'] as String? ?? '',
        receivedAt: _dt(j['receivedAt']),
        error: j['error'] as String?,
      );

  final String provider;
  final String providerEventId;
  final String status;
  final DateTime? receivedAt;
  final String? error;
}

/// Desfase entre el estado del pago y el estado de la cita (AP-119, HU-060).
class MismatchedAppointmentView {
  const MismatchedAppointmentView({
    required this.paymentId,
    required this.appointmentId,
    required this.paymentStatus,
    required this.appointmentStatus,
  });

  factory MismatchedAppointmentView.fromJson(Map<String, dynamic> j) =>
      MismatchedAppointmentView(
        paymentId: j['paymentId'] as String? ?? '',
        appointmentId: j['appointmentId'] as String? ?? '',
        paymentStatus: j['paymentStatus'] as String? ?? '',
        appointmentStatus: j['appointmentStatus'] as String? ?? '',
      );

  final String paymentId;
  final String appointmentId;
  final String paymentStatus;
  final String appointmentStatus;
}

/// Vista de conciliación operativa de la organización (AP-119, HU-060).
class ReconciliationView {
  const ReconciliationView({
    required this.pendingPayments,
    required this.pendingWebhooks,
    required this.mismatchedAppointments,
    this.nextToken,
  });

  factory ReconciliationView.fromJson(Map<String, dynamic> j) =>
      ReconciliationView(
        pendingPayments: [
          for (final p in (j['pendingPayments'] as List<dynamic>? ?? const []))
            PaymentView.fromJson(p as Map<String, dynamic>),
        ],
        pendingWebhooks: [
          for (final w in (j['pendingWebhooks'] as List<dynamic>? ?? const []))
            PendingWebhookView.fromJson(w as Map<String, dynamic>),
        ],
        mismatchedAppointments: [
          for (final m
              in (j['mismatchedAppointments'] as List<dynamic>? ?? const []))
            MismatchedAppointmentView.fromJson(m as Map<String, dynamic>),
        ],
        nextToken: j['nextToken'] as String?,
      );

  final List<PaymentView> pendingPayments;
  final List<PendingWebhookView> pendingWebhooks;
  final List<MismatchedAppointmentView> mismatchedAppointments;
  final String? nextToken;

  int get totalItems =>
      pendingPayments.length +
      pendingWebhooks.length +
      mismatchedAppointments.length;
}

/// Resultado de conciliación manual auditada (AP-117, AP-119, HU-060).
class ReconcileResult {
  const ReconcileResult({
    required this.payment,
    this.appointmentStatus,
    required this.actionTaken,
  });

  factory ReconcileResult.fromJson(Map<String, dynamic> j) => ReconcileResult(
    payment: PaymentView.fromJson(
      (j['payment'] as Map<String, dynamic>?) ?? const {},
    ),
    appointmentStatus: j['appointmentStatus'] as String?,
    actionTaken: j['actionTaken'] as String? ?? 'NO_OP',
  );

  final PaymentView payment;
  final String? appointmentStatus;

  /// `APPOINTMENT_CONFIRMED` | `NO_OP` | `REQUEUED`
  final String actionTaken;
}
