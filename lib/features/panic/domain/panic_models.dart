import '../../../core/errors/failure.dart';

/// Botón de pánico (Épica 8, HU-041, HU-042, Patrones §9.17).
///
/// MEDI OPS no sustituye al número local de emergencias. La alerta llega a la bandeja
/// del personal y dispara avisos asíncronos por correo o WhatsApp a cada destinatario
/// sin afectar el estado de la alerta (D-14, Épica 9).

class PanicFailure extends Failure {
  const PanicFailure(super.message, {this.code});

  final String? code;

  @override
  List<Object?> get props => [message, code];
}

const panicDisclaimer =
    'MEDI OPS no sustituye al número local de emergencias. Si tu vida o la de otra '
    'persona está en riesgo, llama al 911.';

const panicStatusLabels = {'OPEN': 'Abierta', 'ACKNOWLEDGED': 'Reconocida', 'CLOSED': 'Cerrada'};

/// Lo que hizo el personal al cerrar. Ninguno afirma que la ayuda llegó (HU-042).
const panicOutcomeLabels = {
  'CONTACTED': 'Se contactó al paciente',
  'REFERRED_TO_EMERGENCY': 'Se canalizó a servicios de emergencia',
  'NO_CONTACT': 'No se logró contactar',
  'FALSE_ALARM': 'Falsa alarma',
  'OTHER': 'Otra acción',
};

const panicRecipientLabels = {
  'GUARDIAN': 'Tutor',
  'MEMBER': 'Miembro del equipo',
  'EMAIL': 'Correo',
};

const panicDeliveryStatusLabels = {
  'PENDING': 'Pendiente',
  'SENDING': 'Enviando',
  'SENT': 'Enviado',
  'DELIVERED': 'Entregado',
  'READ': 'Leído',
  'FAILED': 'Fallido',
  'SKIPPED': 'Omitido',
};

DateTime? _date(dynamic v) => v is String && v.isNotEmpty ? DateTime.parse(v).toLocal() : null;

class PanicRecipient {
  const PanicRecipient({
    required this.kind,
    required this.delivery,
    this.name,
    this.email,
    this.channel,
    this.updatedAt,
  });

  factory PanicRecipient.fromJson(Map<String, dynamic> j) => PanicRecipient(
    kind: j['kind'] as String? ?? '',
    delivery: j['delivery'] as String? ?? 'PENDING',
    name: j['name'] as String?,
    email: j['email'] as String?,
    channel: j['channel'] as String?,
    updatedAt: _date(j['updatedAt']),
  );

  final String kind;
  final String delivery;
  final String? name;
  final String? email;
  final String? channel;
  final DateTime? updatedAt;

  String get deliveryLabel => panicDeliveryStatusLabels[delivery] ?? delivery;

  String get label => [
    panicRecipientLabels[kind] ?? kind,
    if (name != null && name!.isNotEmpty) name!,
    if (email != null && email!.isNotEmpty) email!,
  ].join(' · ');
}

class PanicAlert {
  const PanicAlert({
    required this.alertId,
    required this.patientId,
    required this.patientName,
    required this.organizationId,
    required this.organizationName,
    required this.status,
    required this.createdAt,
    required this.requester,
    required this.retries,
    required this.recipientsSummary,
    this.requestedByName,
    this.message,
    this.contactPhone,
    this.acknowledgedAt,
    this.acknowledgedByName,
    this.acknowledgeNote,
    this.closedAt,
    this.closedByName,
    this.closeNote,
    this.outcome,
    this.lastRetryAt,
    this.recipients = const [],
  });

  factory PanicAlert.fromJson(Map<String, dynamic> j) => PanicAlert(
    alertId: j['alertId'] as String,
    patientId: j['patientId'] as String? ?? '',
    patientName: j['patientName'] as String? ?? '',
    organizationId: j['organizationId'] as String? ?? '',
    organizationName: j['organizationName'] as String? ?? '',
    status: j['status'] as String? ?? 'OPEN',
    createdAt: _date(j['createdAt']),
    requester: j['requester'] as String? ?? 'PATIENT',
    retries: (j['retries'] as num?)?.toInt() ?? 0,
    recipientsSummary: {
      for (final e in ((j['recipientsSummary'] as Map<String, dynamic>?) ?? const {}).entries)
        e.key: (e.value as num).toInt(),
    },
    requestedByName: j['requestedByName'] as String?,
    message: j['message'] as String?,
    contactPhone: j['contactPhone'] as String?,
    acknowledgedAt: _date(j['acknowledgedAt']),
    acknowledgedByName: j['acknowledgedByName'] as String?,
    acknowledgeNote: j['acknowledgeNote'] as String?,
    closedAt: _date(j['closedAt']),
    closedByName: j['closedByName'] as String?,
    closeNote: j['closeNote'] as String?,
    outcome: j['outcome'] as String?,
    lastRetryAt: _date(j['lastRetryAt']),
    recipients: [
      for (final r in (j['recipients'] as List<dynamic>?) ?? const [])
        PanicRecipient.fromJson(r as Map<String, dynamic>),
    ],
  );

  final String alertId;
  final String patientId;
  final String patientName;
  final String organizationId;
  final String organizationName;
  final String status;
  final DateTime? createdAt;
  final String requester;
  final int retries;
  final Map<String, int> recipientsSummary;
  final String? requestedByName;
  final String? message;
  final String? contactPhone;
  final DateTime? acknowledgedAt;
  final String? acknowledgedByName;
  final String? acknowledgeNote;
  final DateTime? closedAt;
  final String? closedByName;
  final String? closeNote;
  final String? outcome;
  final DateTime? lastRetryAt;

  /// Sólo en la vista del personal.
  final List<PanicRecipient> recipients;

  bool get isOpen => status == 'OPEN';
  bool get isClosed => status == 'CLOSED';
  bool get byGuardian => requester == 'GUARDIAN';
  int get pendingNotices => recipientsSummary.values.fold(0, (a, b) => a + b);
}

class SubjectPanic {
  const SubjectPanic({
    required this.patientId,
    required this.patientName,
    required this.canRaise,
    required this.organizations,
    required this.alerts,
    required this.windowMinutes,
    required this.disclaimer,
  });

  factory SubjectPanic.fromJson(Map<String, dynamic> j) => SubjectPanic(
    patientId: j['patientId'] as String? ?? '',
    patientName: j['patientName'] as String? ?? '',
    canRaise: j['canRaise'] as bool? ?? false,
    organizations: [
      for (final o in (j['organizations'] as List<dynamic>?) ?? const [])
        (
          (o as Map<String, dynamic>)['organizationId'] as String,
          o['organizationName'] as String? ?? '',
        ),
    ],
    alerts: [
      for (final a in (j['alerts'] as List<dynamic>?) ?? const [])
        PanicAlert.fromJson(a as Map<String, dynamic>),
    ],
    windowMinutes: (j['windowMinutes'] as num?)?.toInt() ?? 10,
    disclaimer: j['disclaimer'] as String? ?? panicDisclaimer,
  );

  final String patientId;
  final String patientName;
  final bool canRaise;

  /// (organizationId, nombre) donde el paciente está asociado y puede pedir ayuda.
  final List<(String, String)> organizations;
  final List<PanicAlert> alerts;
  final int windowMinutes;
  final String disclaimer;
}

/// Respuesta de activar: `duplicate` es un reintento dentro de la ventana (HU-041).
class RaiseOutcome {
  const RaiseOutcome({
    required this.alert,
    required this.created,
    required this.windowMinutes,
    required this.disclaimer,
  });

  factory RaiseOutcome.fromJson(Map<String, dynamic> j) => RaiseOutcome(
    alert: PanicAlert.fromJson(j['alert'] as Map<String, dynamic>),
    created: j['created'] as bool? ?? false,
    windowMinutes: (j['windowMinutes'] as num?)?.toInt() ?? 10,
    disclaimer: j['disclaimer'] as String? ?? panicDisclaimer,
  );

  final PanicAlert alert;
  final bool created;
  final int windowMinutes;
  final String disclaimer;

  bool get duplicate => !created;
}

class PanicPage {
  const PanicPage(this.items, this.nextToken);

  final List<PanicAlert> items;
  final String? nextToken;
}

class PanicRecipientsConfig {
  const PanicRecipientsConfig({required this.members, required this.emails});

  factory PanicRecipientsConfig.fromJson(Map<String, dynamic> j) => PanicRecipientsConfig(
    members: [
      for (final m in (j['members'] as List<dynamic>?) ?? const [])
        ((m as Map<String, dynamic>)['userId'] as String, m['name'] as String? ?? ''),
    ],
    emails: [for (final e in (j['emails'] as List<dynamic>?) ?? const []) e as String],
  );

  /// (userId, nombre).
  final List<(String, String)> members;
  final List<String> emails;
}

const _panicMonths = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

/// «27 nov, 16:24»: para la última alerta en el inicio.
String formatPanicShort(DateTime? d) {
  if (d == null) return '';
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.day} ${_panicMonths[l.month - 1]}, ${two(l.hour)}:${two(l.minute)}';
}

String formatPanicTime(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}
