import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../domain/repositories/memberships_repository.dart';
import 'membership_requests_state.dart';

class MembershipRequestsCubit extends Cubit<MembershipRequestsState> {
  MembershipRequestsCubit(this._repository)
      : super(const MembershipRequestsInitial());

  final MembershipsRepository _repository;
  String? _lastOrganizationId;
  String? _lastStatus;
  int _lastLimit = 20;

  Future<void> fetchRequests({
    required String organizationId,
    String? status,
    int limit = 20,
    String? nextToken,
  }) async {
    _lastOrganizationId = organizationId;
    _lastStatus = status;
    _lastLimit = limit;

    emit(const MembershipRequestsLoading());

    final result = await _repository.getMembershipRequests(
      organizationId: organizationId,
      status: status,
      limit: limit,
      nextToken: nextToken,
    );

    switch (result) {
      case Success(value: final paginatedList):
        emit(MembershipRequestsLoaded(paginatedList));
      case FailureResult(failure: final failure):
        emit(MembershipRequestsFailureState(failure.message));
    }
  }

  Future<void> resolveRequest({
    required String organizationId,
    required String userId,
    required String decision,
    required String reason,
    required String idempotencyKey,
  }) async {
    final previousState = state;
    emit(const MembershipRequestsLoading());

    final result = await _repository.resolveMembershipRequest(
      organizationId: organizationId,
      userId: userId,
      decision: decision,
      reason: reason,
      idempotencyKey: idempotencyKey,
    );

    switch (result) {
      case Success():
        emit(const MembershipRequestActionSuccess());
        if (_lastOrganizationId != null) {
          await fetchRequests(
            organizationId: _lastOrganizationId!,
            status: _lastStatus,
            limit: _lastLimit,
          );
        }
      case FailureResult(failure: final failure):
        emit(MembershipRequestsFailureState(failure.message));
        if (previousState is MembershipRequestsLoaded) {
          emit(previousState);
        }
    }
  }

  Future<void> loadMore() async {
    final currentState = state;
    if (currentState is! MembershipRequestsLoaded ||
        currentState.paginatedList.nextToken == null ||
        _lastOrganizationId == null) {
      return;
    }

    final result = await _repository.getMembershipRequests(
      organizationId: _lastOrganizationId!,
      status: _lastStatus,
      limit: _lastLimit,
      nextToken: currentState.paginatedList.nextToken,
    );

    switch (result) {
      case Success(value: final paginatedList):
        final newItems = [
          ...currentState.paginatedList.items,
          ...paginatedList.items
        ];
        emit(MembershipRequestsLoaded(paginatedList.copyWith(items: newItems)));
      case FailureResult(failure: final failure):
        emit(MembershipRequestsFailureState(failure.message));
    }
  }
}