import 'package:equatable/equatable.dart';

import '../../domain/entities/invitation.dart';

sealed class InvitationsState extends Equatable {
  const InvitationsState();

  @override
  List<Object?> get props => [];
}

class InvitationsInitial extends InvitationsState {
  const InvitationsInitial();
}

class InvitationsLoading extends InvitationsState {
  const InvitationsLoading();
}

class InvitationDetailsLoaded extends InvitationsState {
  const InvitationDetailsLoaded(this.invitation);

  final Invitation invitation;

  @override
  List<Object?> get props => [invitation];
}

class MyInvitationsLoaded extends InvitationsState {
  const MyInvitationsLoaded(this.invitations);

  final List<Invitation> invitations;

  @override
  List<Object?> get props => [invitations];
}

class InvitationAccepted extends InvitationsState {
  const InvitationAccepted();
}

class InvitationsFailureState extends InvitationsState {
  const InvitationsFailureState(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}
