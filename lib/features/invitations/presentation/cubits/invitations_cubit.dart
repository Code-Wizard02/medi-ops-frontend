import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../application/use_cases/accept_invitation.dart';
import '../../application/use_cases/get_invitation_details.dart';
import '../../application/use_cases/get_my_invitations.dart';
import 'invitations_state.dart';

class InvitationsCubit extends Cubit<InvitationsState> {
  InvitationsCubit({
    required GetInvitationDetails getInvitationDetailsUseCase,
    required GetMyInvitations getMyInvitationsUseCase,
    required AcceptInvitation acceptInvitationUseCase,
  })  : _getInvitationDetailsUseCase = getInvitationDetailsUseCase,
        _getMyInvitationsUseCase = getMyInvitationsUseCase,
        _acceptInvitationUseCase = acceptInvitationUseCase,
        super(const InvitationsInitial());

  final GetInvitationDetails _getInvitationDetailsUseCase;
  final GetMyInvitations _getMyInvitationsUseCase;
  final AcceptInvitation _acceptInvitationUseCase;

  Future<void> fetchInvitationDetails(String token) async {
    emit(const InvitationsLoading());

    final result = await _getInvitationDetailsUseCase(
      GetInvitationDetailsParams(token: token),
    );

    switch (result) {
      case Success(value: final invitation):
        emit(InvitationDetailsLoaded(invitation));
      case FailureResult(failure: final failure):
        emit(InvitationsFailureState(failure.message));
    }
  }

  Future<void> fetchMyInvitations() async {
    emit(const InvitationsLoading());

    final result = await _getMyInvitationsUseCase(const NoParams());

    switch (result) {
      case Success(value: final invitations):
        emit(MyInvitationsLoaded(invitations));
      case FailureResult(failure: final failure):
        emit(InvitationsFailureState(failure.message));
    }
  }

  Future<void> acceptInvitation(String token) async {
    emit(const InvitationsLoading());

    final result = await _acceptInvitationUseCase(
      AcceptInvitationParams(token: token),
    );

    switch (result) {
      case Success():
        emit(const InvitationAccepted());
      case FailureResult(failure: final failure):
        emit(InvitationsFailureState(failure.message));
    }
  }
}
