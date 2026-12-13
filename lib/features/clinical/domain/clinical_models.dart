import 'package:equatable/equatable.dart';

import '../../../core/errors/failure.dart';

/// Capacidades clínicas (backend: capabilities.py, Patrones de acceso §9.12).
abstract class ClinicalCaps {
  static const notesRead = 'notes.read';
  static const notesWrite = 'notes.write';
  static const authorize = 'access.authorize';
  static const vitalsCreate = 'vitals.create';
}

/// Error de la API del expediente con su código estable y extensiones RFC 7807.
class ClinicalFailure extends Failure {
  const ClinicalFailure(super.message, {this.code, this.extra = const {}});

  final String? code;
  final Map<String, dynamic> extra;

  @override
  List<Object?> get props => [message, code];
}

DateTime? _dt(dynamic v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;

const accessScopeLabels = {
  'COMPLETO': 'Expediente completo',
  'NOTAS': 'Notas clínicas',
  'SIGNOS_VITALES': 'Signos vitales',
};

const accessSourceLabels = {
  'CONSENTIMIENTO_PACIENTE': 'Aprobado por el paciente',
  'CONSENTIMIENTO_TUTOR': 'Aprobado por el tutor',
  'EXCEPCION_AUDITADA': 'Aprobado por la autoridad clínica',
  'CITA': 'Por cita',
  'INTERCONSULTA': 'Por interconsulta (sólo lectura)',
};

/// Una versión de una nota clínica (HU-015, HU-016). Nunca se sobrescribe.
class ClinicalNote extends Equatable {
  const ClinicalNote({
    required this.noteId,
    required this.organizationId,
    required this.version,
    required this.title,
    required this.content,
    required this.authorUserId,
    required this.authorName,
    required this.createdBy,
    required this.visibleToPatient,
    this.noteDate,
    this.createdAt,
    this.editReason,
    this.attachments = const [],
  });

  factory ClinicalNote.fromJson(Map<String, dynamic> j) => ClinicalNote(
        noteId: j['noteId'] as String,
        organizationId: j['organizationId'] as String? ?? '',
        version: j['version'] as int? ?? 1,
        title: j['title'] as String? ?? '',
        content: j['content'] as String? ?? '',
        authorUserId: j['authorUserId'] as String? ?? '',
        authorName: j['authorName'] as String? ?? '',
        createdBy: j['createdBy'] as String? ?? '',
        visibleToPatient: j['visibleToPatient'] as bool? ?? true,
        noteDate: _dt(j['noteDate']),
        createdAt: _dt(j['createdAt']),
        editReason: j['editReason'] as String?,
        attachments: (j['attachments'] as List<dynamic>? ?? [])
            .map((a) => NoteAttachment.fromJson(a as Map<String, dynamic>))
            .toList(),
      );

  final String noteId;
  final String organizationId;
  final int version;
  final String title;
  final String content;
  final String authorUserId;
  final String authorName;
  final String createdBy;
  final bool visibleToPatient;
  final DateTime? noteDate;
  final DateTime? createdAt;
  final String? editReason;
  final List<NoteAttachment> attachments;

  @override
  List<Object?> get props => [noteId, version, title, content, visibleToPatient, attachments];
}

class NoteAttachment extends Equatable {
  const NoteAttachment({
    required this.attachmentId,
    required this.noteId,
    required this.fileName,
    required this.contentType,
    required this.sizeBytes,
  });

  factory NoteAttachment.fromJson(Map<String, dynamic> j) => NoteAttachment(
        attachmentId: j['attachmentId'] as String,
        noteId: j['noteId'] as String? ?? '',
        fileName: j['fileName'] as String? ?? '',
        contentType: j['contentType'] as String? ?? '',
        sizeBytes: j['sizeBytes'] as int? ?? 0,
      );

  final String attachmentId;
  final String noteId;
  final String fileName;
  final String contentType;
  final int sizeBytes;

  String get sizeLabel => sizeBytes >= 1024 * 1024
      ? '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
      : '${(sizeBytes / 1024).ceil()} KB';

  @override
  List<Object?> get props => [attachmentId, fileName, sizeBytes];
}

/// DoctorPatientAccess (D-06): un acceso por paciente, organización y médico.
class DoctorAccess extends Equatable {
  const DoctorAccess({
    required this.patientId,
    required this.organizationId,
    required this.doctorUserId,
    required this.doctorName,
    required this.status,
    required this.scope,
    required this.reason,
    required this.requestedDays,
    this.patientName = '',
    this.organizationName = '',
    this.requestedAt,
    this.source,
    this.expiresAt,
    this.resolvedAt,
    this.decisionReason,
  });

  factory DoctorAccess.fromJson(Map<String, dynamic> j) => DoctorAccess(
        patientId: j['patientId'] as String? ?? '',
        organizationId: j['organizationId'] as String? ?? '',
        doctorUserId: j['doctorUserId'] as String? ?? '',
        doctorName: j['doctorName'] as String? ?? '',
        status: j['status'] as String? ?? 'PENDING',
        scope: j['scope'] as String? ?? 'COMPLETO',
        reason: j['reason'] as String? ?? '',
        requestedDays: j['requestedDays'] as int? ?? 0,
        patientName: j['patientName'] as String? ?? '',
        organizationName: j['organizationName'] as String? ?? '',
        requestedAt: _dt(j['requestedAt']),
        source: j['source'] as String?,
        expiresAt: _dt(j['expiresAt']),
        resolvedAt: _dt(j['resolvedAt']),
        decisionReason: j['decisionReason'] as String?,
      );

  final String patientId;
  final String organizationId;
  final String doctorUserId;
  final String doctorName;
  final String status;
  final String scope;
  final String reason;
  final int requestedDays;
  final String patientName;
  final String organizationName;
  final DateTime? requestedAt;
  final String? source;
  final DateTime? expiresAt;

  /// Cuándo se aprobó, rechazó o revocó.
  final DateTime? resolvedAt;
  final String? decisionReason;

  bool get isActive => status == 'ACTIVE';
  bool get isPending => status == 'PENDING';
  bool get coversNotes => isActive && (scope == 'COMPLETO' || scope == 'NOTAS');
  bool get coversVitals => isActive && (scope == 'COMPLETO' || scope == 'SIGNOS_VITALES');
  String get doctorLabel => doctorName.isNotEmpty ? doctorName : 'Médico $doctorUserId';

  @override
  List<Object?> get props => [patientId, organizationId, doctorUserId, status, expiresAt];
}

class AccessEvent extends Equatable {
  const AccessEvent({
    required this.action,
    required this.actorName,
    required this.doctorUserId,
    this.reason,
    this.at,
    this.expiresAt,
  });

  factory AccessEvent.fromJson(Map<String, dynamic> j) => AccessEvent(
        action: j['action'] as String? ?? '',
        actorName: j['actorName'] as String? ?? '',
        doctorUserId: j['doctorUserId'] as String? ?? '',
        reason: j['reason'] as String?,
        at: _dt(j['at']),
        expiresAt: _dt(j['expiresAt']),
      );

  final String action;
  final String actorName;
  final String doctorUserId;
  final String? reason;
  final DateTime? at;
  final DateTime? expiresAt;

  @override
  List<Object?> get props => [action, doctorUserId, at];
}

/// Estado del acceso en la ficha del paciente: el mío y, si soy autoridad, los demás.
class PatientAccessView extends Equatable {
  const PatientAccessView({
    required this.isDoctor,
    required this.canAuthorize,
    this.mine,
    this.accesses = const [],
  });

  factory PatientAccessView.fromJson(Map<String, dynamic> j) => PatientAccessView(
        isDoctor: j['isDoctor'] as bool? ?? false,
        canAuthorize: j['canAuthorize'] as bool? ?? false,
        mine: j['mine'] is Map<String, dynamic>
            ? DoctorAccess.fromJson(j['mine'] as Map<String, dynamic>)
            : null,
        accesses: (j['accesses'] as List<dynamic>? ?? [])
            .map((a) => DoctorAccess.fromJson(a as Map<String, dynamic>))
            .toList(),
      );

  final bool isDoctor;
  final bool canAuthorize;
  final DoctorAccess? mine;
  final List<DoctorAccess> accesses;

  @override
  List<Object?> get props => [isDoctor, canAuthorize, mine, accesses];
}

/// Formulario firmado para subir un archivo directo a S3 (POST multipart).
class UploadTicket {
  const UploadTicket({
    required this.attachmentId,
    required this.url,
    required this.fields,
    required this.maxBytes,
  });

  factory UploadTicket.fromJson(Map<String, dynamic> j) => UploadTicket(
        attachmentId: j['attachmentId'] as String,
        url: j['url'] as String,
        fields: (j['fields'] as Map<String, dynamic>).map((k, v) => MapEntry(k, '$v')),
        maxBytes: j['maxBytes'] as int? ?? 10 * 1024 * 1024,
      );

  final String attachmentId;
  final String url;
  final Map<String, String> fields;
  final int maxBytes;
}

/// Historial de una organización en la vista del paciente o del tutor (HU-020).
class HistoryOrganization extends Equatable {
  const HistoryOrganization({
    required this.organizationId,
    required this.organizationName,
    required this.notes,
    this.nextToken,
  });

  factory HistoryOrganization.fromJson(Map<String, dynamic> j) => HistoryOrganization(
        organizationId: j['organizationId'] as String,
        organizationName: j['organizationName'] as String? ?? '',
        notes: (j['notes'] as List<dynamic>)
            .map((n) => ClinicalNote.fromJson(n as Map<String, dynamic>))
            .toList(),
        nextToken: j['nextToken'] as String?,
      );

  final String organizationId;
  final String organizationName;
  final List<ClinicalNote> notes;
  final String? nextToken;

  @override
  List<Object?> get props => [organizationId, notes, nextToken];
}

// ═════════════════════════ Épica 4 · signos vitales ═════════════════════════
const vitalOriginLabels = {
  'NURSE': 'Enfermería',
  'DOCTOR': 'Médico',
  'PATIENT': 'Autorregistro',
};

/// Tipo de medición con su unidad y rangos, tal como los define el servidor.
class VitalTypeInfo extends Equatable {
  const VitalTypeInfo({
    required this.type,
    required this.label,
    required this.unit,
    required this.technicalMin,
    required this.technicalMax,
    this.referenceMin,
    this.referenceMax,
    this.decimals = 0,
  });

  factory VitalTypeInfo.fromJson(Map<String, dynamic> j) {
    final technical = (j['technical'] as List<dynamic>).cast<num>();
    final reference = (j['reference'] as List<dynamic>? ?? const [null, null]);
    return VitalTypeInfo(
      type: j['type'] as String,
      label: j['label'] as String? ?? j['type'] as String,
      unit: j['unit'] as String? ?? '',
      technicalMin: technical[0].toDouble(),
      technicalMax: technical[1].toDouble(),
      referenceMin: (reference[0] as num?)?.toDouble(),
      referenceMax: (reference[1] as num?)?.toDouble(),
      decimals: j['decimals'] as int? ?? 0,
    );
  }

  final String type;
  final String label;
  final String unit;
  final double technicalMin;
  final double technicalMax;
  final double? referenceMin;
  final double? referenceMax;
  final int decimals;

  @override
  List<Object?> get props => [type];
}

class VitalMeasurement extends Equatable {
  const VitalMeasurement({
    required this.type,
    required this.label,
    required this.value,
    required this.unit,
    required this.outOfReference,
  });

  factory VitalMeasurement.fromJson(Map<String, dynamic> j) => VitalMeasurement(
        type: j['type'] as String,
        label: j['label'] as String? ?? j['type'] as String,
        value: (j['value'] as num).toDouble(),
        unit: j['unit'] as String? ?? '',
        outOfReference: j['outOfReference'] as bool? ?? false,
      );

  final String type;
  final String label;
  final double value;
  final String unit;
  final bool outOfReference;

  String get display =>
      '${value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toString()} $unit';

  @override
  List<Object?> get props => [type, value];
}

/// Una toma de signos vitales (HU-021, HU-022). Inmutable.
class VitalSigns extends Equatable {
  const VitalSigns({
    required this.vitalId,
    required this.organizationId,
    required this.origin,
    required this.measuredAt,
    required this.authorName,
    required this.measurements,
    this.note,
  });

  factory VitalSigns.fromJson(Map<String, dynamic> j) => VitalSigns(
        vitalId: j['vitalId'] as String,
        organizationId: j['organizationId'] as String? ?? '',
        origin: j['origin'] as String? ?? 'NURSE',
        measuredAt: _dt(j['measuredAt']) ?? DateTime.now(),
        authorName: j['authorName'] as String? ?? '',
        note: j['note'] as String?,
        measurements: (j['measurements'] as List<dynamic>? ?? [])
            .map((m) => VitalMeasurement.fromJson(m as Map<String, dynamic>))
            .toList(),
      );

  final String vitalId;
  final String organizationId;
  final String origin;
  final DateTime measuredAt;
  final String authorName;
  final String? note;
  final List<VitalMeasurement> measurements;

  VitalMeasurement? value(String type) =>
      measurements.where((m) => m.type == type).firstOrNull;

  @override
  List<Object?> get props => [vitalId];
}

class OrganizationVitals extends Equatable {
  const OrganizationVitals({
    required this.organizationId,
    required this.organizationName,
    required this.vitals,
  });

  factory OrganizationVitals.fromJson(Map<String, dynamic> j) => OrganizationVitals(
        organizationId: j['organizationId'] as String,
        organizationName: j['organizationName'] as String? ?? '',
        vitals: (j['vitals'] as List<dynamic>)
            .map((v) => VitalSigns.fromJson(v as Map<String, dynamic>))
            .toList(),
      );

  final String organizationId;
  final String organizationName;
  final List<VitalSigns> vitals;

  @override
  List<Object?> get props => [organizationId, vitals];
}
