import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/use_cases/forgot_password.dart';
import '../../domain/errors/auth_failure.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/value_object.dart';
import '../utils/auth_failure_mapper.dart';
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
    final validationError = <ValueObject>[emailVo].validateFirst();
    if (validationError != null) {
      emit(ForgotPasswordFailure(validationError));
      return;
    }

    final result = await _forgotPasswordUseCase(
      ForgotPasswordParams(email: emailVo),
    );

    result.fold(
      (_) => emit(ForgotPasswordSuccess(email)),
      (failure) => emit(ForgotPasswordFailure(
        failure is AuthFailure
            ? failure.toUserFriendlyMessage()
            : failure.message,
        problem: switch (failure) {
          TooManyRequestsFailure() => ForgotPasswordProblem.tooManyRequests,
          NetworkFailure() => ForgotPasswordProblem.offline,
          _ => ForgotPasswordProblem.other,
        },
      )),
    );
  }
}