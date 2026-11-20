import 'package:dio/dio.dart';

import '../../../core/errors/dio_exception_extension.dart';
import '../../../core/result/app_result.dart';
import '../domain/scheduling_models.dart';

/// Acceso a la API de la agenda (Épica 5, HU-024..HU-033, Patrones §9.14).
///
/// El personal opera por la organización activa; el paciente y el tutor, por
/// /users/me/patient y /users/me/represented/{patientId}.
class SchedulingRepository {
  SchedulingRepository(this._dio);

  final Dio _dio;

  Future<AppResult<T>> _call<T>(Future<T> Function() run) async {
    try {
      return Success(await run());
    } on DioException catch (e) {
      final data = e.response?.data;
      final code = data is Map<String, dynamic> ? data['code'] as String? : null;
      return FailureResult(
        SchedulingFailure(
          e.userFriendlyMessage ?? 'No se pudo completar la operación.',
          code: code,
        ),
      );
    } catch (e) {
      return const FailureResult(SchedulingFailure('Respuesta inesperada del servidor.'));
    }
  }

  String _org(String org) => '/organizations/$org';

  /// /users/me/patient para el propio expediente; el representado para el tutor.
  String _subject(String? patientId) =>
      patientId == null ? '/users/me/patient' : '/users/me/represented/$patientId';

  Appointment _appointment(Response<dynamic> r) =>
      Appointment.fromJson(r.data['appointment'] as Map<String, dynamic>);

  List<Appointment> _appointments(dynamic list) =>
      (list as List<dynamic>).map((a) => Appointment.fromJson(a as Map<String, dynamic>)).toList();

  List<FreeSlot> _slots(Response<dynamic> r) => (r.data['slots'] as List<dynamic>)
      .map(
        (s) => FreeSlot(
          (s as Map<String, dynamic>)['time'] as String,
          DateTime.tryParse(s['start'] as String? ?? '')?.toLocal(),
        ),
      )
      .toList();

  // ── catálogo, servicios y política (AP-71, AP-147) ──
  Future<AppResult<SchedulingCatalog>> catalog(String org) => _call(() async {
    final r = await _dio.get('${_org(org)}/scheduling');
    return SchedulingCatalog.fromJson(r.data as Map<String, dynamic>);
  });

  Future<AppResult<Service>> saveService(
    String org, {
    String? serviceId,
    required String name,
    required int durationMin,
    required List<String> modalities,
    required bool active,
    required bool requiresPayment,
    String? price,
  }) => _call(() async {
    final body = {
      'name': name,
      'durationMin': durationMin,
      'modalities': modalities,
      'active': active,
      'requiresPayment': requiresPayment,
      'price': ?price,
    };
    final r = serviceId == null
        ? await _dio.post('${_org(org)}/services', data: body)
        : await _dio.patch('${_org(org)}/services/$serviceId', data: body);
    return Service.fromJson(r.data['service'] as Map<String, dynamic>);
  });

  Future<AppResult<void>> setPolicy(String org, String confirmation) => _call(() async {
    await _dio.put('${_org(org)}/scheduling/policy', data: {'confirmation': confirmation});
  });

  // ── disponibilidad (HU-024) ──
  Future<AppResult<Availability>> availability(String org, String doctor) => _call(() async {
    final r = await _dio.get('${_org(org)}/doctors/$doctor/availability');
    return Availability(
      r.data['timezone'] as String? ?? '',
      (r.data['rules'] as List<dynamic>)
          .map((x) => AvailabilityRule.fromJson(x as Map<String, dynamic>))
          .toList(),
      (r.data['exceptions'] as List<dynamic>)
          .map((x) => AvailabilityException.fromJson(x as Map<String, dynamic>))
          .toList(),
    );
  });

  Future<AppResult<void>> addRule(
    String org,
    String doctor, {
    required String kind,
    required List<int> weekdays,
    required String start,
    required String end,
  }) => _call(() async {
    await _dio.post(
      '${_org(org)}/doctors/$doctor/availability/rules',
      data: {'kind': kind, 'weekdays': weekdays, 'start': start, 'end': end},
    );
  });

  Future<AppResult<void>> deleteRule(String org, String doctor, String ruleId) => _call(() async {
    await _dio.delete('${_org(org)}/doctors/$doctor/availability/rules/$ruleId');
  });

  Future<AppResult<void>> addException(
    String org,
    String doctor, {
    required String date,
    required String kind,
    String? start,
    String? end,
    String? reason,
  }) => _call(() async {
    await _dio.post(
      '${_org(org)}/doctors/$doctor/availability/exceptions',
      data: {
        'date': date,
        'kind': kind,
        'start': ?start,
        'end': ?end,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      },
    );
  });

  Future<AppResult<void>> deleteException(String org, String doctor, String date, String blockId) =>
      _call(() async {
        await _dio.delete('${_org(org)}/doctors/$doctor/availability/exceptions/$date/$blockId');
      });

  Future<AppResult<List<FreeSlot>>> slots(String org, String doctor, String date, String service) =>
      _call(
        () async => _slots(
          await _dio.get(
            '${_org(org)}/doctors/$doctor/slots',
            queryParameters: {'date': date, 'serviceId': service},
          ),
        ),
      );

  // ── agenda y citas del personal (HU-025..HU-029, HU-033) ──
  Future<AppResult<Agenda>> agenda(String org, String doctor, String from, String to) =>
      _call(() async {
        final r = await _dio.get(
          '${_org(org)}/doctors/$doctor/agenda',
          queryParameters: {'from': from, 'to': to},
        );
        return Agenda(
          r.data['timezone'] as String? ?? '',
          (r.data['days'] as List<dynamic>)
              .map((d) => AgendaDay.fromJson(d as Map<String, dynamic>))
              .toList(),
        );
      });

  Future<AppResult<Appointment>> book(
    String org, {
    required String patientId,
    required String doctorUserId,
    required String serviceId,
    required String date,
    required String time,
    required String reason,
    required String idempotencyKey,
    String? modality,
  }) => _call(
    () async => _appointment(
      await _dio.post(
        '${_org(org)}/appointments',
        data: {
          'patientId': patientId,
          'doctorUserId': doctorUserId,
          'serviceId': serviceId,
          'date': date,
          'time': time,
          'reason': reason,
          'modality': ?modality,
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      ),
    ),
  );

  Future<AppResult<Appointment>> appointment(String org, String id) =>
      _call(() async => _appointment(await _dio.get('${_org(org)}/appointments/$id')));

  Future<AppResult<List<AppointmentEvent>>> events(String org, String id) => _call(() async {
    final r = await _dio.get('${_org(org)}/appointments/$id/events');
    return (r.data['events'] as List<dynamic>)
        .map((e) => AppointmentEvent.fromJson(e as Map<String, dynamic>))
        .toList();
  });

  Future<AppResult<Appointment>> reschedule(
    String org,
    String id,
    String date,
    String time,
    String reason,
  ) => _call(
    () async => _appointment(
      await _dio.post(
        '${_org(org)}/appointments/$id/reschedule',
        data: {'date': date, 'time': time, 'reason': reason},
      ),
    ),
  );

  Future<AppResult<Appointment>> cancel(String org, String id, String reason) => _call(
    () async => _appointment(
      await _dio.post('${_org(org)}/appointments/$id/cancel', data: {'reason': reason}),
    ),
  );

  Future<AppResult<Appointment>> changeStatus(String org, String id, String action) => _call(
    () async => _appointment(
      await _dio.post('${_org(org)}/appointments/$id/status', data: {'action': action}),
    ),
  );

  Future<AppResult<List<Appointment>>> patientAppointments(String org, String patientId) => _call(
    () async => _appointments(
      (await _dio.get('${_org(org)}/patients/$patientId/appointments')).data['appointments'],
    ),
  );

  // ── el paciente o su tutor (HU-025..HU-027, HU-030..HU-032) ──
  Future<AppResult<SubjectAppointments>> subjectAppointments({
    String? patientId,
    bool past = false,
    String? nextToken,
  }) => _call(() async {
    final r = await _dio.get(
      '${_subject(patientId)}/appointments',
      queryParameters: {'scope': past ? 'past' : 'upcoming', 'nextToken': ?nextToken},
    );
    return SubjectAppointments(
      patientName: r.data['patientName'] as String? ?? '',
      appointments: _appointments(r.data['appointments']),
      organizations: (r.data['organizations'] as List<dynamic>)
          .map(
            (o) => (
              (o as Map<String, dynamic>)['organizationId'] as String,
              o['name'] as String? ?? '',
            ),
          )
          .toList(),
      nextToken: r.data['nextToken'] as String?,
    );
  });

  Future<AppResult<List<RepresentedAppointments>>> guardianAgenda() => _call(() async {
    final r = await _dio.get('/users/me/guardian/appointments');
    return (r.data['represented'] as List<dynamic>).map((g) {
      final m = g as Map<String, dynamic>;
      return RepresentedAppointments(
        m['patientId'] as String,
        m['patientName'] as String? ?? '',
        m['canManage'] as bool? ?? false,
        _appointments(m['appointments']),
      );
    }).toList();
  });

  Future<AppResult<SchedulingCatalog>> subjectCatalog(String org, {String? patientId}) => _call(
    () async => SchedulingCatalog.fromJson(
      (await _dio.get('${_subject(patientId)}/booking/$org')).data as Map<String, dynamic>,
    ),
  );

  Future<AppResult<List<FreeSlot>>> subjectSlots(
    String org,
    String doctor,
    String date,
    String service, {
    String? patientId,
  }) => _call(
    () async => _slots(
      await _dio.get(
        '${_subject(patientId)}/booking/$org/doctors/$doctor/slots',
        queryParameters: {'date': date, 'serviceId': service},
      ),
    ),
  );

  Future<AppResult<Appointment>> bookAsSubject(
    String org, {
    String? patientId,
    required String doctorUserId,
    required String serviceId,
    required String date,
    required String time,
    required String reason,
    required String idempotencyKey,
    String? modality,
    bool telemedicineConsent = false,
  }) => _call(
    () async => _appointment(
      await _dio.post(
        '${_subject(patientId)}/appointments',
        data: {
          'organizationId': org,
          'doctorUserId': doctorUserId,
          'serviceId': serviceId,
          'date': date,
          'time': time,
          'reason': reason,
          'modality': ?modality,
          // HU-034: el paciente o el tutor aceptaron las condiciones de la videoconsulta.
          if (telemedicineConsent) 'telemedicineConsent': true,
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      ),
    ),
  );

  Future<AppResult<Appointment>> rescheduleAsSubject(
    String id,
    String date,
    String time,
    String reason, {
    String? patientId,
  }) => _call(
    () async => _appointment(
      await _dio.post(
        '${_subject(patientId)}/appointments/$id/reschedule',
        data: {'date': date, 'time': time, 'reason': reason},
      ),
    ),
  );

  Future<AppResult<Appointment>> cancelAsSubject(String id, String reason, {String? patientId}) =>
      _call(
        () async => _appointment(
          await _dio.post(
            '${_subject(patientId)}/appointments/$id/cancel',
            data: {'reason': reason},
          ),
        ),
      );
}
