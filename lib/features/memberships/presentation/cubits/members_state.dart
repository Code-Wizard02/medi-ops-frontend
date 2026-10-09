import 'package:equatable/equatable.dart';

import '../../../../core/domain/entities/paginated_list.dart';
import '../../domain/entities/membership.dart';

sealed class MembersState extends Equatable {
  const MembersState();

  @override
  List<Object?> get props => [];
}

class MembersInitial extends MembersState {
  const MembersInitial();
}

class MembersLoading extends MembersState {
  const MembersLoading();
}

class MembersLoaded extends MembersState {
  const MembersLoaded(this.paginatedList);

  final PaginatedList<Membership> paginatedList;

  @override
  List<Object?> get props => [paginatedList];
}

class MembersFailureState extends MembersState {
  const MembersFailureState(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}