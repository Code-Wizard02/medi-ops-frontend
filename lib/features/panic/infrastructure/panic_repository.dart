import 'package:dio/dio.dart';

import '../../../core/errors/dio_exception_extension.dart';
import '../../../core/result/app_result.dart';
import '../domain/panic_models.dart';

/// Acceso a la API del botón de pánico (Épica 8, HU-041, HU-042).
///
/// El paciente y el tutor activan y consultan por /users/me/patient y
/// /users/me/represented/{patientId}; el personal con `panicAlerts.manage` opera la
/// bandeja por organización.
class PanicRepository {
  PanicRepository(this._dio);

  final Dio _dio;

  Future<AppResult<T>> _call<T>(Future<T> Function() run) async {
    try {
      return Success(await run());
    } on DioException catch (e) {
      final data = e.response?.data;
      final code = data is Map<String, dynamic> ? data['code'] as String? : null;
      return FailureResult(
        PanicFailure(e.userFriendlyMessage ?? 'No se pudo completar la operación.', code: code),
      );
    } catch (_) {
      return const FailureResult(PanicFailure('Respuesta inesperada del servidor.'));
    }
  }

  String _subject(String? patientId) => patientId == null
      ? '/users/me/patient/panic-alerts'
      : '/users/me/represented/$patientId/panic-alerts';

  // ── paciente y tutor (HU-041) ──
  Future<AppResult<SubjectPanic>> forSubject({String? patientId}) => _call(() async {
    final r = await _dio.get(_subject(patientId));
    return SubjectPanic.fromJson(r.data as Map<String, dynamic>);
  });

  Future<AppResult<RaiseOutcome>> raise(
    String organizationId, {
    String message = '',
    String? patientId,
  }) => _call(() async {
    final r = await _dio.post(
      _subject(patientId),
      data: {
        'organizationId': organizationId,
        if (message.trim().isNotEmpty) 'message': message.trim(),
        'origin': 'WEB',
      },
    );
    return RaiseOutcome.fromJson(r.data as Map<String, dynamic>);
  });

  // ── personal (HU-042) ──
  Future<AppResult<PanicPage>> inbox(String org, {String? nextToken}) => _call(() async {
    final r = await _dio.get(
      '/organizations/$org/panic-alerts',
      queryParameters: {'nextToken': ?nextToken},
    );
    return PanicPage([
      for (final a in r.data['alerts'] as List<dynamic>)
        PanicAlert.fromJson(a as Map<String, dynamic>),
    ], r.data['nextToken'] as String?);
  });

  String _one(String org, PanicAlert a) =>
      '/organizations/$org/patients/${a.patientId}/panic-alerts/${a.alertId}';

  Future<AppResult<PanicAlert>> acknowledge(String org, PanicAlert alert, String note) =>
      _call(() async {
        final r = await _dio.post(
          '${_one(org, alert)}/acknowledge',
          data: {if (note.trim().isNotEmpty) 'note': note.trim()},
        );
        return PanicAlert.fromJson(r.data['alert'] as Map<String, dynamic>);
      });

  Future<AppResult<PanicAlert>> close(String org, PanicAlert alert, String outcome, String note) =>
      _call(() async {
        final r = await _dio.post(
          '${_one(org, alert)}/close',
          data: {'outcome': outcome, 'note': note.trim()},
        );
        return PanicAlert.fromJson(r.data['alert'] as Map<String, dynamic>);
      });

  // ── destinatarios configurados (AP-136, AP-160) ──
  Future<AppResult<PanicRecipientsConfig>> recipients(String org) => _call(() async {
    final r = await _dio.get('/organizations/$org/panic-recipients');
    return PanicRecipientsConfig.fromJson(r.data as Map<String, dynamic>);
  });

  Future<AppResult<PanicRecipientsConfig>> setRecipients(
    String org, {
    required List<String> memberUserIds,
    required List<String> emails,
  }) => _call(() async {
    final r = await _dio.put(
      '/organizations/$org/panic-recipients',
      data: {'memberUserIds': memberUserIds, 'emails': emails},
    );
    return PanicRecipientsConfig.fromJson(r.data as Map<String, dynamic>);
  });
}
