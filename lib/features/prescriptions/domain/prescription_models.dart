import '../../../core/errors/failure.dart';

/// Recetas informativas (Épica 7, HU-038..HU-040, Patrones §9.15, D-16).

class PrescriptionFailure extends Failure {
  const PrescriptionFailure(super.message, {this.code});

  /// [code] cuando la petición no llegó al servidor (sin internet).
  static const offline = 'SIN_CONEXION';

  final String? code;

  @override
  List<Object?> get props => [message, code];
}

class MedicationLine {
  const MedicationLine({
    required this.name,
    required this.dose,
    required this.frequency,
    this.presentation = '',
    this.route = '',
    this.duration = '',
  });

  factory MedicationLine.fromJson(Map<String, dynamic> j) => MedicationLine(
    name: j['name'] as String? ?? '',
    dose: j['dose'] as String? ?? '',
    frequency: j['frequency'] as String? ?? '',
    presentation: j['presentation'] as String? ?? '',
    route: j['route'] as String? ?? '',
    duration: j['duration'] as String? ?? '',
  );

  final String name;
  final String presentation;
  final String dose;
  final String route;
  final String frequency;
  final String duration;

  Map<String, dynamic> toJson() => {
    'name': name,
    'dose': dose,
    'frequency': frequency,
    if (presentation.isNotEmpty) 'presentation': presentation,
    if (route.isNotEmpty) 'route': route,
    if (duration.isNotEmpty) 'duration': duration,
  };

  /// «Paracetamol 500 mg · 1 tableta · Oral · Cada 8 horas · 5 días».
  String get summary => [
    [name, presentation].where((s) => s.isNotEmpty).join(' '),
    dose,
    route,
    frequency,
    duration,
  ].where((s) => s.trim().isNotEmpty).join(' · ');
}

class Prescription {
  const Prescription({
    required this.prescriptionId,
    required this.patientId,
    required this.patientName,
    required this.organizationId,
    required this.organizationName,
    required this.doctorUserId,
    required this.doctorName,
    required this.doctorLicense,
    required this.code,
    required this.issuedAt,
    required this.status,
    required this.medications,
    required this.instructions,
    required this.legend,
    this.cancelledAt,
    this.cancelReason,
  });

  factory Prescription.fromJson(Map<String, dynamic> j) => Prescription(
    prescriptionId: j['prescriptionId'] as String,
    patientId: j['patientId'] as String? ?? '',
    patientName: j['patientName'] as String? ?? '',
    organizationId: j['organizationId'] as String? ?? '',
    organizationName: j['organizationName'] as String? ?? '',
    doctorUserId: j['doctorUserId'] as String? ?? '',
    doctorName: j['doctorName'] as String? ?? '',
    doctorLicense: j['doctorLicense'] as String? ?? '',
    code: j['code'] as String? ?? '',
    issuedAt: DateTime.tryParse(j['issuedAt'] as String? ?? '')?.toLocal(),
    status: j['status'] as String? ?? 'EMITTED',
    medications: [
      for (final m in j['medications'] as List<dynamic>? ?? const [])
        MedicationLine.fromJson(m as Map<String, dynamic>),
    ],
    instructions: j['instructions'] as String? ?? '',
    legend: j['legend'] as String? ?? '',
    cancelledAt: DateTime.tryParse(j['cancelledAt'] as String? ?? '')?.toLocal(),
    cancelReason: j['cancelReason'] as String?,
  );

  final String prescriptionId;
  final String patientId;
  final String patientName;
  final String organizationId;
  final String organizationName;
  final String doctorUserId;
  final String doctorName;
  final String doctorLicense;
  final String code;
  final DateTime? issuedAt;
  final String status;
  final List<MedicationLine> medications;
  final String instructions;
  final String legend;
  final DateTime? cancelledAt;
  final String? cancelReason;

  bool get isCancelled => status == 'CANCELLED';

  String get doctorLabel => doctorName.isEmpty ? 'Médico' : doctorName;
}

class PrescriptionEvent {
  const PrescriptionEvent({required this.action, this.at, this.reason});

  factory PrescriptionEvent.fromJson(Map<String, dynamic> j) => PrescriptionEvent(
    action: j['action'] as String? ?? '',
    at: DateTime.tryParse(j['at'] as String? ?? '')?.toLocal(),
    reason: j['reason'] as String?,
  );

  final String action;
  final DateTime? at;
  final String? reason;
}

class PrescriptionPage {
  const PrescriptionPage(this.items, this.nextToken);

  final List<Prescription> items;
  final String? nextToken;
}

/// Recetas del paciente o del representado en una organización (HU-039).
class SubjectPrescriptionGroup {
  const SubjectPrescriptionGroup({
    required this.organizationId,
    required this.organizationName,
    required this.prescriptions,
  });

  final String organizationId;
  final String organizationName;
  final List<Prescription> prescriptions;
}

/// Lo único que ve quien verifica sin sesión (§9.15): sin paciente ni medicamentos.
class PublicVerification {
  const PublicVerification({
    required this.code,
    required this.status,
    required this.doctorName,
    required this.doctorLicense,
    required this.organizationName,
    required this.legend,
    this.issuedAt,
  });

  factory PublicVerification.fromJson(Map<String, dynamic> j) => PublicVerification(
    code: j['code'] as String? ?? '',
    status: j['status'] as String? ?? '',
    issuedAt: DateTime.tryParse(j['issuedAt'] as String? ?? '')?.toLocal(),
    doctorName: j['doctorName'] as String? ?? '',
    doctorLicense: j['doctorLicense'] as String? ?? '',
    organizationName: j['organizationName'] as String? ?? '',
    legend: j['legend'] as String? ?? '',
  );

  final String code;
  final String status;
  final DateTime? issuedAt;
  final String doctorName;
  final String doctorLicense;
  final String organizationName;
  final String legend;

  bool get isCancelled => status == 'CANCELLED';
}

String formatDateTime(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}
