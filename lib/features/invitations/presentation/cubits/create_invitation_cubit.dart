import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../application/use_cases/create_invitation.dart';

sealed class CreateInvitationState extends Equatable {
  const CreateInvitationState();

  @override
  List<Object?> get props => [];
}

class CreateInvitationInitial extends CreateInvitationState {
  const CreateInvitationInitial();
}

class CreateInvitationLoading extends CreateInvitationState {
  const CreateInvitationLoading();
}

class CreateInvitationSuccess extends CreateInvitationState {
  const CreateInvitationSuccess(this.token);

  final String token;

  @override
  List<Object?> get props => [token];
}

class CreateInvitationFailure extends CreateInvitationState {
  const CreateInvitationFailure(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

class CreateInvitationCubit extends Cubit<CreateInvitationState> {
  CreateInvitationCubit(this._createInvitationUseCase)
      : super(const CreateInvitationInitial());

  final CreateInvitation _createInvitationUseCase;

  Future<void> submit({
    required String organizationId,
    required String email,
    required String governanceRole,
    required String operationalRole,
    int? expiresInDays,
  }) async {
    emit(const CreateInvitationLoading());

    final result = await _createInvitationUseCase(
      CreateInvitationParams(
        organizationId: organizationId,
        email: email,
        governanceRole: governanceRole,
        operationalRole: operationalRole,
        expiresInDays: expiresInDays,
      ),
    );

    switch (result) {
      case Success(value: final token):
        emit(CreateInvitationSuccess(token));
      case FailureResult(failure: final failure):
        emit(CreateInvitationFailure(failure.message));
    }
  }
}