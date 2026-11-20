import 'package:equatable/equatable.dart';

import '../../../core/errors/failure.dart';
import '../../../shared/widgets/status_badge.dart';

/// Capacidad de recepción para operar agendas (backend: capabilities.py, §9.14).
abstract class SchedulingCaps {
  static const manage = 'appointments.manage';
  static const orgAdmin = 'org.admin';
}

/// Error de la API de la agenda con su código estable (RFC 7807).
class SchedulingFailure extends Failure {
  const SchedulingFailure(super.message, {this.code});

  final String? code;

  @override
  List<Object?> get props => [message, code];
}

DateTime? _dt(dynamic v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;

const appointmentStatusLabels = {
  'PENDING_PAYMENT': ('Pago pendiente', StatusType.warning),
  'SCHEDULED': ('Por confirmar', StatusType.info),
  'CONFIRMED': ('Confirmada', StatusType.success),
  'IN_ROOM': ('En sala', StatusType.info),
  'ATTENDED': ('Atendida', StatusType.neutral),
  'CANCELLED': ('Cancelada', StatusType.error),
  'NO_SHOW': ('No asistió', StatusType.warning),
};

const modalityLabels = {'PRESENCIAL': 'Presencial', 'VIDEOCONSULTA': 'Videoconsulta'};

const weekdayLabels = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

const eventLabels = {
  'RESERVADA': 'Agendada',
  'CONFIRMADA': 'Confirmada',
  'REPROGRAMADA': 'Reprogramada',
  'CANCELADA': 'Cancelada',
  'EN_SALA': 'Pasó a sala',
  'ATENDIDA': 'Atendida',
  'NO_ASISTIO': 'No asistió',
  'SALA_REGISTRADA': 'Enlace de videoconsulta registrado',
  'SALA_ACTUALIZADA': 'Enlace de videoconsulta cambiado',
};

const viaLabels = {'STAFF': 'personal', 'PATIENT': 'paciente', 'GUARDIAN': 'tutor'};

/// AAAA-MM-DD de una fecha local.
String isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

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
const _days = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

/// «martes 3 nov 2026» a partir de AAAA-MM-DD, sin pasar por la zona del navegador.
String formatDay(String iso, {bool weekday = true}) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final base = '${d.day} ${_months[d.month - 1]} ${d.year}';
  return weekday ? '${_days[d.weekday - 1]} $base' : base;
}

class Service extends Equatable {
  const Service({
    required this.serviceId,
    required this.name,
    required this.durationMin,
    this.modalities = const ['PRESENCIAL'],
    this.active = true,
    this.requiresPayment = false,
    this.price,
    this.currency = 'MXN',
  });

  final String serviceId;
  final String name;
  final int durationMin;
  final List<String> modalities;
  final bool active;
  final bool requiresPayment;
  final String? price;
  final String currency;

  factory Service.fromJson(Map<String, dynamic> j) => Service(
    serviceId: j['serviceId'] as String,
    name: j['name'] as String? ?? '',
    durationMin: (j['durationMin'] as num?)?.toInt() ?? 30,
    modalities: (j['modalities'] as List<dynamic>? ?? const ['PRESENCIAL']).cast<String>(),
    active: j['active'] as bool? ?? true,
    requiresPayment: j['requiresPayment'] as bool? ?? false,
    price: j['price'] as String?,
    currency: j['currency'] as String? ?? 'MXN',
  );

  String get summary => [
    '$durationMin min',
    modalities.map((m) => modalityLabels[m] ?? m).join(' o '),
    if (requiresPayment && price != null) '\$$price $currency',
  ].join(' · ');

  @override
  List<Object?> get props => [
    serviceId,
    name,
    durationMin,
    modalities,
    active,
    requiresPayment,
    price,
  ];
}

class Doctor extends Equatable {
  const Doctor(this.userId, this.name);

  final String userId;
  final String name;

  String get label => name.isNotEmpty ? name : userId;

  @override
  List<Object?> get props => [userId, name];
}

/// Lo que hace falta para agendar en una organización (AP-71, AP-147).
class SchedulingCatalog extends Equatable {
  const SchedulingCatalog({
    required this.organizationId,
    required this.organizationName,
    required this.timezone,
    required this.confirmation,
    required this.services,
    required this.doctors,
  });

  final String organizationId;
  final String organizationName;
  final String timezone;
  final String confirmation;
  final List<Service> services;
  final List<Doctor> doctors;

  factory SchedulingCatalog.fromJson(Map<String, dynamic> j) => SchedulingCatalog(
    organizationId: j['organizationId'] as String? ?? '',
    organizationName: j['organizationName'] as String? ?? '',
    timezone: j['timezone'] as String? ?? '',
    confirmation:
        (j['policy'] as Map<String, dynamic>?)?['confirmation'] as String? ?? 'AUTOMATICA',
    services: (j['services'] as List<dynamic>? ?? const [])
        .map((s) => Service.fromJson(s as Map<String, dynamic>))
        .toList(),
    doctors: (j['doctors'] as List<dynamic>? ?? const [])
        .map(
          (d) =>
              Doctor((d as Map<String, dynamic>)['userId'] as String, d['name'] as String? ?? ''),
        )
        .toList(),
  );

  List<Service> get activeServices => services.where((s) => s.active).toList();

  @override
  List<Object?> get props => [organizationId, confirmation, services, doctors];
}

class AvailabilityRule extends Equatable {
  const AvailabilityRule({
    required this.ruleId,
    required this.kind,
    required this.weekdays,
    required this.start,
    required this.end,
    this.validFrom,
    this.validUntil,
  });

  final String ruleId;
  final String kind;
  final List<int> weekdays;
  final String start;
  final String end;
  final String? validFrom;
  final String? validUntil;

  bool get isBreak => kind == 'DESCANSO';

  String get daysLabel {
    final sorted = [...weekdays]..sort();
    if (sorted.length == 7) return 'Todos los días';
    if (sorted.join() == '12345') return 'Lunes a viernes';
    return sorted.map((d) => weekdayLabels[d - 1]).join(', ');
  }

  factory AvailabilityRule.fromJson(Map<String, dynamic> j) => AvailabilityRule(
    ruleId: j['ruleId'] as String,
    kind: j['kind'] as String? ?? 'DISPONIBLE',
    weekdays: (j['weekdays'] as List<dynamic>? ?? const []).map((d) => (d as num).toInt()).toList(),
    start: j['start'] as String? ?? '',
    end: j['end'] as String? ?? '',
    validFrom: j['validFrom'] as String?,
    validUntil: j['validUntil'] as String?,
  );

  @override
  List<Object?> get props => [ruleId, kind, weekdays, start, end];
}

class AvailabilityException extends Equatable {
  const AvailabilityException({
    required this.blockId,
    required this.date,
    required this.kind,
    this.start,
    this.end,
    this.reason,
  });

  final String blockId;
  final String date;
  final String kind;
  final String? start;
  final String? end;
  final String? reason;

  bool get allDay => start == null;
  bool get isBlock => kind == 'BLOQUEO';
  String get hours => allDay ? 'Todo el día' : '$start – $end';

  factory AvailabilityException.fromJson(Map<String, dynamic> j) => AvailabilityException(
    blockId: j['blockId'] as String,
    date: j['date'] as String? ?? '',
    kind: j['kind'] as String? ?? 'BLOQUEO',
    start: j['start'] as String?,
    end: j['end'] as String?,
    reason: j['reason'] as String?,
  );

  @override
  List<Object?> get props => [blockId, date, kind, start, end, reason];
}

class Availability {
  const Availability(this.timezone, this.rules, this.exceptions);

  final String timezone;
  final List<AvailabilityRule> rules;
  final List<AvailabilityException> exceptions;
}

class FreeSlot {
  const FreeSlot(this.time, this.start);

  final String time;
  final DateTime? start;
}

class Appointment extends Equatable {
  const Appointment({
    required this.appointmentId,
    required this.organizationId,
    required this.patientId,
    required this.patientName,
    required this.doctorUserId,
    required this.doctorName,
    required this.serviceId,
    required this.serviceName,
    required this.date,
    required this.time,
    required this.durationMin,
    required this.modality,
    required this.status,
    this.start,
    this.end,
    this.timezone = '',
    this.reason,
    this.organizationName,
    this.requiresPayment = false,
    this.createdVia,
    this.version = 1,
  });

  final String appointmentId;
  final String organizationId;
  final String patientId;
  final String patientName;
  final String doctorUserId;
  final String doctorName;
  final String serviceId;
  final String serviceName;
  final String date;
  final String time;
  final int durationMin;
  final String modality;
  final String status;
  final DateTime? start;
  final DateTime? end;
  final String timezone;
  final String? reason;
  final String? organizationName;
  final bool requiresPayment;
  final String? createdVia;
  final int version;

  /// Se puede reprogramar o cancelar (HU-026, HU-027).
  bool get isOpen => const {'PENDING_PAYMENT', 'SCHEDULED', 'CONFIRMED'}.contains(status);

  String get endTime {
    final parts = time.split(':');
    if (parts.length != 2) return '';
    final minutes = int.parse(parts[0]) * 60 + int.parse(parts[1]) + durationMin;
    return '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
  }

  String get doctorLabel => doctorName.isNotEmpty ? doctorName : doctorUserId;

  factory Appointment.fromJson(Map<String, dynamic> j) => Appointment(
    appointmentId: j['appointmentId'] as String,
    organizationId: j['organizationId'] as String? ?? '',
    patientId: j['patientId'] as String? ?? '',
    patientName: j['patientName'] as String? ?? '',
    doctorUserId: j['doctorUserId'] as String? ?? '',
    doctorName: j['doctorName'] as String? ?? '',
    serviceId: j['serviceId'] as String? ?? '',
    serviceName: j['serviceName'] as String? ?? '',
    date: j['date'] as String? ?? '',
    time: j['time'] as String? ?? '',
    durationMin: (j['durationMin'] as num?)?.toInt() ?? 30,
    modality: j['modality'] as String? ?? 'PRESENCIAL',
    status: j['status'] as String? ?? 'CONFIRMED',
    start: _dt(j['start']),
    end: _dt(j['end']),
    timezone: j['timezone'] as String? ?? '',
    reason: j['reason'] as String?,
    organizationName: j['organizationName'] as String?,
    requiresPayment: j['requiresPayment'] as bool? ?? false,
    createdVia: j['createdVia'] as String?,
    version: (j['version'] as num?)?.toInt() ?? 1,
  );

  @override
  List<Object?> get props => [appointmentId, status, date, time, version];
}

class AppointmentEvent extends Equatable {
  const AppointmentEvent({
    required this.eventId,
    required this.action,
    required this.via,
    required this.toStatus,
    this.actorName,
    this.at,
    this.fromStatus,
    this.previousStart,
    this.newStart,
    this.reason,
  });

  final String eventId;
  final String action;
  final String via;
  final String toStatus;
  final String? actorName;
  final DateTime? at;
  final String? fromStatus;
  final DateTime? previousStart;
  final DateTime? newStart;
  final String? reason;

  factory AppointmentEvent.fromJson(Map<String, dynamic> j) => AppointmentEvent(
    eventId: j['eventId'] as String? ?? '',
    action: j['action'] as String? ?? '',
    via: j['via'] as String? ?? 'STAFF',
    toStatus: j['toStatus'] as String? ?? '',
    actorName: j['actorName'] as String?,
    at: _dt(j['at']),
    fromStatus: j['fromStatus'] as String?,
    previousStart: _dt(j['previousStart']),
    newStart: _dt(j['newStart']),
    reason: j['reason'] as String?,
  );

  @override
  List<Object?> get props => [eventId];
}

class AgendaDay {
  const AgendaDay(this.date, this.windows, this.blocks, this.appointments);

  final String date;
  final List<(String, String)> windows;
  final List<AvailabilityException> blocks;
  final List<Appointment> appointments;

  factory AgendaDay.fromJson(Map<String, dynamic> j) => AgendaDay(
    j['date'] as String? ?? '',
    (j['windows'] as List<dynamic>? ?? const [])
        .map((w) => ((w as Map<String, dynamic>)['start'] as String, w['end'] as String))
        .toList(),
    (j['blocks'] as List<dynamic>? ?? const [])
        .map((b) => AvailabilityException.fromJson(b as Map<String, dynamic>))
        .toList(),
    (j['appointments'] as List<dynamic>? ?? const [])
        .map((a) => Appointment.fromJson(a as Map<String, dynamic>))
        .toList(),
  );
}

class Agenda {
  const Agenda(this.timezone, this.days);

  final String timezone;
  final List<AgendaDay> days;
}

/// Mis citas o las de un representado (HU-030, HU-031).
class SubjectAppointments {
  const SubjectAppointments({
    required this.patientName,
    required this.appointments,
    required this.organizations,
    this.nextToken,
  });

  final String patientName;
  final List<Appointment> appointments;
  final List<(String, String)> organizations;
  final String? nextToken;
}

/// Un representado con sus próximas citas (HU-032).
class RepresentedAppointments {
  const RepresentedAppointments(
    this.patientId,
    this.patientName,
    this.canManage,
    this.appointments,
  );

  final String patientId;
  final String patientName;
  final bool canManage;
  final List<Appointment> appointments;
}
