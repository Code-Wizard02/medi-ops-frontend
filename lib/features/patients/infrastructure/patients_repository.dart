import 'package:dio/dio.dart';

import '../../../core/domain/entities/paginated_list.dart';
import '../../../core/errors/dio_exception_extension.dart';
import '../../../core/result/app_result.dart';
import '../domain/patient_models.dart';

/// Acceso a la API de pacientes y representación (Épica 2, HU-008..HU-013).
class PatientsRepository {
  PatientsRepository(this._dio);

  final Dio _dio;

  Future<AppResult<T>> _call<T>(Future<T> Function() run) async {
    try {
      return Success(await run());
    } on DioException catch (e) {
      final data = e.response?.data;
      final extra = data is Map<String, dynamic> ? data : <String, dynamic>{};
      return FailureResult(PatientsFailure(
        e.userFriendlyMessage ?? 'No se pudo completar la operación.',
        code: extra['code'] as String?,
        extra: extra,
      ));
    } catch (e) {
      return const FailureResult(PatientsFailure('Respuesta inesperada del servidor.'));
    }
  }

  String _base(String org) => '/organizations/$org/patients';

  // ── personal de la organización ──
  Future<AppResult<PaginatedList<PatientSummary>>> list(
    String org, {
    String query = '',
    String status = 'ACTIVE',
    String? nextToken,
    int limit = 25,
  }) =>
      _call(() async {
        final r = await _dio.get(_base(org), queryParameters: {
          if (query.isNotEmpty) 'q': query,
          'status': status,
          'limit': limit,
          if (nextToken != null) 'nextToken': nextToken,
        });
        return PaginatedList(
          items: (r.data['patients'] as List<dynamic>)
              .map((p) => PatientSummary.fromJson(p as Map<String, dynamic>))
              .toList(),
          nextToken: r.data['nextToken'] as String?,
        );
      });

  Future<AppResult<List<PatientSummary>>> search(String org, Map<String, String> criteria) =>
      _call(() async {
        final r = await _dio.get('${_base(org)}/search', queryParameters: criteria);
        return (r.data['patients'] as List<dynamic>)
            .map((p) => PatientSummary.fromJson(p as Map<String, dynamic>))
            .toList();
      });

  /// Devuelve el patientId registrado o asociado.
  Future<AppResult<String>> register(
    String org,
    NewPatient data,
    String idempotencyKey, {
    bool allowDuplicate = false,
  }) =>
      _call(() async {
        final r = await _dio.post(
          _base(org),
          data: data.toJson(allowDuplicate: allowDuplicate),
          options: Options(headers: {'Idempotency-Key': idempotencyKey}),
        );
        return r.data['patient']['patientId'] as String;
      });

  Future<AppResult<PatientRecord>> record(String org, String patientId) => _call(() async {
        final r = await _dio.get('${_base(org)}/$patientId');
        return PatientRecord.fromJson(r.data as Map<String, dynamic>);
      });

  Future<AppResult<PatientRecord>> update(
    String org,
    String patientId,
    int expectedVersion,
    Map<String, dynamic> changes, {
    String? reason,
  }) =>
      _call(() async {
        final r = await _dio.patch('${_base(org)}/$patientId', data: {
          'expectedVersion': expectedVersion,
          ...changes,
          if (reason != null && reason.isNotEmpty) 'reason': reason,
        });
        return PatientRecord.fromJson(r.data as Map<String, dynamic>);
      });

  Future<AppResult<void>> setEnrollmentStatus(
    String org,
    String patientId,
    String status,
    String reason,
  ) =>
      _call(() => _dio.put('${_base(org)}/$patientId/enrollment',
          data: {'status': status, 'reason': reason}));

  Future<AppResult<void>> linkAccount(String org, String patientId, String email) =>
      _call(() => _dio.post('${_base(org)}/$patientId/account-link', data: {'email': email}));

  Future<AppResult<void>> unlinkAccount(String org, String patientId, String reason) =>
      _call(() =>
          _dio.delete('${_base(org)}/$patientId/account-link', data: {'reason': reason}));

  Future<AppResult<void>> addGuardian(String org, String patientId, Map<String, dynamic> body) =>
      _call(() => _dio.post('${_base(org)}/$patientId/guardians', data: body));

  Future<AppResult<void>> updateGuardian(
    String org,
    String patientId,
    String guardianUserId,
    Map<String, dynamic> body,
  ) =>
      _call(() =>
          _dio.put('${_base(org)}/$patientId/guardians/$guardianUserId', data: body));

  Future<AppResult<List<GuardianEvent>>> guardianHistory(
    String org,
    String patientId,
    String guardianUserId,
  ) =>
      _call(() async {
        final r = await _dio.get('${_base(org)}/$patientId/guardians/$guardianUserId/history');
        return (r.data['events'] as List<dynamic>)
            .map((e) => GuardianEvent.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  Future<AppResult<List<DuplicateCandidate>>> duplicates(String org, String patientId) =>
      _call(() async {
        final r = await _dio.get('${_base(org)}/$patientId/duplicates');
        return (r.data['candidates'] as List<dynamic>)
            .map((c) => DuplicateCandidate.fromJson(c as Map<String, dynamic>))
            .toList();
      });

  Future<AppResult<void>> merge(
    String org,
    String canonicalId,
    String sourceId,
    String reason,
  ) =>
      _call(() => _dio.post('${_base(org)}/$canonicalId/merge',
          data: {'sourcePatientId': sourceId, 'reason': reason}));

  // ── paciente y tutor ──
  Future<AppResult<MyPatient>> me() => _call(() async {
        final r = await _dio.get('/users/me/patient');
        return MyPatient.fromJson(r.data as Map<String, dynamic>);
      });

  Future<AppResult<MyPatient>> updateMe(int expectedVersion, Map<String, dynamic> changes) =>
      _call(() async {
        final r = await _dio.patch('/users/me/patient',
            data: {'expectedVersion': expectedVersion, ...changes});
        return MyPatient.fromJson(r.data as Map<String, dynamic>);
      });

  Future<AppResult<void>> requestVerification(String channel) =>
      _call(() => _dio.post('/users/me/patient/contact-verifications', data: {'channel': channel}));

  Future<AppResult<MyPatient>> confirmVerification(String channel, String code) =>
      _call(() async {
        final r = await _dio.post('/users/me/patient/contact-verifications/confirm',
            data: {'channel': channel, 'code': code});
        return MyPatient.fromJson(r.data as Map<String, dynamic>);
      });

  Future<AppResult<void>> updateMyGuardian(String guardianUserId, Map<String, dynamic> body) =>
      _call(() => _dio.put('/users/me/patient/guardians/$guardianUserId', data: body));

  Future<AppResult<List<Guardian>>> represented() => _call(() async {
        final r = await _dio.get('/users/me/represented');
        return (r.data['represented'] as List<dynamic>)
            .map((g) => Guardian.fromJson(g as Map<String, dynamic>))
            .toList();
      });
}
