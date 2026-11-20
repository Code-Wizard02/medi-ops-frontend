import 'package:equatable/equatable.dart';

import '../../../core/errors/failure.dart';

/// Capacidades administrativas de pacientes (backend: capabilities.py).
abstract class PatientCaps {
  static const read = 'patients.read';
  static const write = 'patients.write';
  static const manage = 'patients.manage';
}

/// Error de la API de pacientes con su código estable y extensiones RFC 7807.
class PatientsFailure extends Failure {
  const PatientsFailure(super.message, {this.code, this.extra = const {}});

  final String? code;
  final Map<String, dynamic> extra;

  @override
  List<Object?> get props => [message, code];
}

DateTime _date(dynamic v) => DateTime.tryParse(v as String? ?? '') ?? DateTime(1900);

class PatientDocument extends Equatable {
  const PatientDocument(this.type, this.number);

  factory PatientDocument.fromJson(Map<String, dynamic> j) =>
      PatientDocument(j['type'] as String? ?? '', j['number'] as String? ?? '');

  final String type;
  final String number;

  @override
  List<Object?> get props => [type, number];
}

/// Fila de listado o búsqueda (HU-009, HU-010, HU-010a).
class PatientSummary extends Equatable {
  const PatientSummary({
    required this.patientId,
    required this.fullName,
    required this.birthDate,
    required this.status,
    this.document,
  });

  factory PatientSummary.fromJson(Map<String, dynamic> j) => PatientSummary(
        patientId: j['patientId'] as String,
        fullName: j['fullName'] as String? ?? '',
        birthDate: _date(j['birthDate']),
        status: j['status'] as String? ?? 'ACTIVE',
        document: j['document'] is Map<String, dynamic>
            ? PatientDocument.fromJson(j['document'] as Map<String, dynamic>)
            : null,
      );

  final String patientId;
  final String fullName;
  final DateTime birthDate;
  final String status;
  final PatientDocument? document;

  @override
  List<Object?> get props => [patientId, fullName, birthDate, status, document];
}

/// Ficha administrativa (HU-009a). Los contactos sólo llegan a quien puede escribir.
class Patient extends Equatable {
  const Patient({
    required this.patientId,
    required this.fullName,
    required this.birthDate,
    required this.version,
    required this.hasLinkedAccount,
    this.sex,
    this.document,
    this.phone,
    this.email,
    this.address,
    this.phoneVerified = false,
    this.emailVerified = false,
    this.contactsVisible = false,
  });

  factory Patient.fromJson(Map<String, dynamic> j) => Patient(
        patientId: j['patientId'] as String,
        fullName: j['fullName'] as String? ?? '',
        birthDate: _date(j['birthDate']),
        version: j['version'] as int? ?? 1,
        hasLinkedAccount: j['hasLinkedAccount'] as bool? ?? false,
        sex: j['sex'] as String?,
        document: j['document'] is Map<String, dynamic>
            ? PatientDocument.fromJson(j['document'] as Map<String, dynamic>)
            : null,
        phone: j['phone'] as String?,
        email: j['email'] as String?,
        address: j['address'] as String?,
        phoneVerified: j['phoneVerified'] as bool? ?? false,
        emailVerified: j['emailVerified'] as bool? ?? false,
        contactsVisible: j.containsKey('phone'),
      );

  final String patientId;
  final String fullName;
  final DateTime birthDate;
  final int version;
  final bool hasLinkedAccount;
  final String? sex;
  final PatientDocument? document;
  final String? phone;
  final String? email;
  final String? address;
  final bool phoneVerified;
  final bool emailVerified;
  final bool contactsVisible;

  @override
  List<Object?> get props => [
        patientId,
        fullName,
        birthDate,
        version,
        hasLinkedAccount,
        sex,
        document,
        phone,
        email,
        address,
        phoneVerified,
        emailVerified,
        contactsVisible,
      ];
}

class EnrollmentInfo extends Equatable {
  const EnrollmentInfo({required this.status, this.reason, this.createdAt});

  factory EnrollmentInfo.fromJson(Map<String, dynamic> j) => EnrollmentInfo(
        status: j['status'] as String? ?? 'ACTIVE',
        reason: j['reason'] as String?,
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
      );

  final String status;
  final String? reason;
  final DateTime? createdAt;

  bool get isActive => status == 'ACTIVE';

  @override
  List<Object?> get props => [status, reason];
}

/// Permisos puntuales de la representación (HU-012a).
const guardianPermissionLabels = {
  'viewAppointments': 'Ver citas',
  'manageAppointments': 'Gestionar citas',
  'viewHistory': 'Ver historial',
  'viewPrescriptions': 'Ver recetas',
  'receiveNotifications': 'Recibir notificaciones',
  'approveDoctorAccess': 'Aprobar acceso médico',
  'recordVitals': 'Registrar signos vitales',
  'raisePanicAlert': 'Activar botón de pánico',
};

const guardianStatusLabels = {
  'PENDING': 'Pendiente',
  'ACTIVE': 'Activa',
  'REVOKED': 'Revocada',
  'EXPIRED': 'Vencida',
};

const relationTypeLabels = {
  'PADRE_MADRE': 'Padre o madre',
  'TUTOR_LEGAL': 'Tutor legal',
  'CONYUGE': 'Cónyuge',
  'HIJO_HIJA': 'Hijo o hija',
  'OTRO': 'Otro',
};

class Guardian extends Equatable {
  const Guardian({
    required this.patientId,
    required this.guardianUserId,
    required this.guardianName,
    required this.guardianEmail,
    required this.patientName,
    required this.relationType,
    required this.status,
    required this.permissions,
    required this.enabledActions,
    required this.since,
    this.validUntil,
    this.evidence = '',
  });

  factory Guardian.fromJson(Map<String, dynamic> j) => Guardian(
        patientId: j['patientId'] as String? ?? '',
        guardianUserId: j['guardianUserId'] as String? ?? '',
        guardianName: j['guardianName'] as String? ?? '',
        guardianEmail: j['guardianEmail'] as String? ?? '',
        patientName: j['patientName'] as String? ?? '',
        relationType: j['relationType'] as String? ?? 'OTRO',
        status: j['status'] as String? ?? 'PENDING',
        permissions: (j['permissions'] as Map<String, dynamic>? ?? {})
            .map((k, v) => MapEntry(k, v == true)),
        enabledActions: (j['enabledActions'] as List<dynamic>? ?? [])
            .map((e) => e as String)
            .toList(),
        since: _date(j['since']),
        validUntil: DateTime.tryParse(j['validUntil'] as String? ?? ''),
        evidence: j['evidence'] as String? ?? '',
      );

  final String patientId;
  final String guardianUserId;
  final String guardianName;
  final String guardianEmail;
  final String patientName;
  final String relationType;
  final String status;
  final Map<String, bool> permissions;
  final List<String> enabledActions;
  final DateTime since;
  final DateTime? validUntil;
  final String evidence;

  @override
  List<Object?> get props =>
      [guardianUserId, status, permissions, enabledActions, validUntil, since, evidence];
}

class GuardianEvent {
  const GuardianEvent({
    required this.action,
    required this.actor,
    required this.actorName,
    required this.status,
    required this.reason,
    required this.at,
  });

  factory GuardianEvent.fromJson(Map<String, dynamic> j) => GuardianEvent(
        action: j['action'] as String? ?? '',
        actor: j['actor'] as String? ?? '',
        actorName: j['actorName'] as String? ?? '',
        status: j['status'] as String? ?? '',
        reason: j['reason'] as String? ?? '',
        at: _date(j['at']),
      );

  final String action;
  final String actor;
  final String actorName;
  final String status;
  final String reason;
  final DateTime at;
}

class PatientRecord extends Equatable {
  const PatientRecord({
    required this.patient,
    required this.enrollment,
    required this.guardians,
    required this.capabilities,
  });

  factory PatientRecord.fromJson(Map<String, dynamic> j) => PatientRecord(
        patient: Patient.fromJson(j['patient'] as Map<String, dynamic>),
        enrollment: EnrollmentInfo.fromJson(j['enrollment'] as Map<String, dynamic>),
        guardians: (j['guardians'] as List<dynamic>? ?? [])
            .map((g) => Guardian.fromJson(g as Map<String, dynamic>))
            .toList(),
        capabilities: (j['capabilities'] as List<dynamic>? ?? [])
            .map((c) => c as String)
            .toSet(),
      );

  final Patient patient;
  final EnrollmentInfo enrollment;
  final List<Guardian> guardians;
  final Set<String> capabilities;

  bool can(String capability) => capabilities.contains(capability);

  @override
  List<Object?> get props => [patient, enrollment, guardians, capabilities];
}

class DuplicateCandidate {
  const DuplicateCandidate({
    required this.patientId,
    required this.fullName,
    required this.birthDate,
    required this.reasons,
  });

  factory DuplicateCandidate.fromJson(Map<String, dynamic> j) => DuplicateCandidate(
        patientId: j['patientId'] as String,
        fullName: j['fullName'] as String? ?? '',
        birthDate: _date(j['birthDate']),
        reasons: (j['reasons'] as List<dynamic>? ?? []).map((e) => e as String).toList(),
      );

  final String patientId;
  final String fullName;
  final DateTime birthDate;
  final List<String> reasons;
}

class MyPatient {
  const MyPatient({required this.patient, required this.guardians});

  factory MyPatient.fromJson(Map<String, dynamic> j) => MyPatient(
        patient: Patient.fromJson(j['patient'] as Map<String, dynamic>),
        guardians: (j['guardians'] as List<dynamic>? ?? [])
            .map((g) => Guardian.fromJson(g as Map<String, dynamic>))
            .toList(),
      );

  final Patient patient;
  final List<Guardian> guardians;
}

/// Datos de alta (HU-008).
class NewPatient {
  const NewPatient({
    required this.fullName,
    required this.birthDate,
    this.sex,
    this.documentType,
    this.documentNumber,
    this.phone,
    this.email,
    this.address,
  });

  final String fullName;
  final String birthDate;
  final String? sex;
  final String? documentType;
  final String? documentNumber;
  final String? phone;
  final String? email;
  final String? address;

  Map<String, dynamic> toJson({bool allowDuplicate = false}) => {
        'fullName': fullName,
        'birthDate': birthDate,
        if (sex != null) 'sex': sex,
        if (documentType != null && (documentNumber ?? '').isNotEmpty)
          'document': {'type': documentType, 'number': documentNumber},
        if ((phone ?? '').isNotEmpty) 'phone': phone,
        if ((email ?? '').isNotEmpty) 'email': email,
        if ((address ?? '').isNotEmpty) 'address': address,
        if (allowDuplicate) 'allowDuplicate': true,
      };
}

String formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

int ageOf(DateTime birth) {
  final now = DateTime.now();
  var age = now.year - birth.year;
  if (now.month < birth.month || (now.month == birth.month && now.day < birth.day)) {
    age--;
  }
  return age;
}
