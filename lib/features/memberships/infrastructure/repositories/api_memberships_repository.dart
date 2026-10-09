import 'package:dio/dio.dart';

import '../../../../core/domain/entities/paginated_list.dart';
import '../../../../core/errors/dio_exception_extension.dart';
import '../../../../core/result/app_result.dart';
import '../../domain/entities/membership.dart';
import '../../domain/entities/membership_request.dart';
import '../../domain/errors/memberships_failure.dart';
import '../../domain/repositories/memberships_repository.dart';
import '../datasources/memberships_remote_datasource.dart';

class ApiMembershipsRepository implements MembershipsRepository {
  ApiMembershipsRepository(this._remoteDataSource);

  final MembershipsRemoteDataSource _remoteDataSource;

  @override
  Future<AppResult<PaginatedList<Membership>>> getMembers({
    required String organizationId,
    String? status,
    String? governanceRole,
    String? operationalRole,
    int limit = 20,
    String? nextToken,
  }) async {
    try {
      final result = await _remoteDataSource.getMembers(
        organizationId: organizationId,
        status: status,
        governanceRole: governanceRole,
        operationalRole: operationalRole,
        limit: limit,
        nextToken: nextToken,
      );
      return Success(result);
    } on DioException catch (e) {
      return FailureResult(
        MembershipsFailure(
            e.userFriendlyMessage ?? 'Error al obtener miembros.'),
      );
    } catch (e) {
      return const FailureResult(MembershipsFailure('Error inesperado.'));
    }
  }

  @override
  Future<AppResult<PaginatedList<MembershipRequest>>> getMembershipRequests({
    required String organizationId,
    String? status,
    int limit = 20,
    String? nextToken,
  }) async {
    try {
      final result = await _remoteDataSource.getMembershipRequests(
        organizationId: organizationId,
        status: status,
        limit: limit,
        nextToken: nextToken,
      );
      return Success(result);
    } on DioException catch (e) {
      return FailureResult(
        MembershipsFailure(
            e.userFriendlyMessage ?? 'Error al obtener solicitudes.'),
      );
    } catch (e) {
      return const FailureResult(MembershipsFailure('Error inesperado.'));
    }
  }

  @override
  Future<AppResult<void>> resolveMembershipRequest({
    required String organizationId,
    required String userId,
    required String decision,
    required String reason,
    required String idempotencyKey,
  }) async {
    try {
      await _remoteDataSource.resolveMembershipRequest(
        organizationId: organizationId,
        userId: userId,
        decision: decision,
        reason: reason,
        idempotencyKey: idempotencyKey,
      );
      return const Success(null);
    } on DioException catch (e) {
      return FailureResult(
        MembershipsFailure(
            e.userFriendlyMessage ?? 'Error al resolver la solicitud.'),
      );
    } catch (e) {
      return const FailureResult(MembershipsFailure('Error inesperado.'));
    }
  }

  @override
  Future<AppResult<void>> updateMemberRoles({
    required String organizationId,
    required String userId,
    String? governanceRole,
    String? operationalRole,
    String? reason,
  }) async {
    try {
      await _remoteDataSource.updateMemberRoles(
        organizationId: organizationId,
        userId: userId,
        governanceRole: governanceRole,
        operationalRole: operationalRole,
        reason: reason,
      );
      return const Success(null);
    } on DioException catch (e) {
      return FailureResult(
        MembershipsFailure(
            e.userFriendlyMessage ?? 'Error al actualizar roles.'),
      );
    } catch (e) {
      return const FailureResult(MembershipsFailure('Error inesperado.'));
    }
  }

  @override
  Future<AppResult<void>> updateMemberStatus({
    required String organizationId,
    required String userId,
    required String status,
    String? reason,
  }) async {
    try {
      await _remoteDataSource.updateMemberStatus(
        organizationId: organizationId,
        userId: userId,
        status: status,
        reason: reason,
      );
      return const Success(null);
    } on DioException catch (e) {
      return FailureResult(
        MembershipsFailure(
            e.userFriendlyMessage ?? 'Error al actualizar el estado.'),
      );
    } catch (e) {
      return const FailureResult(MembershipsFailure('Error inesperado.'));
    }
  }
}