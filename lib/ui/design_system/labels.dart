import 'tokens/ui_tone.dart';

/// Etiquetas legibles para los valores del servidor.
///
/// Regla: la UI nunca muestra enums (ACTIVE, NURSE...), ids (org_..., pat_...) ni
/// códigos internos (HU-..., D-...). Lenguaje neutro: los roles se nombran por el
/// área, no por la persona. Los estados llevan el tono con que se pintan en un
/// `UiStatusChip`.
typedef UiStatusLabel = (String label, UiTone tone);

const Map<String, String> governanceRoleLabels = {
  'OWNER': 'Titular',
  'ADMIN': 'Administración',
  'MEMBER': 'Integrante',
};

const Map<String, String> operationalRoleLabels = {
  'DOCTOR': 'Medicina',
  'NURSE': 'Enfermería',
  'RECEPTIONIST': 'Recepción',
};

const Map<String, UiStatusLabel> membershipStatusInfo = {
  'ACTIVE': ('Activa', UiTone.success),
  'PENDING': ('Pendiente', UiTone.warning),
  'SUSPENDED': ('Suspendida', UiTone.error),
  'REVOKED': ('Revocada', UiTone.neutral),
};

const Map<String, UiStatusLabel> appointmentStatusInfo = {
  'PENDING_PAYMENT': ('Pago pendiente', UiTone.warning),
  'SCHEDULED': ('Agendada', UiTone.info),
  'CONFIRMED': ('Confirmada', UiTone.success),
  'IN_ROOM': ('En sala', UiTone.brand),
  'ATTENDED': ('Atendida', UiTone.neutral),
  'CANCELLED': ('Cancelada', UiTone.neutral),
  'NO_SHOW': ('No asistió', UiTone.error),
};

const Map<String, UiStatusLabel> accessStatusInfo = {
  'ACTIVE': ('Vigente', UiTone.success),
  'PENDING': ('En espera', UiTone.warning),
  'REVOKED': ('Revocado', UiTone.error),
  'EXPIRED': ('Vencido', UiTone.neutral),
  'NONE': ('Sin acceso', UiTone.neutral),
};

const Map<String, UiStatusLabel> alertStatusInfo = {
  'OPEN': ('Abierta', UiTone.error),
  'ACKNOWLEDGED': ('En atención', UiTone.warning),
  'CLOSED': ('Cerrada', UiTone.neutral),
};

const Map<String, UiStatusLabel> paymentStatusInfo = {
  'PENDING': ('Pendiente', UiTone.warning),
  'PROCESSING': ('Procesando', UiTone.info),
  'SUCCEEDED': ('Pagado', UiTone.success),
  'FAILED': ('Rechazado', UiTone.error),
  'REFUNDED': ('Reembolsado', UiTone.neutral),
};

const Map<String, String> vitalsSourceLabels = {
  'NURSE': 'Enfermería',
  'DOCTOR': 'Medicina',
  'PATIENT': 'Registrado por el paciente',
};

/// Nombre de rol completo para una membresía: «Administración · Medicina».
/// Con rol de gobierno `MEMBER` (o vacío) y sin rol operativo devuelve «Integrante».
String rolLegible(String? governance, String? operational) {
  final parts = <String>[
    if (governance != null && governance != 'MEMBER') ?governanceRoleLabels[governance],
    if (operational != null && operational.isNotEmpty) ?operationalRoleLabels[operational],
  ];
  return parts.isEmpty ? governanceRoleLabels['MEMBER']! : parts.join(' · ');
}

final _startsWithLetter = RegExp(r'^[A-Za-zÁÉÍÓÚÑáéíóúñ]');

/// Iniciales para el avatar: «Ana Expediente QA-MANUAL» → «AE».
/// Ignora las palabras que no empiezan con letra.
String iniciales(String name) => name
    .split(RegExp(r'\s+'))
    .where(_startsWithLetter.hasMatch)
    .take(2)
    .map((p) => p[0].toUpperCase())
    .join();
