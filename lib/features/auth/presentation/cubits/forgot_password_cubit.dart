import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../application/use_cases/forgot_password.dart';
import '../../domain/errors/auth_failure.dart';
import '../../domain/value_objects/email.dart';

import 'forgot_password_state.dart';

class ForgotPasswordCubit extends Cubit<ForgotPasswordState> {
  ForgotPasswordCubit({
    required ForgotPassword forgotPasswordUseCase,
  })  : _forgotPasswordUseCase = forgotPasswordUseCase,
        super(const ForgotPasswordInitial());

  final ForgotPassword _forgotPasswordUseCase;

  Future<void> requestPasswordReset(String email) async {
    emit(const ForgotPasswordLoading());

    final emailVo = Email(email);
    if (!emailVo.isValid) {
      emit(ForgotPasswordFailure(emailVo.validate()!));
      return;
    }

    final result = await _forgotPasswordUseCase(
      ForgotPasswordParams(email: emailVo),
    );

    switch (result) {
      case Success<void>():
        emit(ForgotPasswordSuccess(email));
      case FailureResult<void>(failure: final failure):
        if (failure is TooManyRequestsFailure) {
          emit(const ForgotPasswordFailure('Has excedido el límite de solicitudes. Intenta más tarde.'));
        } else {
          emit(ForgotPasswordFailure(failure.message));
        }
    }
  }
}
