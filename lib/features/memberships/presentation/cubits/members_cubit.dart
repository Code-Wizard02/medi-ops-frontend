import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../domain/repositories/memberships_repository.dart';
import 'members_state.dart';

class MembersCubit extends Cubit<MembersState> {
  MembersCubit(this._repository) : super(const MembersInitial());

  final MembershipsRepository _repository;

  // Filtros vigentes (HU-007): se conservan al refrescar tras un cambio.
  String? statusFilter;
  String? governanceRoleFilter;
  String? operationalRoleFilter;

  bool get hasFilters =>
      statusFilter != null ||
      governanceRoleFilter != null ||
      operationalRoleFilter != null;

  Future<void> applyFilters({
    required String organizationId,
    String? status,
    String? governanceRole,
    String? operationalRole,
  }) {
    statusFilter = status;
    governanceRoleFilter = governanceRole;
    operationalRoleFilter = operationalRole;
    return fetchMembers(organizationId: organizationId);
  }

  Future<void> fetchMembers({
    required String organizationId,
    int limit = 20,
    String? nextToken,
  }) async {
    emit(const MembersLoading());

    final result = await _repository.getMembers(
      organizationId: organizationId,
      status: statusFilter,
      governanceRole: governanceRoleFilter,
      operationalRole: operationalRoleFilter,
      limit: limit,
      nextToken: nextToken,
    );

    switch (result) {
      case Success(value: final paginatedList):
        emit(MembersLoaded(paginatedList));
      case FailureResult(failure: final failure):
        emit(MembersFailureState(failure.message));
    }
  }

  Future<void> loadMore({
    required String organizationId,
    int limit = 20,
  }) async {
    final currentState = state;
    if (currentState is! MembersLoaded ||
        currentState.paginatedList.nextToken == null) {
      return;
    }

    final result = await _repository.getMembers(
      organizationId: organizationId,
      status: statusFilter,
      governanceRole: governanceRoleFilter,
      operationalRole: operationalRoleFilter,
      limit: limit,
      nextToken: currentState.paginatedList.nextToken,
    );

    switch (result) {
      case Success(value: final paginatedList):
        final newItems = [
          ...currentState.paginatedList.items,
          ...paginatedList.items
        ];
        emit(MembersLoaded(paginatedList.copyWith(items: newItems)));
      case FailureResult(failure: final failure):
        emit(MembersFailureState(failure.message));
    }
  }

  /// Devuelve el mensaje de error, o null si el cambio se aplicó.
  Future<String?> updateMemberRoles({
    required String organizationId,
    required String userId,
    String? governanceRole,
    String? operationalRole,
    String? reason,
  }) async {
    final result = await _repository.updateMemberRoles(
      organizationId: organizationId,
      userId: userId,
      governanceRole: governanceRole,
      operationalRole: operationalRole,
      reason: reason,
    );

    switch (result) {
      case Success():
        await fetchMembers(organizationId: organizationId);
        return null;
      case FailureResult(failure: final failure):
        return failure.message;
    }
  }

  /// Devuelve el mensaje de error, o null si el cambio se aplicó.
  Future<String?> updateMemberStatus({
    required String organizationId,
    required String userId,
    required String status,
    String? reason,
  }) async {
    final result = await _repository.updateMemberStatus(
      organizationId: organizationId,
      userId: userId,
      status: status,
      reason: reason,
    );

    switch (result) {
      case Success():
        await fetchMembers(organizationId: organizationId);
        return null;
      case FailureResult(failure: final failure):
        return failure.message;
    }
  }
}
