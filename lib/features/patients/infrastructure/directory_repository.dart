import 'package:dio/dio.dart';

import '../../../core/domain/entities/paginated_list.dart';
import '../../../core/errors/dio_exception_extension.dart';
import '../../../core/network/idempotency_key.dart';
import '../../../core/result/app_result.dart';
import '../domain/directory_models.dart';
import '../domain/patient_models.dart';

/// Repositorio del directorio público de organizaciones y solicitudes de alta
/// de pacientes (HU-008d, AP-140..AP-146).
class DirectoryRepository {
  DirectoryRepository(this._dio);

  final Dio _dio;

  Future<AppResult<T>> _call<T>(Future<T> Function() run) async {
    try {
      return Success(await run());
    } on DioException catch (e) {
      final data = e.response?.data;
      final extra = data is Map<String, dynamic> ? data : <String, dynamic>{};
      return FailureResult(
        PatientsFailure(
          e.userFriendlyMessage ?? 'No se pudo completar la operación.',
          code: extra['code'] as String?,
          extra: extra,
        ),
      );
    } catch (_) {
      return const FailureResult(
        PatientsFailure('Respuesta inesperada del servidor.'),
      );
    }
  }

  /// AP-140: Busca organizaciones visibles en el directorio (mínimo 2 caracteres).
  Future<AppResult<PaginatedList<DirectoryOrganization>>> searchDirectory(
    String query, {
    int limit = 20,
    String? nextToken,
  }) =>
      _call(() async {
        final r = await _dio.get<Map<String, dynamic>>(
          '/organizations/directory',
          queryParameters: {
            'q': query.trim(),
            'limit': limit,
            'nextToken': ?nextToken,
          },
        );
        final data = r.data ?? const {};
        return PaginatedList(
          items: (data['organizations'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(DirectoryOrganization.fromJson)
              .toList(),
          nextToken: data['nextToken'] as String?,
        );
      });

  /// AP-141: Actualiza visibilidad en el directorio público y ciudad (`org.admin`).
  Future<AppResult<DirectorySettingsResult>> updateOrganizationDirectory(
    String organizationId, {
    required bool inDirectory,
    String? city,
  }) =>
      _call(() async {
        final trimmedCity = city?.trim();
        final r = await _dio.put<Map<String, dynamic>>(
          '/organizations/$organizationId/directory',
          data: {
            'inDirectory': inDirectory,
            if (trimmedCity != null && trimmedCity.isNotEmpty)
              'city': trimmedCity,
          },
        );
        return DirectorySettingsResult.fromJson(r.data ?? const {});
      });

  /// AP-142: Envía una solicitud de alta del usuario hacia una organización.
  Future<AppResult<PatientJoinRequest>> submitJoinRequest(
    CreateJoinRequestInput input, {
    String? idempotencyKey,
  }) =>
      _call(() async {
        final r = await _dio.post<Map<String, dynamic>>(
          '/users/me/organization-requests',
          data: input.toJson(),
          options: Options(
            headers: {
              'Idempotency-Key': idempotencyKey ?? IdempotencyKey.generate(),
            },
          ),
        );
        final data = r.data ?? const {};
        final req = data['request'] is Map<String, dynamic>
            ? data['request'] as Map<String, dynamic>
            : data;
        return PatientJoinRequest.fromJson(req);
      });

  /// AP-144: Lista las solicitudes de alta enviadas por el usuario autenticado.
  Future<AppResult<PaginatedList<PatientJoinRequest>>> listMyJoinRequests({
    int limit = 25,
    String? nextToken,
  }) =>
      _call(() async {
        final r = await _dio.get<Map<String, dynamic>>(
          '/users/me/organization-requests',
          queryParameters: {
            'limit': limit,
            'nextToken': ?nextToken,
          },
        );
        final data = r.data ?? const {};
        return PaginatedList(
          items: (data['requests'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(PatientJoinRequest.fromJson)
              .toList(),
          nextToken: data['nextToken'] as String?,
        );
      });

  /// AP-146: Cancela una solicitud pendiente del propio usuario.
  Future<AppResult<PatientJoinRequest>> cancelMyJoinRequest(
    String organizationId,
  ) =>
      _call(() async {
        final r = await _dio.post<Map<String, dynamic>>(
          '/users/me/organization-requests/$organizationId/cancel',
        );
        final data = r.data ?? const {};
        final req = data['request'] is Map<String, dynamic>
            ? data['request'] as Map<String, dynamic>
            : data;
        return PatientJoinRequest.fromJson(req);
      });

  /// AP-143: Lista las solicitudes pendientes de alta en la organización (`patients.write`).
  Future<AppResult<PaginatedList<PatientJoinRequest>>>
      listOrganizationJoinRequests(
    String organizationId, {
    int limit = 25,
    String? nextToken,
  }) =>
          _call(() async {
            final r = await _dio.get<Map<String, dynamic>>(
              '/organizations/$organizationId/patient-join-requests',
              queryParameters: {
                'limit': limit,
                'nextToken': ?nextToken,
              },
            );
            final data = r.data ?? const {};
            return PaginatedList(
              items: (data['requests'] as List<dynamic>? ?? const [])
                  .whereType<Map<String, dynamic>>()
                  .map(PatientJoinRequest.fromJson)
                  .toList(),
              nextToken: data['nextToken'] as String?,
            );
          });

  /// AP-145: Aprueba una solicitud de alta (`patients.write`).
  ///
  /// Crea o asocia el expediente sin vincular automáticamente `User↔Patient`
  /// (HU-008b sigue siendo un flujo separado).
  Future<AppResult<ApproveJoinRequestResult>> approveJoinRequest(
    String organizationId,
    String userId, {
    ApproveJoinRequestInput? input,
    String? idempotencyKey,
  }) =>
      _call(() async {
        final r = await _dio.post<Map<String, dynamic>>(
          '/organizations/$organizationId/patient-join-requests/$userId/approve',
          data: input?.toJson() ?? const <String, dynamic>{},
          options: Options(
            headers: {
              'Idempotency-Key': idempotencyKey ?? IdempotencyKey.generate(),
            },
          ),
        );
        return ApproveJoinRequestResult.fromJson(r.data ?? const {});
      });

  /// AP-146: Rechaza una solicitud de alta con motivo obligatorio (5..500 caracteres).
  Future<AppResult<PatientJoinRequest>> rejectJoinRequest(
    String organizationId,
    String userId, {
    required String reason,
  }) =>
      _call(() async {
        final r = await _dio.post<Map<String, dynamic>>(
          '/organizations/$organizationId/patient-join-requests/$userId/reject',
          data: {'reason': reason.trim()},
        );
        final data = r.data ?? const {};
        final req = data['request'] is Map<String, dynamic>
            ? data['request'] as Map<String, dynamic>
            : data;
        return PatientJoinRequest.fromJson(req);
      });
}
