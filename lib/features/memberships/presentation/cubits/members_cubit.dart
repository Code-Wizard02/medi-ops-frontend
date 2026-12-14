import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../domain/entities/membership.dart';
import '../../domain/repositories/memberships_repository.dart';
import 'members_state.dart';

class MembersCubit extends Cubit<MembersState> {
  MembersCubit(this._repository) : super(const MembersInitial());

  final MembershipsRepository _repository;

  /// Páginas de 100 como máximo; un equipo no pasa de unas cuantas.
  static const _pageSize = 100;
  static const _maxPages = 10;

  /// Carga el equipo completo. Con [silent] no pasa por «cargando» (tras un cambio).
  Future<void> load(String organizationId, {bool silent = false}) async {
    if (!silent || state is! MembersLoaded) emit(const MembersLoading());
    final members = <Membership>[];
    String? next;
    for (var page = 0; page < _maxPages; page++) {
      final result = await _repository.getMembers(
        organizationId: organizationId,
        limit: _pageSize,
        nextToken: next,
      );
      switch (result) {
        case Success(value: final list):
          members.addAll(list.items);
          next = list.nextToken;
        case FailureResult(failure: final failure):
          if (!silent || state is! MembersLoaded) emit(MembersFailureState(failure.message));
          return;
      }
      if (next == null) break;
    }
    members.sort((a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));
    emit(MembersLoaded(members));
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
        await load(organizationId, silent: true);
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
        await load(organizationId, silent: true);
        return null;
      case FailureResult(failure: final failure):
        return failure.message;
    }
  }
}
