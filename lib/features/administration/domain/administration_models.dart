import '../../../core/errors/failure.dart';

/// Indicadores y auditoría del tenant (Épica 10, HU-049..HU-053).
///
/// Los indicadores son conteos y minutos; la auditoría trae referencias. Ninguno lleva
/// contenido clínico (HU-049, HU-051).

class AdministrationFailure extends Failure {
  const AdministrationFailure(super.message, {this.code});

  final String? code;

  @override
  List<Object?> get props => [message, code];
}

DateTime? _dt(dynamic v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;

Map<String, int> _counts(dynamic v) => {
  for (final e in ((v as Map<String, dynamic>?) ?? const {}).entries)
    e.key: (e.value as num?)?.toInt() ?? 0,
};

/// Estados del Apéndice B en el orden en que se muestran.
const appointmentStatusOrder = [
  'PENDING_PAYMENT',
  'SCHEDULED',
  'CONFIRMED',
  'IN_ROOM',
  'ATTENDED',
  'NO_SHOW',
  'CANCELLED',
];

(int?, int?) _parseConfirmedPayments(Map<String, dynamic> j) {
  final raw = j['confirmedPayments'];
  if (raw is num) {
    final amount =
        (j['confirmedPaymentsAmountMinor'] as num?)?.toInt() ??
        (j['confirmedAmountMinor'] as num?)?.toInt();
    return (raw.toInt(), amount);
  }
  if (raw is Map<String, dynamic>) {
    final count = (raw['count'] as num?)?.toInt();
    final amount =
        (raw['amountMinor'] as num?)?.toInt() ??
        (raw['montoConfirmado'] as num?)?.toInt();
    return (count, amount);
  }
  return (null, null);
}

class DashboardPeriodRow {
  const DashboardPeriodRow({
    required this.period,
    required this.appointmentsByStatus,
    required this.newPatients,
    this.confirmedPayments,
    this.confirmedPaymentsAmountMinor,
  });

  factory DashboardPeriodRow.fromJson(Map<String, dynamic> j) {
    final (cpCount, cpAmount) = _parseConfirmedPayments(j);
    return DashboardPeriodRow(
      period: j['period'] as String? ?? '',
      appointmentsByStatus: _counts(j['appointmentsByStatus']),
      newPatients: (j['newPatients'] as num?)?.toInt() ?? 0,
      confirmedPayments: cpCount,
      confirmedPaymentsAmountMinor: cpAmount,
    );
  }

  /// AAAA-MM-DD o AAAA-MM.
  final String period;
  final Map<String, int> appointmentsByStatus;
  final int newPatients;
  final int? confirmedPayments;
  final int? confirmedPaymentsAmountMinor;

  int get appointments => appointmentsByStatus.values.fold(0, (a, b) => a + b);
}

class DoctorOccupancy {
  const DoctorOccupancy({
    required this.doctorUserId,
    required this.name,
    required this.bookedMinutes,
    required this.appointments,
    required this.availableMinutes,
    this.occupancy,
  });

  factory DoctorOccupancy.fromJson(Map<String, dynamic> j) => DoctorOccupancy(
    doctorUserId: j['doctorUserId'] as String? ?? '',
    name: j['name'] as String? ?? '',
    bookedMinutes: (j['bookedMinutes'] as num?)?.toInt() ?? 0,
    appointments: (j['appointments'] as num?)?.toInt() ?? 0,
    availableMinutes: (j['availableMinutes'] as num?)?.toInt() ?? 0,
    occupancy: (j['occupancy'] as num?)?.toDouble(),
  );

  final String doctorUserId;
  final String name;
  final int bookedMinutes;
  final int appointments;
  final int availableMinutes;

  /// Reservado entre disponible; null si el médico no tuvo disponibilidad.
  final double? occupancy;

  String get label => name.isNotEmpty ? name : 'Médico $doctorUserId';
}

class Dashboard {
  const Dashboard({
    required this.granularity,
    required this.from,
    required this.to,
    required this.timezone,
    required this.appointmentsByStatus,
    required this.newPatients,
    required this.series,
    required this.doctors,
    this.confirmedPayments,
    this.confirmedPaymentsAmountMinor,
  });

  factory Dashboard.fromJson(Map<String, dynamic> j) {
    final (cpCount, cpAmount) = _parseConfirmedPayments(j);
    return Dashboard(
      granularity: j['granularity'] as String? ?? 'DAY',
      from: j['from'] as String? ?? '',
      to: j['to'] as String? ?? '',
      timezone: j['timezone'] as String? ?? '',
      appointmentsByStatus: _counts(j['appointmentsByStatus']),
      newPatients: (j['newPatients'] as num?)?.toInt() ?? 0,
      series: [
        for (final r in (j['series'] as List<dynamic>? ?? const []))
          DashboardPeriodRow.fromJson(r as Map<String, dynamic>),
      ],
      doctors: [
        for (final d in (j['doctors'] as List<dynamic>? ?? const []))
          DoctorOccupancy.fromJson(d as Map<String, dynamic>),
      ],
      confirmedPayments: cpCount,
      confirmedPaymentsAmountMinor: cpAmount,
    );
  }

  final String granularity;
  final String from;
  final String to;
  final String timezone;
  final Map<String, int> appointmentsByStatus;
  final int newPatients;
  final List<DashboardPeriodRow> series;
  final List<DoctorOccupancy> doctors;

  /// KPI de pagos confirmados de la Épica 11 (`PAGOS_CONFIRMADOS`, cuando el servidor lo incluye).
  final int? confirmedPayments;
  final int? confirmedPaymentsAmountMinor;

  int get appointments => appointmentsByStatus.values.fold(0, (a, b) => a + b);
  int count(String status) => appointmentsByStatus[status] ?? 0;
}

class AuditRecord {
  const AuditRecord({
    required this.eventId,
    required this.occurredAt,
    required this.action,
    required this.result,
    required this.actorId,
    required this.actorName,
    required this.organizationId,
    required this.resource,
    required this.correlationId,
    required this.ipAddress,
    required this.details,
  });

  factory AuditRecord.fromJson(Map<String, dynamic> j) => AuditRecord(
    eventId: j['eventId'] as String? ?? '',
    occurredAt: _dt(j['occurredAt']),
    action: j['action'] as String? ?? '',
    result: j['result'] as String? ?? '',
    actorId: j['actorId'] as String? ?? '',
    actorName: j['actorName'] as String? ?? '',
    organizationId: j['organizationId'] as String? ?? '',
    resource: j['resource'] as String? ?? '',
    correlationId: j['correlationId'] as String? ?? '',
    ipAddress: j['ipAddress'] as String? ?? '',
    details: {
      for (final e
          in ((j['details'] as Map<String, dynamic>?) ?? const {}).entries)
        e.key: '${e.value}',
    },
  );

  final String eventId;
  final DateTime? occurredAt;
  final String action;
  final String result;
  final String actorId;
  final String actorName;
  final String organizationId;
  final String resource;
  final String correlationId;
  final String ipAddress;
  final Map<String, String> details;

  bool get denied => result == 'DENEGADO';
  String get actorLabel => actorName.isNotEmpty ? actorName : actorId;
}

class AuditPage {
  const AuditPage(this.records, this.nextToken);

  final List<AuditRecord> records;
  final String? nextToken;
}

class AuditExport {
  const AuditExport({
    required this.filename,
    required this.contentType,
    required this.content,
    required this.rows,
    this.nextToken,
  });

  factory AuditExport.fromJson(Map<String, dynamic> j) => AuditExport(
    filename: j['filename'] as String? ?? 'auditoria.csv',
    contentType: j['contentType'] as String? ?? 'text/csv',
    content: j['content'] as String? ?? '',
    rows: (j['rows'] as num?)?.toInt() ?? 0,
    nextToken: j['nextToken'] as String?,
  );

  final String filename;
  final String contentType;
  final String content;
  final int rows;
  final String? nextToken;
}

/// Filtros definidos de la auditoría (HU-051): acción exacta, resultado y actor.
class AuditFilters {
  const AuditFilters({this.action, this.result, this.actorId});

  final String? action;
  final String? result;
  final String? actorId;

  Map<String, String> toQuery() => {
    if (action != null && action!.isNotEmpty) 'action': action!,
    'result': ?result,
    if (actorId != null && actorId!.isNotEmpty) 'actorId': actorId!,
  };
}

/// Nombres en español de las acciones auditadas (eventos de dominio del backend sin el
/// sufijo `DomainEvent`, más las negativas que se auditan aparte). Una acción nueva que
/// no esté aquí se muestra tal cual.
const auditActionLabels = {
  // Cuenta y organización
  'UserRegistered': 'Cuenta creada',
  'EmailVerified': 'Correo verificado',
  'UserSessionsRevoked': 'Sesiones cerradas en todos los dispositivos',
  'MfaEnabled': 'Verificación en dos pasos activada',
  'MfaDisabled': 'Verificación en dos pasos desactivada',
  'PrivacyConsentAccepted': 'Aviso de privacidad aceptado',
  'OnboardingRouteSelected': 'Tipo de uso elegido',
  'OnboardingStepAdvanced': 'Paso de bienvenida completado',
  'OnboardingCompleted': 'Bienvenida terminada',
  'OrganizationRegistered': 'Clínica registrada',
  'IndependentDoctorRegistered': 'Médico independiente registrado',
  'OrganizationDirectoryUpdated': 'Directorio de la clínica actualizado',
  'OrganizationMfaPolicyUpdated': 'Política de dos pasos actualizada',
  'ActiveOrganizationSet': 'Cambio de clínica activa',
  // Pacientes
  'PatientAccountLinked': 'Cuenta de paciente vinculada',
  'PatientAccountUnlinked': 'Cuenta de paciente desvinculada',
  'PatientContactVerified': 'Contacto del paciente verificado',
  'EnrollmentStatusChanged': 'Asociación desactivada o reactivada',
  'PatientJoinRequested': 'Solicitud de alta de paciente',
  'PatientJoinApproved': 'Solicitud de alta aprobada',
  'PatientJoinRejected': 'Solicitud de alta rechazada',
  'PatientJoinCancelled': 'Solicitud de alta cancelada',
  // Agenda
  'AvailabilityChanged': 'Disponibilidad modificada',
  'ServiceSaved': 'Servicio guardado',
  'SchedulingPolicyChanged': 'Política de confirmación modificada',
  // Telemedicina
  'VideoRoomSet': 'Enlace de videoconsulta registrado',
  'VideoRoomJoined': 'Entrada a la videoconsulta',
  'VideoRoomJoinDenied': 'Entrada a la videoconsulta denegada',
  'ReferralRequested': 'Interconsulta solicitada',
  'ReferralResolved': 'Interconsulta respondida o cerrada',
  'ReferralsViewed': 'Interconsultas consultadas',
  // Recetas
  'PrescriptionsViewed': 'Recetas consultadas',
  // Pánico
  'PanicAlertRaised': 'Alerta de pánico enviada',
  'PanicAlertRetried': 'Alerta de pánico reintentada',
  'PanicAlertAcknowledged': 'Alerta de pánico reconocida',
  'PanicAlertClosed': 'Alerta de pánico cerrada',
  'PanicRecipientsUpdated': 'Destinatarios de alertas actualizados',
  // Notificaciones
  'NotificationPreferencesUpdated': 'Preferencias de avisos actualizadas',
  'WhatsAppConsentUpdated': 'Consentimiento de WhatsApp actualizado',
  'WhatsAppBotAction': 'Acción por WhatsApp',
  // Pagos
  'PaymentOrderCreated': 'Cobro generado',
  'PaymentStatusChanged': 'Estado de pago actualizado',
  'PaymentReconciliationMismatch': 'Diferencia en conciliación de pagos',

  'ClinicalRecordViewed': 'Consulta de expediente',
  'ClinicalRecordAccessDenied': 'Acceso a expediente denegado',
  'ClinicalNoteCreated': 'Nota clínica creada',
  'ClinicalNoteCorrected': 'Nota clínica corregida',
  'AttachmentAdded': 'Adjunto agregado',
  'AttachmentDownloaded': 'Adjunto descargado',
  'DoctorAccessRequested': 'Acceso solicitado',
  'DoctorAccessResolved': 'Acceso resuelto',
  'VitalSignsRecorded': 'Signos vitales registrados',
  'PatientRegistered': 'Paciente registrado',
  'PatientEnrolled': 'Paciente asociado',
  'PatientUpdated': 'Ficha de paciente actualizada',
  'PatientsMerged': 'Pacientes consolidados',
  'GuardianChanged': 'Representación modificada',
  'AppointmentBooked': 'Cita agendada',
  'AppointmentRescheduled': 'Cita reprogramada',
  'AppointmentCancelled': 'Cita cancelada',
  'AppointmentStatusChanged': 'Estado de cita',
  'PrescriptionIssued': 'Receta emitida',
  'PrescriptionCancelled': 'Receta cancelada',
  'PrescriptionDownloaded': 'Receta descargada',
  'MemberRolesUpdated': 'Roles modificados',
  'MembershipStatusUpdated': 'Membresía suspendida o reactivada',
  'StaffInvitationCreated': 'Invitación enviada',
  'StaffInvitationAccepted': 'Invitación aceptada',
  'CapabilityDenied': 'Capacidad denegada',
  'OrganizationActionDenied': 'Acción de gobierno denegada',
  'AuditExported': 'Auditoría exportada',
  'PaymentSettingsUpdated': 'Configuración de cobros actualizada',
  'PaymentCreated': 'Cobro generado',
  'PaymentConfirmed': 'Pago confirmado',
  'PaymentRefundRequested': 'Reembolso solicitado',
  'PaymentRefunded': 'Pago reembolsado',
  'PaymentReconciled': 'Pago conciliado manualmente',
};

String auditActionLabel(String action) => auditActionLabels[action] ?? action;

String formatTimestamp(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

String isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

String isoMonth(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

/// «3 h 20 min», «45 min».
String formatMinutes(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}
