import '../../../core/errors/failure.dart';
import '../../../shared/widgets/status_badge.dart';

/// Videoconsulta con Google Meet e interconsultas (Épica 6, HU-034..HU-037, §9.16).

class TelemedicineFailure extends Failure {
  const TelemedicineFailure(super.message, {this.code});

  final String? code;

  @override
  List<Object?> get props => [message, code];
}

DateTime? _dt(dynamic v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;

/// Condiciones que el paciente o el tutor aceptan antes de reservar (HU-034).
///
/// Es el texto de la versión `2026-11` del backend (`TELEMEDICINE_TERMS`).
const telemedicineTerms =
    'La videoconsulta es informativa y no sustituye la valoración presencial cuando el '
    'médico la indique. Se realiza por Google Meet, fuera de MEDI OPS, y no se graba. '
    'Necesitas conexión estable, cámara y micrófono. El enlace se habilita 15 minutos antes '
    'de la cita y sólo para sus participantes.';

final _meet = RegExp(r'^(?:https?://)?meet\.google\.com/([a-z]{3}-[a-z]{4}-[a-z]{3})/?(?:\?.*)?$');

/// El código `xxx-xxxx-xxx` de un enlace de Meet, o null si no lo es. El servidor
/// vuelve a validarlo.
String? meetCodeOf(String raw) => _meet.firstMatch(raw.trim().toLowerCase())?.group(1);

/// Estado de la sala de una cita. Nunca trae el enlace: para eso está `join`.
class VideoRoom {
  const VideoRoom({
    required this.appointmentId,
    required this.hasLink,
    required this.openNow,
    required this.participant,
    required this.canEdit,
    this.linkHint,
    this.opensAt,
    this.closesAt,
    this.setByName,
    this.setAt,
    this.appointmentStatus = '',
  });

  factory VideoRoom.fromJson(Map<String, dynamic> j) => VideoRoom(
    appointmentId: j['appointmentId'] as String? ?? '',
    hasLink: j['hasLink'] as bool? ?? false,
    openNow: j['openNow'] as bool? ?? false,
    participant: j['participant'] as bool? ?? false,
    canEdit: j['canEdit'] as bool? ?? false,
    linkHint: j['linkHint'] as String?,
    opensAt: _dt(j['opensAt']),
    closesAt: _dt(j['closesAt']),
    setByName: j['setByName'] as String?,
    setAt: _dt(j['setAt']),
    appointmentStatus: j['appointmentStatus'] as String? ?? '',
  );

  final String appointmentId;
  final bool hasLink;
  final bool openNow;
  final bool participant;
  final bool canEdit;
  final String? linkHint;
  final DateTime? opensAt;
  final DateTime? closesAt;
  final String? setByName;
  final DateTime? setAt;
  final String appointmentStatus;

  bool get canJoin => participant && openNow && hasLink;
}

/// El enlace que entrega la API a un participante dentro de la ventana.
class RoomJoin {
  const RoomJoin(this.url, this.closesAt);

  factory RoomJoin.fromJson(Map<String, dynamic> j) =>
      RoomJoin(j['url'] as String? ?? '', _dt(j['closesAt']));

  final String url;
  final DateTime? closesAt;
}

const referralStatusLabels = {
  'PENDING': ('Pendiente', StatusType.warning),
  'ACCEPTED': ('Aceptada', StatusType.info),
  'CLOSED': ('Cerrada', StatusType.success),
  'REJECTED': ('Rechazada', StatusType.error),
  'EXPIRED': ('Vencida', StatusType.neutral),
};

const referralScopeLabels = {
  'COMPLETO': 'Expediente completo',
  'NOTAS': 'Notas clínicas',
  'SIGNOS_VITALES': 'Signos vitales',
};

class Referral {
  const Referral({
    required this.referralId,
    required this.patientId,
    required this.patientName,
    required this.organizationId,
    required this.requesterUserId,
    required this.requesterName,
    required this.receiverUserId,
    required this.receiverName,
    required this.reason,
    required this.scope,
    required this.days,
    required this.status,
    this.createdAt,
    this.expiresAt,
    this.acceptedAt,
    this.resolvedAt,
    this.conclusion,
    this.responseReason,
    this.whatsappRoutingUrl,
  });

  factory Referral.fromJson(Map<String, dynamic> j) => Referral(
    referralId: j['referralId'] as String? ?? '',
    patientId: j['patientId'] as String? ?? '',
    patientName: j['patientName'] as String? ?? '',
    organizationId: j['organizationId'] as String? ?? '',
    requesterUserId: j['requesterUserId'] as String? ?? '',
    requesterName: j['requesterName'] as String? ?? '',
    receiverUserId: j['receiverUserId'] as String? ?? '',
    receiverName: j['receiverName'] as String? ?? '',
    reason: j['reason'] as String? ?? '',
    scope: j['scope'] as String? ?? 'NOTAS',
    days: (j['days'] as num?)?.toInt() ?? 0,
    status: j['status'] as String? ?? 'PENDING',
    createdAt: _dt(j['createdAt']),
    expiresAt: _dt(j['expiresAt']),
    acceptedAt: _dt(j['acceptedAt']),
    resolvedAt: _dt(j['resolvedAt']),
    conclusion: j['conclusion'] as String?,
    responseReason: j['responseReason'] as String?,
    whatsappRoutingUrl: j['whatsappRoutingUrl'] as String?,
  );

  final String referralId;
  final String patientId;
  final String patientName;
  final String organizationId;
  final String requesterUserId;
  final String requesterName;
  final String receiverUserId;
  final String receiverName;
  final String reason;
  final String scope;
  final int days;
  final String status;
  final DateTime? createdAt;
  final DateTime? expiresAt;
  final DateTime? acceptedAt;
  final DateTime? resolvedAt;
  final String? conclusion;
  final String? responseReason;

  /// Enlace externo opcional (`https://wa.me/...`) cuando el médico receptor tiene
  /// WhatsApp verificado y consentimiento activo (Épica 9, HU-036/037).
  final String? whatsappRoutingUrl;

  bool get isPending => status == 'PENDING';
  bool get isAccepted => status == 'ACCEPTED';

  /// URI seguro (`https`) de WhatsApp si el backend lo incluyó.
  Uri? get whatsappRoutingUri {
    final raw = whatsappRoutingUrl?.trim();
    if (raw == null || raw.isEmpty) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    return uri;
  }

  String get requesterLabel => requesterName.isNotEmpty ? requesterName : requesterUserId;
  String get receiverLabel => receiverName.isNotEmpty ? receiverName : receiverUserId;
}

class ReferralPage {
  const ReferralPage(this.items, this.nextToken);

  final List<Referral> items;
  final String? nextToken;
}

/// «20/11/2026 09:45» en la hora del navegador.
String formatMoment(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

/// «09:45» en la hora del navegador.
String formatClock(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.hour)}:${two(d.minute)}';
}
