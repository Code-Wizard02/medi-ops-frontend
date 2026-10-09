import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../domain/repositories/memberships_repository.dart';
import 'members_state.dart';

class MembersCubit extends Cubit<MembersState> {
  MembersCubit(this._repository) : super(const MembersInitial());

  final MembershipsRepository _repository;

  Future<void> fetchMembers({
    required String organizationId,
    String? status,
    String? governanceRole,
    String? operationalRole,
    int limit = 20,
    String? nextToken,
  }) async {
    emit(const MembersLoading());

    final result = await _repository.getMembers(
      organizationId: organizationId,
      status: status,
      governanceRole: governanceRole,
      operationalRole: operationalRole,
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
    String? status,
    String? governanceRole,
    String? operationalRole,
    int limit = 20,
  }) async {
    final currentState = state;
    if (currentState is! MembersLoaded ||
        currentState.paginatedList.nextToken == null) {
      return;
    }

    final result = await _repository.getMembers(
      organizationId: organizationId,
      status: status,
      governanceRole: governanceRole,
      operationalRole: operationalRole,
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

  Future<void> updateMemberRoles({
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

    if (result is Success) {
      await fetchMembers(organizationId: organizationId);
    }
  }

  Future<void> updateMemberStatus({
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

    if (result is Success) {
      await fetchMembers(organizationId: organizationId);
    }
  }
}