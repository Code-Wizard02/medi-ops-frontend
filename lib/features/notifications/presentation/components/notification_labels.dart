import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../../../ui/design_system/design_system.dart';
import '../../domain/notifications_models.dart';

/// Textos de la etapa 25 (Notificaciones): qué se avisó, cómo le fue y cuándo, en palabras.
/// Nunca muestran códigos del proveedor ni identificadores.

/// Qué se avisó, como título de una fila («Recordatorio de la cita»).
const _avisos = {
  'APPOINTMENT_BOOKED': 'Cita agendada',
  'APPOINTMENT_RESCHEDULED': 'Cita reprogramada',
  'APPOINTMENT_CANCELLED': 'Cita cancelada',
  'APPOINTMENT_CONFIRMED': 'Cita confirmada',
  'APPOINTMENT_REMINDER': 'Recordatorio de la cita',
  'REFERRAL_REQUESTED': 'Interconsulta solicitada',
  'REFERRAL_RESPONDED': 'Interconsulta respondida',
  'PRESCRIPTION_EMITTED': 'Receta emitida',
  'PANIC_ALERT_RAISED': 'Alerta de pánico',
  'CONTACT_VERIFICATION': 'Código para verificar un contacto',
  'STAFF_INVITATION': 'Invitación al equipo',
  'ACCESS_REQUESTED': 'Solicitud para ver un expediente',
  'ACCESS_RESOLVED': 'Respuesta a una solicitud de expediente',
};

String avisoTitle(String template) => _avisos[template] ?? 'Aviso';

/// En los avisos de una cita la fila del recordatorio se llama sólo «Recordatorio».
String avisoTitleInAppointment(String template) =>
    template == 'APPOINTMENT_REMINDER' ? 'Recordatorio' : avisoTitle(template);

/// Avisos que van a alguien del equipo (no al paciente).
const staffTemplates = {
  'REFERRAL_REQUESTED',
  'REFERRAL_RESPONDED',
  'PANIC_ALERT_RAISED',
  'STAFF_INVITATION',
};

IconData avisoIcon(String template) => switch (template) {
  'APPOINTMENT_BOOKED' => Icons.event_available_outlined,
  'APPOINTMENT_RESCHEDULED' => Icons.edit_calendar_outlined,
  'APPOINTMENT_CANCELLED' => Icons.event_busy_outlined,
  'APPOINTMENT_CONFIRMED' => Icons.event_available_outlined,
  'APPOINTMENT_REMINDER' => Icons.notifications_active_outlined,
  'REFERRAL_REQUESTED' || 'REFERRAL_RESPONDED' => Icons.forum_outlined,
  'PRESCRIPTION_EMITTED' => Icons.medication_outlined,
  'PANIC_ALERT_RAISED' => Icons.notification_important_outlined,
  _ => Icons.notifications_none_rounded,
};

IconData channelIcon(String channel) =>
    channel == 'WHATSAPP' ? CupertinoIcons.chat_bubble : Icons.mail_outline_rounded;

/// «correo» o «WhatsApp», para frases («Por correo»).
String channelWord(String channel) => channel == 'WHATSAPP' ? 'WhatsApp' : 'correo';

/// «Correo» o «WhatsApp», como dato.
String channelName(String channel) => channel == 'WHATSAPP' ? 'WhatsApp' : 'Correo';

/// Cómo le fue a un envío, en palabras. El correo sólo llega a «Enviado»: no informa entrega.
const deliveryStatusInfo = <String, UiStatusLabel>{
  'PENDING': ('Por enviar', UiTone.warning),
  'SENDING': ('Enviando', UiTone.info),
  'SENT': ('Enviado', UiTone.info),
  'DELIVERED': ('Entregado', UiTone.success),
  'READ': ('Leído', UiTone.success),
  'FAILED': ('No se pudo enviar', UiTone.error),
  'SKIPPED': ('No se envió', UiTone.neutral),
};

UiStatusLabel deliveryStatus(String status) =>
    deliveryStatusInfo[status] ?? ('Por enviar', UiTone.warning);

/// Estados que se pueden elegir en los filtros («Enviando» dura segundos).
const filterStatuses = ['PENDING', 'SENT', 'DELIVERED', 'READ', 'FAILED', 'SKIPPED'];

/// Ya salió y no falló: le llegó o al menos se envió.
bool deliveryWentOut(String status) => const {'SENT', 'DELIVERED', 'READ'}.contains(status);

/// Por qué no llegó y qué puede hacer la clínica, en palabras (nunca el código).
class DeliveryReason {
  const DeliveryReason(this.why, [this.todo, this.toRecord = false]);

  final String why;
  final String? todo;

  /// Lo que falta está en la ficha del paciente («Ir a su ficha»).
  final bool toRecord;
}

/// [emailArrived]: el mismo aviso sí salió por correo (sólo para fallos de WhatsApp).
DeliveryReason? deliveryReason(NotificationLogItem n, {bool emailArrived = false}) {
  final error = (n.error ?? '').trim();
  final staff = staffTemplates.contains(n.template);
  final also = emailArrived ? 'Por correo sí le llegó. ' : '';
  if (n.status == 'SKIPPED') {
    return switch (error) {
      'DESTINATARIO_NO_RESUELTO' when n.isWhatsapp => DeliveryReason(
        'No tiene un número de WhatsApp verificado.',
        staff ? null : 'Si quiere avisos por WhatsApp, que verifique su número en «Mis datos».',
      ),
      'DESTINATARIO_NO_RESUELTO' => DeliveryReason(
        staff ? 'No encontramos su correo.' : 'No tiene correo en su ficha.',
        staff ? null : 'Agrega su correo en su ficha para que le lleguen los siguientes avisos.',
        !staff,
      ),
      'REMITENTE_NO_CONFIGURADO' => const DeliveryReason(
        'El correo de la clínica aún no está listo para enviar avisos.',
        'Avisa a soporte.',
      ),
      'PROVEEDOR_WHATSAPP_NO_CONFIGURADO' => const DeliveryReason(
        'WhatsApp aún no está listo para enviar avisos.',
        'Avisa a soporte.',
      ),
      _ => const DeliveryReason('No había a dónde enviarlo.'),
    };
  }
  if (n.status != 'FAILED') return null;
  if (error == '131026') {
    return DeliveryReason(
      'Ese número no recibe mensajes de WhatsApp.',
      staff
          ? null
          : '${also}Pídele que revise su número de WhatsApp en «Mis datos»: los siguientes '
                'avisos usarán el nuevo.',
    );
  }
  final medio = n.isWhatsapp ? 'WhatsApp' : 'El servicio de correo';
  final why = n.attempts > 1
      ? '$medio no respondió. Lo intentamos ${n.attempts} veces.'
      : error.startsWith('PROVIDER')
      ? '$medio no lo entregó.'
      : 'El servicio no lo aceptó.';
  return DeliveryReason(why, '${also}Si se repite con otros pacientes, avisa a soporte.');
}

// ───────────────────────────── fechas ─────────────────────────────

const _weekdays = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _weekdaysShort = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _months = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];
const _monthsShort = [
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

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

String _two(int n) => n.toString().padLeft(2, '0');

/// «11:05».
String clock(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Días de [today] a [d] (negativo si ya pasó).
int daysBetween(DateTime today, DateTime d) => DateTime.utc(
  d.year,
  d.month,
  d.day,
).difference(DateTime.utc(today.year, today.month, today.day)).inDays;

/// «24 nov» (o «24 nov 2025» si es de otro año).
String shortDay(DateTime d, DateTime now) =>
    '${d.day} ${_monthsShort[d.month - 1]}${d.year == now.year ? '' : ' ${d.year}'}';

/// «1 nov 2026».
String fullShortDay(DateTime d) => '${d.day} ${_monthsShort[d.month - 1]} ${d.year}';

/// «Hoy, 11:05», «Ayer, 15:00», «24 nov, 17:20».
String momentLabel(DateTime at, DateTime now) {
  final days = daysBetween(now, at);
  final day = switch (days) {
    0 => 'Hoy',
    -1 => 'Ayer',
    _ => shortDay(at, now),
  };
  return '$day, ${clock(at)}';
}

/// «hoy a las 11:05», «ayer a las 15:00», «el 24 nov a las 17:20».
String momentPhrase(DateTime at, DateTime now) {
  final days = daysBetween(now, at);
  final day = switch (days) {
    0 => 'hoy',
    -1 => 'ayer',
    1 => 'mañana',
    _ => 'el ${shortDay(at, now)}',
  };
  return '$day a las ${clock(at)}';
}

/// Cuándo sale un recordatorio: «hoy a las 16:00», «mañana a las 10:00», «el domingo a las
/// 09:00» (en la semana), «el 24 nov a las 09:00».
String sendPhrase(DateTime at, DateTime now) {
  final days = daysBetween(now, at);
  if (days >= 2 && days <= 6) return 'el ${_weekdays[at.weekday - 1]} a las ${clock(at)}';
  return momentPhrase(at, now);
}

/// Encabezado de un día: «Hoy · viernes 27», «Ayer · jueves 26», «Martes 24 de noviembre».
String dayHeading(DateTime d, DateTime now) {
  final days = daysBetween(now, d);
  if (days == 0) return 'Hoy · ${_weekdays[d.weekday - 1]} ${d.day}';
  if (days == -1) return 'Ayer · ${_weekdays[d.weekday - 1]} ${d.day}';
  return longDay(d, now);
}

/// «Lunes 30 de noviembre» (con el año si no es el actual).
String longDay(DateTime d, DateTime now) =>
    '${_cap(_weekdays[d.weekday - 1])} ${d.day} de ${_months[d.month - 1]}'
    '${d.year == now.year ? '' : ' de ${d.year}'}';

/// «Hoy», «Mañana», «Pasado mañana», «En 3 días», «Ayer», «Hace 4 días».
String relativeDay(DateTime d, DateTime now) {
  final days = daysBetween(now, d);
  return switch (days) {
    0 => 'Hoy',
    1 => 'Mañana',
    2 => 'Pasado mañana',
    -1 => 'Ayer',
    > 2 => 'En $days días',
    _ => 'Hace ${-days} días',
  };
}

/// `AAAA-MM-DD` + `HH:MM` de la cita → fecha y hora de la clínica.
DateTime? appointmentLocal(String date, String time) {
  final d = DateTime.tryParse(date);
  if (d == null) return null;
  final parts = time.split(':');
  final h = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 0 : 0;
  final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return DateTime(d.year, d.month, d.day, h, m);
}

/// De qué cita: «hoy, 15:00», «mañana, 10:00», «lun 30 nov, 10:00».
String appointmentWhen(DateTime at, DateTime now) {
  final days = daysBetween(now, at);
  final day = switch (days) {
    0 => 'hoy',
    1 => 'mañana',
    -1 => 'ayer',
    _ => '${_weekdaysShort[at.weekday - 1]} ${shortDay(at, now)}',
  };
  return '$day, ${clock(at)}';
}

/// «cita de hoy, 15:00» o «cita del lun 30 nov, 10:00».
String appointmentPhrase(DateTime at, DateTime now) {
  final when = appointmentWhen(at, now);
  final relative = const {0, 1, -1}.contains(daysBetween(now, at));
  return relative ? 'cita de $when' : 'cita del $when';
}

/// Anticipación del recordatorio: «2 horas antes», «1 día antes», «3 días antes».
String leadLabel(int hours) {
  if (hours % 24 == 0) {
    final days = hours ~/ 24;
    return days == 1 ? '1 día antes' : '$days días antes';
  }
  return hours == 1 ? '1 hora antes' : '$hours horas antes';
}

/// «un día antes» / «2 horas antes», dentro de una frase.
String leadPhrase(int hours) => hours == 24 ? 'un día antes' : leadLabel(hours);

/// Nombre corto para una frase: «Mario Demo 1127113311» → «Mario Demo».
String shortName(String fullName) {
  final words = fullName.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  return words.take(2).join(' ');
}
