import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/domain/entities/paginated_list.dart';
import '../../../core/errors/dio_exception_extension.dart';
import '../../../core/result/app_result.dart';
import '../domain/clinical_models.dart';

/// Acceso a la API del expediente clínico y del acceso médico-paciente
/// (Épica 3, HU-014..HU-020a).
///
/// La subida de adjuntos va directo a S3 con un formulario firmado; por eso usa un
/// cliente sin el interceptor de autenticación, que no debe mandar el token a S3.
class ClinicalRepository {
  ClinicalRepository(this._dio, {Dio? storage}) : _storage = storage ?? Dio();

  final Dio _dio;
  final Dio _storage;

  Future<AppResult<T>> _call<T>(Future<T> Function() run) async {
    try {
      return Success(await run());
    } on DioException catch (e) {
      final data = e.response?.data;
      final extra = data is Map<String, dynamic> ? data : <String, dynamic>{};
      return FailureResult(ClinicalFailure(
        e.userFriendlyMessage ?? 'No se pudo completar la operación.',
        code: extra['code'] as String?,
        extra: extra,
      ));
    } catch (e) {
      return const FailureResult(ClinicalFailure('Respuesta inesperada del servidor.'));
    }
  }

  String _patient(String org, String patientId) => '/organizations/$org/patients/$patientId';

  /// '' para el propio expediente; el patientId del representado para el tutor.
  String _subject(String? patientId) =>
      patientId == null ? '/users/me/patient' : '/users/me/represented/$patientId';

  List<DoctorAccess> _accesses(dynamic list) =>
      (list as List<dynamic>).map((a) => DoctorAccess.fromJson(a as Map<String, dynamic>)).toList();

  // ── notas (HU-014..HU-017) ──
  Future<AppResult<PaginatedList<ClinicalNote>>> notes(
    String org,
    String patientId, {
    String? nextToken,
    int limit = 20,
  }) =>
      _call(() async {
        final r = await _dio.get('${_patient(org, patientId)}/notes', queryParameters: {
          'limit': limit,
          'nextToken': ?nextToken,
        });
        return PaginatedList(
          items: (r.data['notes'] as List<dynamic>)
              .map((n) => ClinicalNote.fromJson(n as Map<String, dynamic>))
              .toList(),
          nextToken: r.data['nextToken'] as String?,
        );
      });

  Future<AppResult<ClinicalNote>> note(String org, String patientId, String noteId) =>
      _call(() async {
        final r = await _dio.get('${_patient(org, patientId)}/notes/$noteId');
        return ClinicalNote.fromJson({
          ...r.data['note'] as Map<String, dynamic>,
          'attachments': r.data['attachments'],
        });
      });

  Future<AppResult<ClinicalNote>> createNote(
    String org,
    String patientId, {
    required String title,
    required String content,
    required bool visibleToPatient,
    required String idempotencyKey,
  }) =>
      _call(() async {
        final r = await _dio.post(
          '${_patient(org, patientId)}/notes',
          data: {'title': title, 'content': content, 'visibleToPatient': visibleToPatient},
          options: Options(headers: {'Idempotency-Key': idempotencyKey}),
        );
        return ClinicalNote.fromJson(r.data['note'] as Map<String, dynamic>);
      });

  Future<AppResult<ClinicalNote>> correctNote(
    String org,
    String patientId,
    String noteId, {
    required int expectedVersion,
    required String title,
    required String content,
    required String reason,
    required bool visibleToPatient,
  }) =>
      _call(() async {
        final r = await _dio.post('${_patient(org, patientId)}/notes/$noteId/versions', data: {
          'expectedVersion': expectedVersion,
          'title': title,
          'content': content,
          'reason': reason,
          'visibleToPatient': visibleToPatient,
        });
        return ClinicalNote.fromJson(r.data['note'] as Map<String, dynamic>);
      });

  Future<AppResult<List<ClinicalNote>>> versions(String org, String patientId, String noteId) =>
      _call(() async {
        final r = await _dio.get('${_patient(org, patientId)}/notes/$noteId/versions');
        return (r.data['versions'] as List<dynamic>)
            .map((v) => ClinicalNote.fromJson(v as Map<String, dynamic>))
            .toList();
      });

  // ── adjuntos (HU-015, HU-020a) ──
  /// Pide el formulario firmado, sube el archivo a S3 y lo registra (AP-56).
  Future<AppResult<NoteAttachment>> uploadAttachment(
    String org,
    String patientId,
    String noteId, {
    required String fileName,
    required String contentType,
    required Uint8List bytes,
  }) =>
      _call(() async {
        final base = '${_patient(org, patientId)}/notes/$noteId/attachments';
        final t = await _dio.post('$base/upload-url', data: {'contentType': contentType});
        final ticket = UploadTicket.fromJson(t.data['upload'] as Map<String, dynamic>);
        if (bytes.length > ticket.maxBytes) {
          throw DioException(
            requestOptions: RequestOptions(path: base),
            message: 'El archivo pasa de ${ticket.maxBytes ~/ (1024 * 1024)} MB.',
          );
        }
        // El archivo va al final del formulario: S3 ignora los campos que vienen después.
        await _storage.post<void>(
          ticket.url,
          data: FormData.fromMap({
            ...ticket.fields,
            'file': MultipartFile.fromBytes(bytes, filename: fileName),
          }),
        );
        final r = await _dio.post(base, data: {
          'attachmentId': ticket.attachmentId,
          'fileName': fileName,
          'contentType': contentType,
        });
        return NoteAttachment.fromJson(r.data['attachment'] as Map<String, dynamic>);
      });

  Future<AppResult<String>> downloadUrl(
    String org,
    String patientId,
    String noteId,
    String attachmentId,
  ) =>
      _call(() async {
        final r = await _dio
            .get('${_patient(org, patientId)}/notes/$noteId/attachments/$attachmentId/download');
        return r.data['url'] as String;
      });

  // ── acceso desde la organización (HU-018, HU-019) ──
  Future<AppResult<PatientAccessView>> accessView(String org, String patientId) => _call(() async {
        final r = await _dio.get('${_patient(org, patientId)}/access');
        return PatientAccessView.fromJson(r.data as Map<String, dynamic>);
      });

  Future<AppResult<DoctorAccess>> requestAccess(
    String org,
    String patientId, {
    required String reason,
    required String scope,
    required int days,
  }) =>
      _call(() async {
        final r = await _dio.post('${_patient(org, patientId)}/access-requests',
            data: {'reason': reason, 'scope': scope, 'days': days});
        return DoctorAccess.fromJson(r.data['access'] as Map<String, dynamic>);
      });

  Future<AppResult<DoctorAccess>> decideAsAuthority(
    String org,
    String patientId,
    String doctorUserId, {
    required bool grant,
    required String reason,
    int? days,
  }) =>
      _call(() async {
        final r =
            await _dio.post('${_patient(org, patientId)}/access/$doctorUserId/decision', data: {
          'decision': grant ? 'GRANT' : 'REJECT',
          'reason': reason,
          'days': ?days,
        });
        return DoctorAccess.fromJson(r.data['access'] as Map<String, dynamic>);
      });

  Future<AppResult<DoctorAccess>> revokeAsAuthority(
    String org,
    String patientId,
    String doctorUserId,
    String reason,
  ) =>
      _call(() async {
        final r = await _dio.post('${_patient(org, patientId)}/access/$doctorUserId/revoke',
            data: {'reason': reason});
        return DoctorAccess.fromJson(r.data['access'] as Map<String, dynamic>);
      });

  Future<AppResult<List<AccessEvent>>> accessEvents(String org, String patientId) =>
      _call(() async {
        final r = await _dio.get('${_patient(org, patientId)}/access/events');
        return (r.data['events'] as List<dynamic>)
            .map((e) => AccessEvent.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  Future<AppResult<List<DoctorAccess>>> inbox(String org) => _call(() async {
        final r = await _dio.get('/organizations/$org/access-requests');
        return _accesses(r.data['requests']);
      });

  Future<AppResult<List<DoctorAccess>>> myPatients(String org, {String status = 'ACTIVE'}) =>
      _call(() async {
        final r =
            await _dio.get('/organizations/$org/my-patients', queryParameters: {'status': status});
        return _accesses(r.data['patients']);
      });

  // ── el paciente o su tutor (HU-019, HU-020) ──
  Future<AppResult<List<HistoryOrganization>>> history({String? patientId}) => _call(() async {
        final r = await _dio.get('${_subject(patientId)}/history');
        return (r.data['organizations'] as List<dynamic>)
            .map((o) => HistoryOrganization.fromJson(o as Map<String, dynamic>))
            .toList();
      });

  Future<AppResult<String>> historyDownloadUrl(
    String org,
    String noteId,
    String attachmentId, {
    String? patientId,
  }) =>
      _call(() async {
        final r = await _dio.get('${_subject(patientId)}/history/$org/notes/$noteId'
            '/attachments/$attachmentId/download');
        return r.data['url'] as String;
      });

  Future<AppResult<List<DoctorAccess>>> subjectAccesses({String? patientId}) => _call(() async {
        final r = await _dio.get('${_subject(patientId)}/access-requests');
        return _accesses(r.data['accesses']);
      });

  Future<AppResult<DoctorAccess>> decideAsSubject(
    String org,
    String doctorUserId, {
    required bool grant,
    String? reason,
    int? days,
    String? patientId,
  }) =>
      _call(() async {
        final r =
            await _dio.post('${_subject(patientId)}/access/$org/$doctorUserId/decision', data: {
          'decision': grant ? 'GRANT' : 'REJECT',
          if (reason != null && reason.isNotEmpty) 'reason': reason,
          'days': ?days,
        });
        return DoctorAccess.fromJson(r.data['access'] as Map<String, dynamic>);
      });

  Future<AppResult<DoctorAccess>> revokeAsSubject(
    String org,
    String doctorUserId,
    String reason, {
    String? patientId,
  }) =>
      _call(() async {
        final r = await _dio.post('${_subject(patientId)}/access/$org/$doctorUserId/revoke',
            data: {'reason': reason});
        return DoctorAccess.fromJson(r.data['access'] as Map<String, dynamic>);
      });

  // ── signos vitales (Épica 4, HU-021..HU-023) ──
  List<VitalTypeInfo> _types(dynamic list) => (list as List<dynamic>)
      .map((t) => VitalTypeInfo.fromJson(t as Map<String, dynamic>))
      .toList();

  /// Última toma y el catálogo de tipos (AP-67).
  Future<AppResult<(VitalSigns?, List<VitalTypeInfo>)>> latestVitals(
    String org,
    String patientId,
  ) =>
      _call(() async {
        final r = await _dio.get('${_patient(org, patientId)}/vitals/latest');
        final latest = r.data['latest'];
        return (
          latest is Map<String, dynamic> ? VitalSigns.fromJson(latest) : null,
          _types(r.data['types']),
        );
      });

  /// Serie del periodo, de la más antigua a la más reciente (AP-66).
  Future<AppResult<List<VitalSigns>>> vitalsSeries(
    String org,
    String patientId, {
    required DateTime from,
  }) =>
      _call(() async {
        final r = await _dio.get('${_patient(org, patientId)}/vitals',
            queryParameters: {'from': from.toUtc().toIso8601String()});
        return (r.data['vitals'] as List<dynamic>)
            .map((v) => VitalSigns.fromJson(v as Map<String, dynamic>))
            .toList();
      });

  Future<AppResult<VitalSigns>> recordVitals(
    String org,
    String patientId, {
    required Map<String, double> values,
    required DateTime measuredAt,
    required String idempotencyKey,
    String note = '',
  }) =>
      _call(() async {
        final r = await _dio.post(
          '${_patient(org, patientId)}/vitals',
          data: {
            'values': values,
            'measuredAt': measuredAt.toUtc().toIso8601String(),
            if (note.isNotEmpty) 'note': note,
          },
          options: Options(headers: {'Idempotency-Key': idempotencyKey}),
        );
        return VitalSigns.fromJson(r.data['vitals'] as Map<String, dynamic>);
      });

  /// Signos vitales del propio paciente o de un representado, por organización.
  Future<AppResult<(List<VitalTypeInfo>, List<OrganizationVitals>)>> subjectVitals({
    String? patientId,
    required DateTime from,
  }) =>
      _call(() async {
        final r = await _dio.get('${_subject(patientId)}/vitals',
            queryParameters: {'from': from.toUtc().toIso8601String()});
        return (
          _types(r.data['types']),
          (r.data['organizations'] as List<dynamic>)
              .map((o) => OrganizationVitals.fromJson(o as Map<String, dynamic>))
              .toList(),
        );
      });

  Future<AppResult<VitalSigns>> recordSubjectVitals(
    String org, {
    required Map<String, double> values,
    required DateTime measuredAt,
    required String idempotencyKey,
    String note = '',
    String? patientId,
  }) =>
      _call(() async {
        final r = await _dio.post(
          '${_subject(patientId)}/vitals',
          data: {
            'organizationId': org,
            'values': values,
            'measuredAt': measuredAt.toUtc().toIso8601String(),
            if (note.isNotEmpty) 'note': note,
          },
          options: Options(headers: {'Idempotency-Key': idempotencyKey}),
        );
        return VitalSigns.fromJson(r.data['vitals'] as Map<String, dynamic>);
      });
}
