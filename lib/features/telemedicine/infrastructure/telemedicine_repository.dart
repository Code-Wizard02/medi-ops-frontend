import 'package:dio/dio.dart';

import '../../../core/errors/dio_exception_extension.dart';
import '../../../core/result/app_result.dart';
import '../domain/telemedicine_models.dart';

/// Acceso a la API de videoconsulta e interconsultas (Épica 6, Patrones §9.16).
///
/// La sala del personal va por organización y cita; la del paciente y el tutor, por
/// /users/me/patient y /users/me/represented/{patientId}. El enlace de Meet sólo llega
/// en `join`, a un participante dentro de la ventana.
class TelemedicineRepository {
  TelemedicineRepository(this._dio);

  final Dio _dio;

  Future<AppResult<T>> _call<T>(Future<T> Function() run) async {
    try {
      return Success(await run());
    } on DioException catch (e) {
      final data = e.response?.data;
      final code = data is Map<String, dynamic> ? data['code'] as String? : null;
      return FailureResult(
        TelemedicineFailure(
          e.userFriendlyMessage ?? 'No se pudo completar la operación.',
          code: code,
        ),
      );
    } catch (_) {
      return const FailureResult(TelemedicineFailure('Respuesta inesperada del servidor.'));
    }
  }

  VideoRoom _room(Response<dynamic> r) =>
      VideoRoom.fromJson(r.data['room'] as Map<String, dynamic>);

  String _staffRoom(String org, String appointmentId) =>
      '/organizations/$org/appointments/$appointmentId/room';

  String _subjectRoom(String appointmentId, String? patientId) =>
      '${patientId == null ? '/users/me/patient' : '/users/me/represented/$patientId'}'
      '/appointments/$appointmentId/room';

  // ── sala: personal (HU-034, HU-035) ──
  Future<AppResult<VideoRoom>> staffRoom(String org, String appointmentId) =>
      _call(() async => _room(await _dio.get(_staffRoom(org, appointmentId))));

  Future<AppResult<VideoRoom>> setLink(String org, String appointmentId, String meetUrl) => _call(
    () async => _room(await _dio.put(_staffRoom(org, appointmentId), data: {'meetUrl': meetUrl})),
  );

  Future<AppResult<RoomJoin>> joinAsStaff(String org, String appointmentId) => _call(
    () async => RoomJoin.fromJson(
      (await _dio.post('${_staffRoom(org, appointmentId)}/join')).data as Map<String, dynamic>,
    ),
  );

  // ── sala: paciente y tutor (HU-035) ──
  Future<AppResult<VideoRoom>> subjectRoom(String appointmentId, {String? patientId}) =>
      _call(() async => _room(await _dio.get(_subjectRoom(appointmentId, patientId))));

  Future<AppResult<RoomJoin>> joinAsSubject(String appointmentId, {String? patientId}) => _call(
    () async => RoomJoin.fromJson(
      (await _dio.post('${_subjectRoom(appointmentId, patientId)}/join')).data
          as Map<String, dynamic>,
    ),
  );

  // ── interconsultas (HU-036, HU-037) ──
  String _referrals(String org, String patientId) =>
      '/organizations/$org/patients/$patientId/referrals';

  Referral _referral(Response<dynamic> r) =>
      Referral.fromJson(r.data['referral'] as Map<String, dynamic>);

  ReferralPage _page(Response<dynamic> r) => ReferralPage([
    for (final x in r.data['referrals'] as List<dynamic>)
      Referral.fromJson(x as Map<String, dynamic>),
  ], r.data['nextToken'] as String?);

  Future<AppResult<ReferralPage>> inbox(String org) =>
      _call(() async => _page(await _dio.get('/organizations/$org/referrals/inbox')));

  Future<AppResult<ReferralPage>> forPatient(String org, String patientId) =>
      _call(() async => _page(await _dio.get(_referrals(org, patientId))));

  Future<AppResult<Referral>> create(
    String org,
    String patientId, {
    required String receiverUserId,
    required String reason,
    required String scope,
    required int days,
    required String idempotencyKey,
  }) => _call(
    () async => _referral(
      await _dio.post(
        _referrals(org, patientId),
        data: {'receiverUserId': receiverUserId, 'reason': reason, 'scope': scope, 'days': days},
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      ),
    ),
  );

  Future<AppResult<Referral>> accept(String org, String patientId, String referralId) => _call(
    () async => _referral(await _dio.post('${_referrals(org, patientId)}/$referralId/accept')),
  );

  Future<AppResult<Referral>> reject(
    String org,
    String patientId,
    String referralId,
    String reason,
  ) => _call(
    () async => _referral(
      await _dio.post('${_referrals(org, patientId)}/$referralId/reject', data: {'reason': reason}),
    ),
  );

  Future<AppResult<Referral>> close(
    String org,
    String patientId,
    String referralId,
    String conclusion,
  ) => _call(
    () async => _referral(
      await _dio.post(
        '${_referrals(org, patientId)}/$referralId/close',
        data: {'conclusion': conclusion},
      ),
    ),
  );
}
