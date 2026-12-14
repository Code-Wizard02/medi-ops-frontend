import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/membership.dart';

/// Lo que hace una persona en la clínica (rol operativo), con lo que puede ver.
typedef TeamArea = ({String label, IconData icon, String detail});

const teamAreaOrder = ['DOCTOR', 'NURSE', 'RECEPTIONIST', 'NONE'];

const Map<String, TeamArea> teamAreas = {
  'DOCTOR': (
    label: 'Medicina',
    icon: Icons.medical_services_outlined,
    detail: 'Atiende: agenda, expedientes y recetas',
  ),
  'NURSE': (
    label: 'Enfermería',
    icon: Icons.monitor_heart_outlined,
    detail: 'Signos vitales y apoyo en consulta',
  ),
  'RECEPTIONIST': (
    label: 'Recepción',
    icon: Icons.edit_calendar_outlined,
    detail: 'Agenda y registro de pacientes, sin expedientes',
  ),
  'NONE': (
    label: 'Sólo administra',
    icon: Icons.work_outline_rounded,
    detail: 'Equipo, servicios, pagos e indicadores',
  ),
};

/// Permisos (rol de gobierno), de menos a más.
const teamPermissionOrder = ['MEMBER', 'ADMIN', 'OWNER'];

const Map<String, ({String label, String detail})> teamPermissions = {
  'MEMBER': (label: 'Integrante', detail: 'Usa MediOps según su área.'),
  'ADMIN': (
    label: 'Administración',
    detail: 'Además invita, cambia permisos y configura la clínica.',
  ),
  'OWNER': (
    label: 'Titular',
    detail: 'Como administración, y responde por la clínica. Sólo otra titular puede cambiarla.',
  ),
};

String teamAreaLabel(String role) => teamAreas[role]?.label ?? 'Sin área';

/// «Medicina · Administración»: el área y, si no es integrante, sus permisos.
String memberSummary(Membership m) => [
  teamAreaLabel(m.operationalRole),
  if (m.governanceRole != 'MEMBER') teamPermissions[m.governanceRole]?.label ?? 'Integrante',
].join(' · ');

/// Entró hace menos de una semana.
bool isNewMember(Membership m, DateTime now) =>
    m.status == 'ACTIVE' && now.difference(m.joinedAt).inDays < 7;

/// Enlace para compartir la invitación. En la web, el del sitio; en el teléfono sólo si la
/// compilación trae `WEB_APP_URL` (si no, la invitación llega sólo por correo).
String? invitationLink(String token, {String? webOrigin}) {
  const configured = String.fromEnvironment('WEB_APP_URL');
  final origin = webOrigin ?? (kIsWeb ? Uri.base.origin : configured);
  if (origin.isEmpty) return null;
  final base = origin.endsWith('/') ? origin.substring(0, origin.length - 1) : origin;
  return '$base/#/invitaciones/$token';
}

const _months = [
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

/// «20 nov 2026».
String teamDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
