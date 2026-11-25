import 'package:equatable/equatable.dart';

import 'patient_models.dart';

/// Etiquetas en español para el tipo de organización en el directorio (HU-008d).
const organizationTypeLabels = {
  'SOLO_PRACTICE': 'Consultorio independiente',
  'CLINIC': 'Clínica',
  'MEDICAL_CENTER': 'Centro médico',
};

String organizationTypeLabel(String type) =>
    organizationTypeLabels[type] ?? type;

/// Estados de una solicitud de alta de paciente a una organización (HU-008d, AP-142..146).
abstract class JoinRequestStatus {
  static const pending = 'PENDING';
  static const approved = 'APPROVED';
  static const rejected = 'REJECTED';
  static const cancelled = 'CANCELLED';
}

const joinRequestStatusLabels = {
  JoinRequestStatus.pending: 'Pendiente',
  JoinRequestStatus.approved: 'Aprobada',
  JoinRequestStatus.rejected: 'Rechazada',
  JoinRequestStatus.cancelled: 'Cancelada',
};

String joinRequestStatusLabel(String status) =>
    joinRequestStatusLabels[status] ?? status;

/// Organización visible en el directorio público (`GET /organizations/directory`, AP-140).
class DirectoryOrganization extends Equatable {
  const DirectoryOrganization({
    required this.organizationId,
    required this.name,
    required this.type,
    this.city,
  });

  factory DirectoryOrganization.fromJson(Map<String, dynamic> j) =>
      DirectoryOrganization(
        organizationId: j['organizationId'] as String? ?? '',
        name: j['name'] as String? ?? '',
        type: j['type'] as String? ?? '',
        city: j['city'] as String?,
      );

  final String organizationId;
  final String name;
  final String type;
  final String? city;

  String get displayName => name.isNotEmpty ? name : organizationId;

  @override
  List<Object?> get props => [organizationId, name, type, city];
}

/// Respuesta de `PUT /organizations/{o}/directory` (HU-008d, AP-141).
class DirectorySettingsResult extends Equatable {
  const DirectorySettingsResult({
    required this.organizationId,
    required this.inDirectory,
    this.city,
    this.indexedSuffixes = 0,
  });

  factory DirectorySettingsResult.fromJson(Map<String, dynamic> j) =>
      DirectorySettingsResult(
        organizationId: j['organizationId'] as String? ?? '',
        inDirectory: j['inDirectory'] as bool? ?? false,
        city: j['city'] as String?,
        indexedSuffixes: j['indexedSuffixes'] as int? ?? 0,
      );

  final String organizationId;
  final bool inDirectory;
  final String? city;
  final int indexedSuffixes;

  @override
  List<Object?> get props => [organizationId, inDirectory, city, indexedSuffixes];
}

/// Vista de solicitud de alta de paciente (`JoinRequestView`, HU-008d, AP-142..146).
class PatientJoinRequest extends Equatable {
  const PatientJoinRequest({
    required this.organizationId,
    this.organizationName,
    required this.userId,
    required this.fullName,
    required this.birthDate,
    this.phone,
    this.email,
    this.documentType,
    this.documentNumber,
    this.reason,
    required this.status,
    this.resolutionReason,
    this.resolvedBy,
    this.resolvedAt,
    this.patientId,
    this.createdAt,
    this.updatedAt,
  });

  factory PatientJoinRequest.fromJson(Map<String, dynamic> j) =>
      PatientJoinRequest(
        organizationId: j['organizationId'] as String? ?? '',
        organizationName: j['organizationName'] as String?,
        userId: j['userId'] as String? ?? '',
        fullName: j['fullName'] as String? ?? '',
        birthDate: j['birthDate'] as String? ?? '',
        phone: j['phone'] as String?,
        email: j['email'] as String?,
        documentType: j['documentType'] as String?,
        documentNumber: j['documentNumber'] as String?,
        reason: j['reason'] as String?,
        status: j['status'] as String? ?? JoinRequestStatus.pending,
        resolutionReason: j['resolutionReason'] as String?,
        resolvedBy: j['resolvedBy'] as String?,
        resolvedAt: DateTime.tryParse(j['resolvedAt'] as String? ?? ''),
        patientId: j['patientId'] as String?,
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
        updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? ''),
      );

  final String organizationId;
  final String? organizationName;
  final String userId;
  final String fullName;
  final String birthDate;
  final String? phone;
  final String? email;
  final String? documentType;
  final String? documentNumber;
  final String? reason;
  final String status;
  final String? resolutionReason;
  final String? resolvedBy;
  final DateTime? resolvedAt;
  final String? patientId;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isPending => status == JoinRequestStatus.pending;
  bool get isApproved => status == JoinRequestStatus.approved;
  bool get isRejected => status == JoinRequestStatus.rejected;
  bool get isCancelled => status == JoinRequestStatus.cancelled;

  String get displayOrganizationName =>
      (organizationName != null && organizationName!.isNotEmpty)
          ? organizationName!
          : organizationId;

  String get formattedBirthDate {
    final parsed = DateTime.tryParse(birthDate);
    return parsed != null ? formatDate(parsed) : birthDate;
  }

  String? get formattedDocument {
    final num = documentNumber?.trim();
    if (num == null || num.isEmpty) return null;
    final type = documentType?.trim();
    return (type != null && type.isNotEmpty) ? '$type $num' : num;
  }

  @override
  List<Object?> get props => [
        organizationId,
        organizationName,
        userId,
        fullName,
        birthDate,
        phone,
        email,
        documentType,
        documentNumber,
        reason,
        status,
        resolutionReason,
        resolvedBy,
        resolvedAt,
        patientId,
        createdAt,
        updatedAt,
      ];
}

/// Cuerpo de `POST /users/me/organization-requests` (HU-008d, AP-142).
class CreateJoinRequestInput extends Equatable {
  const CreateJoinRequestInput({
    required this.organizationId,
    required this.fullName,
    required this.birthDate,
    this.phone,
    this.email,
    this.documentType,
    this.documentNumber,
    this.reason,
  });

  final String organizationId;
  final String fullName;
  final String birthDate;
  final String? phone;
  final String? email;
  final String? documentType;
  final String? documentNumber;
  final String? reason;

  Map<String, dynamic> toJson() {
    String? clean(String? v) {
      final t = v?.trim();
      return (t == null || t.isEmpty) ? null : t;
    }

    final docNum = clean(documentNumber);
    final docType = clean(documentType);

    return {
      'organizationId': organizationId,
      'fullName': fullName.trim(),
      'birthDate': birthDate.trim(),
      if (clean(phone) != null) 'phone': clean(phone),
      if (clean(email) != null) 'email': clean(email),
      if (docType != null && docNum != null) ...{
        'documentType': docType,
        'documentNumber': docNum,
      },
      if (clean(reason) != null) 'reason': clean(reason),
    };
  }

  @override
  List<Object?> get props => [
        organizationId,
        fullName,
        birthDate,
        phone,
        email,
        documentType,
        documentNumber,
        reason,
      ];
}

/// Cuerpo opcional de `POST /organizations/{o}/patient-join-requests/{u}/approve` (AP-145).
class ApproveJoinRequestInput extends Equatable {
  const ApproveJoinRequestInput({
    this.existingPatientId,
    this.documentType,
    this.documentNumber,
  });

  final String? existingPatientId;
  final String? documentType;
  final String? documentNumber;

  Map<String, dynamic> toJson() {
    String? clean(String? v) {
      final t = v?.trim();
      return (t == null || t.isEmpty) ? null : t;
    }

    final existing = clean(existingPatientId);
    final docType = clean(documentType);
    final docNum = clean(documentNumber);

    return {
      'existingPatientId': ?existing,
      if (docType != null && docNum != null) ...{
        'documentType': docType,
        'documentNumber': docNum,
      },
    };
  }

  @override
  List<Object?> get props => [existingPatientId, documentType, documentNumber];
}

/// Resultado de `POST /organizations/{o}/patient-join-requests/{u}/approve` (HU-008d, AP-145).
class ApproveJoinRequestResult extends Equatable {
  const ApproveJoinRequestResult({
    required this.request,
    required this.patientId,
    this.duplicateCandidates = const [],
  });

  factory ApproveJoinRequestResult.fromJson(Map<String, dynamic> j) =>
      ApproveJoinRequestResult(
        request: PatientJoinRequest.fromJson(
          j['request'] as Map<String, dynamic>? ?? const {},
        ),
        patientId: j['patientId'] as String? ?? '',
        duplicateCandidates:
            (j['duplicateCandidates'] as List<dynamic>? ?? const [])
                .whereType<Map<String, dynamic>>()
                .map(DuplicateCandidate.fromJson)
                .toList(),
      );

  final PatientJoinRequest request;
  final String patientId;
  final List<DuplicateCandidate> duplicateCandidates;

  @override
  List<Object?> get props => [request, patientId, duplicateCandidates];
}
