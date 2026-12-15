import 'package:dio/dio.dart';

import '../../../core/errors/dio_exception_extension.dart';
import '../../../core/result/app_result.dart';
import '../domain/prescription_models.dart';

/// Acceso a la API de recetas (Épica 7, HU-038..HU-040, Patrones §9.15).
///
/// El personal opera por organización y paciente; el paciente y el tutor, por
/// /users/me/patient y /users/me/represented/{patientId}. La verificación pública va
/// sin sesión, con el cliente público.
class PrescriptionsRepository {
  PrescriptionsRepository(this._dio, this._publicDio);

  final Dio _dio;
  final Dio _publicDio;

  Future<AppResult<T>> _call<T>(Future<T> Function() run) async {
    try {
      return Success(await run());
    } on DioException catch (e) {
      final data = e.response?.data;
      final code = e.isOffline
          ? PrescriptionFailure.offline
          : (data is Map<String, dynamic> ? data['code'] as String? : null);
      return FailureResult(
        PrescriptionFailure(
          e.userFriendlyMessage ?? 'No se pudo completar la operación.',
          code: code,
        ),
      );
    } catch (_) {
      return const FailureResult(PrescriptionFailure('Respuesta inesperada del servidor.'));
    }
  }

  String _base(String org, String patientId) =>
      '/organizations/$org/patients/$patientId/prescriptions';

  String _subject(String? patientId) =>
      patientId == null ? '/users/me/patient' : '/users/me/represented/$patientId';

  List<Prescription> _list(dynamic list) => [
    for (final rx in list as List<dynamic>) Prescription.fromJson(rx as Map<String, dynamic>),
  ];

  // ── personal (HU-038, HU-020) ──
  Future<AppResult<PrescriptionPage>> forPatient(String org, String patientId) => _call(() async {
    final r = await _dio.get(_base(org, patientId));
    return PrescriptionPage(_list(r.data['prescriptions']), r.data['nextToken'] as String?);
  });

  Future<AppResult<Prescription>> issue(
    String org,
    String patientId, {
    required List<MedicationLine> medications,
    required String instructions,
    required String idempotencyKey,
  }) => _call(() async {
    final r = await _dio.post(
      _base(org, patientId),
      data: {
        'medications': [for (final m in medications) m.toJson()],
        'instructions': instructions,
      },
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    return Prescription.fromJson(r.data['prescription'] as Map<String, dynamic>);
  });

  Future<AppResult<(Prescription, List<PrescriptionEvent>)>> detail(
    String org,
    String patientId,
    String prescriptionId,
  ) => _call(() async {
    final r = await _dio.get('${_base(org, patientId)}/$prescriptionId');
    return (
      Prescription.fromJson(r.data['prescription'] as Map<String, dynamic>),
      [
        for (final e in r.data['events'] as List<dynamic>)
          PrescriptionEvent.fromJson(e as Map<String, dynamic>),
      ],
    );
  });

  Future<AppResult<Prescription>> cancel(
    String org,
    String patientId,
    String prescriptionId,
    String reason,
  ) => _call(() async {
    final r = await _dio.post(
      '${_base(org, patientId)}/$prescriptionId/cancel',
      data: {'reason': reason},
    );
    return Prescription.fromJson(r.data['prescription'] as Map<String, dynamic>);
  });

  /// URL firmada de 5 minutos para el PDF.
  Future<AppResult<String>> pdf(String org, String patientId, String prescriptionId) =>
      _call(() async {
        final r = await _dio.get('${_base(org, patientId)}/$prescriptionId/pdf');
        return r.data['url'] as String;
      });

  // ── emitidas por el médico (HU-040) ──
  Future<AppResult<PrescriptionPage>> issued(
    String org, {
    DateTime? from,
    DateTime? to,
    String? status,
    String? nextToken,
  }) => _call(() async {
    // Instantes ISO en UTC: una fecha sola sería la medianoche y dejaría fuera el día.
    String iso(DateTime d) => d.toUtc().toIso8601String();
    final r = await _dio.get(
      '/organizations/$org/prescriptions/issued',
      queryParameters: {
        if (from != null) 'from': iso(from),
        if (to != null) 'to': iso(to),
        'status': ?status,
        'nextToken': ?nextToken,
      },
    );
    return PrescriptionPage(_list(r.data['prescriptions']), r.data['nextToken'] as String?);
  });

  // ── paciente y tutor (HU-039) ──
  Future<AppResult<List<SubjectPrescriptionGroup>>> forSubject({String? patientId}) =>
      _call(() async {
        final r = await _dio.get('${_subject(patientId)}/prescriptions');
        return [
          for (final g in r.data['organizations'] as List<dynamic>)
            SubjectPrescriptionGroup(
              organizationId: (g as Map<String, dynamic>)['organizationId'] as String,
              organizationName: g['organizationName'] as String? ?? '',
              prescriptions: _list(g['prescriptions']),
            ),
        ];
      });

  Future<AppResult<String>> subjectPdf(String prescriptionId, {String? patientId}) =>
      _call(() async {
        final r = await _dio.get('${_subject(patientId)}/prescriptions/$prescriptionId/pdf');
        return r.data['url'] as String;
      });

  // ── verificación pública (HU-039, §9.15) ──
  Future<AppResult<PublicVerification>> verify(String code) => _call(() async {
    final r = await _publicDio.get('/public/prescriptions/${Uri.encodeComponent(code.trim())}');
    return PublicVerification.fromJson(r.data as Map<String, dynamic>);
  });
}
