import 'package:dio/dio.dart';

import '../../../core/errors/dio_exception_extension.dart';
import '../../../core/result/app_result.dart';
import '../domain/administration_models.dart';

/// Acceso a la API de indicadores y auditoría (Épica 10, HU-049..HU-052).
///
/// Todo va por la organización activa; el servidor vuelve a exigir `dashboard.read` o
/// `audit.read` en cada petición (D-07).
class AdministrationRepository {
  AdministrationRepository(this._dio);

  final Dio _dio;

  Future<AppResult<T>> _call<T>(Future<T> Function() run) async {
    try {
      return Success(await run());
    } on DioException catch (e) {
      final data = e.response?.data;
      final code = data is Map<String, dynamic>
          ? data['code'] as String?
          : null;
      return FailureResult(
        AdministrationFailure(
          e.userFriendlyMessage ?? 'No se pudo completar la operación.',
          code: code,
        ),
      );
    } catch (_) {
      return const FailureResult(
        AdministrationFailure('Respuesta inesperada del servidor.'),
      );
    }
  }

  AuditPage _page(dynamic data) => AuditPage([
    for (final r in (data['records'] as List<dynamic>))
      AuditRecord.fromJson(r as Map<String, dynamic>),
  ], data['nextToken'] as String?);

  // ── HU-049 ──
  /// `granularity` DAY (fechas AAAA-MM-DD, 31 días como mucho) o MONTH (AAAA-MM).
  Future<AppResult<Dashboard>> dashboard(
    String org, {
    required String granularity,
    required String from,
    required String to,
  }) => _call(() async {
    final r = await _dio.get(
      '/organizations/$org/dashboard',
      queryParameters: {'granularity': granularity, 'from': from, 'to': to},
    );
    return Dashboard.fromJson(r.data as Map<String, dynamic>);
  });

  // ── HU-052 ──
  Future<AppResult<AuditPage>> byDay(
    String org, {
    required DateTime day,
    AuditFilters filters = const AuditFilters(),
    String? nextToken,
  }) => _call(() async {
    final r = await _dio.get(
      '/organizations/$org/audit',
      queryParameters: {
        'date': isoDay(day),
        ...filters.toQuery(),
        'nextToken': ?nextToken,
      },
    );
    return _page(r.data);
  });

  // ── HU-051 ──
  Future<AppResult<AuditPage>> byActor(
    String org,
    String actorId, {
    required DateTime from,
    required DateTime to,
    AuditFilters filters = const AuditFilters(),
    String? nextToken,
  }) => _call(() async {
    final r = await _dio.get(
      '/organizations/$org/audit/actors/${Uri.encodeComponent(actorId)}',
      queryParameters: {
        'from': isoDay(from),
        'to': isoDay(to),
        ...filters.toQuery(),
        'nextToken': ?nextToken,
      },
    );
    return _page(r.data);
  });

  /// El día en CSV, 1000 filas por llamada; la exportación queda auditada.
  Future<AppResult<AuditExport>> export(
    String org, {
    required DateTime day,
    AuditFilters filters = const AuditFilters(),
    String? nextToken,
  }) => _call(() async {
    final r = await _dio.post(
      '/organizations/$org/audit/exports',
      data: {
        'date': isoDay(day),
        ...filters.toQuery(),
        'nextToken': ?nextToken,
      },
    );
    return AuditExport.fromJson(r.data as Map<String, dynamic>);
  });
}
