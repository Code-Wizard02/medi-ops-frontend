import 'package:equatable/equatable.dart';

import '../../../../core/domain/entities/paginated_list.dart';
import '../../domain/entities/membership_request.dart';

sealed class MembershipRequestsState extends Equatable {
  const MembershipRequestsState();

  @override
  List<Object?> get props => [];
}

class MembershipRequestsInitial extends MembershipRequestsState {
  const MembershipRequestsInitial();
}

class MembershipRequestsLoading extends MembershipRequestsState {
  const MembershipRequestsLoading();
}

class MembershipRequestsLoaded extends MembershipRequestsState {
  const MembershipRequestsLoaded(this.paginatedList);

  final PaginatedList<MembershipRequest> paginatedList;

  @override
  List<Object?> get props => [paginatedList];
}

class MembershipRequestActionSuccess extends MembershipRequestsState {
  const MembershipRequestActionSuccess();
}

class MembershipRequestsFailureState extends MembershipRequestsState {
  const MembershipRequestsFailureState(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}