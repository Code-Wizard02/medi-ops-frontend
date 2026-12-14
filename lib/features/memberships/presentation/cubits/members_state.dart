import 'package:equatable/equatable.dart';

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

/// El equipo completo de la clínica (activas y suspendidas).
class MembersLoaded extends MembersState {
  const MembersLoaded(this.members);

  final List<Membership> members;

  List<Membership> get active => members.where((m) => m.status != 'SUSPENDED').toList();
  List<Membership> get suspended => members.where((m) => m.status == 'SUSPENDED').toList();

  @override
  List<Object?> get props => [members];
}

class MembersFailureState extends MembersState {
  const MembersFailureState(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}
