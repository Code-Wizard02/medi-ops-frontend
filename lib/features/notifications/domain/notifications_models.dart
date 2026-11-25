import '../../../core/errors/failure.dart';
import '../../../shared/widgets/status_badge.dart';

/// Notificaciones, recordatorios y consentimiento de WhatsApp (Épica 9, HU-043..HU-048).
///
/// La bitácora y las líneas de tiempo exponen únicamente metadatos minimizados
/// (canal, plantilla, estado, intentos y marcas de tiempo), nunca contenido clínico
/// ni teléfonos o correos en claro (D-15, HU-045).

class NotificationsFailure extends Failure {
  const NotificationsFailure(super.message, {this.code, this.statusCode});

  final String? code;
  final int? statusCode;

  bool get isWhatsappNotVerified => code == NotificationErrorCodes.whatsappNotVerified;
  bool get isConsentRequired => code == NotificationErrorCodes.consentRequired;
  bool get isCapabilityDenied => code == NotificationErrorCodes.capabilityDenied || statusCode == 403;

  @override
  List<Object?> get props => [message, code, statusCode];
}

abstract final class NotificationErrorCodes {
  static const whatsappNotVerified = 'WHATSAPP_NO_VERIFICADO';
  static const consentRequired = 'CONSENTIMIENTO_REQUERIDO';
  static const invalidRange = 'RANGO_INVALIDO';
  static const capabilityDenied = 'CAPACIDAD_DENEGADA';
  static const invalidData = 'DATOS_INVALIDOS';
}

abstract final class NotificationCaps {
  static const read = 'notifications.read';
}

DateTime? _dt(dynamic v) => v is String && v.isNotEmpty ? DateTime.tryParse(v)?.toLocal() : null;

const minReminderLeadHours = 1;
const maxReminderLeadHours = 72;
const defaultReminderLeadHours = 24;
const reminderLeadPresets = [2, 6, 12, 24, 48, 72];

const notificationChannelLabels = {
  'EMAIL': 'Correo electrónico',
  'WHATSAPP': 'WhatsApp',
};

const notificationStatusLabels = {
  'PENDING': ('Pendiente', StatusType.warning),
  'SENDING': ('Enviando', StatusType.info),
  'SENT': ('Enviado', StatusType.info),
  'DELIVERED': ('Entregado', StatusType.success),
  'READ': ('Leído', StatusType.success),
  'FAILED': ('Fallido', StatusType.error),
  'SKIPPED': ('Omitido', StatusType.neutral),
};

const notificationTemplateLabels = {
  'APPOINTMENT_BOOKED': 'Cita agendada',
  'APPOINTMENT_RESCHEDULED': 'Cita reprogramada',
  'APPOINTMENT_CANCELLED': 'Cita cancelada',
  'APPOINTMENT_CONFIRMED': 'Cita confirmada',
  'APPOINTMENT_REMINDER': 'Recordatorio de cita',
  'REFERRAL_REQUESTED': 'Interconsulta solicitada',
  'REFERRAL_RESPONDED': 'Interconsulta respondida',
  'PRESCRIPTION_EMITTED': 'Receta emitida',
  'PANIC_ALERT_RAISED': 'Alerta de pánico',
  'CONTACT_VERIFICATION': 'Verificación de contacto',
  'STAFF_INVITATION': 'Invitación de equipo',
  'ACCESS_REQUESTED': 'Solicitud de acceso al expediente',
  'ACCESS_RESOLVED': 'Resolución de acceso al expediente',
};

String notificationTemplateLabel(String template) =>
    notificationTemplateLabels[template] ?? template;

String notificationChannelLabel(String channel) =>
    notificationChannelLabels[channel] ?? channel;

(String, StatusType) notificationStatusInfo(String status) =>
    notificationStatusLabels[status] ?? (status, StatusType.neutral);

/// Preferencias de notificación de usuario, paciente o representado (AP-104, HU-043/044).
class NotificationPreferences {
  const NotificationPreferences({
    required this.emailEnabled,
    required this.whatsappEnabled,
    required this.reminderLeadHours,
    this.whatsappConsentAt,
    this.whatsappConsentVersion,
    this.updatedAt,
  });

  factory NotificationPreferences.fromJson(Map<String, dynamic> j) {
    final rawLead = (j['reminderLeadHours'] as num?)?.toInt() ?? defaultReminderLeadHours;
    return NotificationPreferences(
      emailEnabled: j['emailEnabled'] as bool? ?? true,
      whatsappEnabled: j['whatsappEnabled'] as bool? ?? false,
      whatsappConsentAt: _dt(j['whatsappConsentAt']),
      whatsappConsentVersion: j['whatsappConsentVersion'] as String?,
      reminderLeadHours: rawLead.clamp(minReminderLeadHours, maxReminderLeadHours),
      updatedAt: _dt(j['updatedAt']),
    );
  }

  final bool emailEnabled;
  final bool whatsappEnabled;
  final DateTime? whatsappConsentAt;
  final String? whatsappConsentVersion;
  final int reminderLeadHours;
  final DateTime? updatedAt;

  bool get hasWhatsappConsent => whatsappConsentAt != null;
}

/// Respuesta de consulta o actualización de preferencias (incluye `patientId` si es por paciente).
class NotificationPreferencesEnvelope {
  const NotificationPreferencesEnvelope({
    required this.preferences,
    this.patientId,
  });

  factory NotificationPreferencesEnvelope.fromJson(Map<String, dynamic> j) =>
      NotificationPreferencesEnvelope(
        patientId: j['patientId'] as String?,
        preferences: NotificationPreferences.fromJson(
          (j['preferences'] as Map<String, dynamic>?) ?? const {},
        ),
      );

  final String? patientId;
  final NotificationPreferences preferences;
}

/// Entrada minimizada de la bitácora de envíos (AP-102, AP-103, HU-045).
///
/// No incluye cuerpo del mensaje, teléfono ni correo del destinatario.
class NotificationLogItem {
  const NotificationLogItem({
    required this.idempotencyKey,
    required this.channel,
    required this.template,
    required this.status,
    required this.attempts,
    this.appointmentId,
    this.providerMessageId,
    this.error,
    this.createdAt,
    this.finalizedAt,
  });

  factory NotificationLogItem.fromJson(Map<String, dynamic> j) => NotificationLogItem(
        idempotencyKey: j['idempotencyKey'] as String? ?? '',
        channel: j['channel'] as String? ?? 'EMAIL',
        template: j['template'] as String? ?? '',
        status: j['status'] as String? ?? 'PENDING',
        appointmentId: j['appointmentId'] as String?,
        providerMessageId: j['providerMessageId'] as String?,
        attempts: (j['attempts'] as num?)?.toInt() ?? 0,
        error: j['error'] as String?,
        createdAt: _dt(j['createdAt']),
        finalizedAt: _dt(j['finalizedAt']),
      );

  final String idempotencyKey;
  final String channel;
  final String template;
  final String status;
  final String? appointmentId;
  final String? providerMessageId;
  final int attempts;
  final String? error;
  final DateTime? createdAt;
  final DateTime? finalizedAt;

  bool get isWhatsapp => channel == 'WHATSAPP';
  bool get isFailed => status == 'FAILED';
  String get templateLabel => notificationTemplateLabel(template);
  String get channelLabel => notificationChannelLabel(channel);
}

class NotificationLogPage {
  const NotificationLogPage({
    required this.notifications,
    this.nextToken,
  });

  factory NotificationLogPage.fromJson(Map<String, dynamic> j) => NotificationLogPage(
        notifications: [
          for (final item in (j['notifications'] as List<dynamic>? ?? const []))
            NotificationLogItem.fromJson(item as Map<String, dynamic>),
        ],
        nextToken: j['nextToken'] as String?,
      );

  final List<NotificationLogItem> notifications;
  final String? nextToken;
}

/// Recordatorio programado para una cita en una fecha (AP-98, HU-044).
class ScheduledReminder {
  const ScheduledReminder({
    required this.appointmentId,
    required this.patientId,
    required this.doctorUserId,
    required this.time,
    required this.status,
    this.reminderScheduledAt,
  });

  factory ScheduledReminder.fromJson(Map<String, dynamic> j) => ScheduledReminder(
        appointmentId: j['appointmentId'] as String? ?? '',
        patientId: j['patientId'] as String? ?? '',
        doctorUserId: j['doctorUserId'] as String? ?? '',
        time: j['time'] as String? ?? '',
        status: j['status'] as String? ?? '',
        reminderScheduledAt: _dt(j['reminderScheduledAt']),
      );

  final String appointmentId;
  final String patientId;
  final String doctorUserId;
  final String time;
  final String status;
  final DateTime? reminderScheduledAt;
}

class ScheduledRemindersPage {
  const ScheduledRemindersPage({
    required this.date,
    required this.reminders,
    this.nextToken,
  });

  factory ScheduledRemindersPage.fromJson(Map<String, dynamic> j) => ScheduledRemindersPage(
        date: j['date'] as String? ?? '',
        reminders: [
          for (final item in (j['reminders'] as List<dynamic>? ?? const []))
            ScheduledReminder.fromJson(item as Map<String, dynamic>),
        ],
        nextToken: j['nextToken'] as String?,
      );

  final String date;
  final List<ScheduledReminder> reminders;
  final String? nextToken;
}

/// Línea de tiempo de avisos de una cita (AP-103).
class AppointmentNotifications {
  const AppointmentNotifications({
    required this.appointmentId,
    required this.notifications,
  });

  factory AppointmentNotifications.fromJson(Map<String, dynamic> j) => AppointmentNotifications(
        appointmentId: j['appointmentId'] as String? ?? '',
        notifications: [
          for (final item in (j['notifications'] as List<dynamic>? ?? const []))
            NotificationLogItem.fromJson(item as Map<String, dynamic>),
        ],
      );

  final String appointmentId;
  final List<NotificationLogItem> notifications;
}

/// Filtros para la bitácora de la organización (AP-102).
class NotificationLogFilters {
  const NotificationLogFilters({
    required this.from,
    required this.to,
    this.channel,
    this.status,
    this.limit = 25,
  });

  final DateTime from;
  final DateTime to;
  final String? channel;
  final String? status;
  final int limit;

  Map<String, dynamic> toQuery({String? nextToken}) => {
        'from': isoNotificationDay(from),
        'to': isoNotificationDay(to),
        if (channel != null && channel!.isNotEmpty) 'channel': channel,
        if (status != null && status!.isNotEmpty) 'status': status,
        'limit': limit,
        'nextToken': ?nextToken,
      };
}

String isoNotificationDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

String formatNotificationTimestamp(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}
