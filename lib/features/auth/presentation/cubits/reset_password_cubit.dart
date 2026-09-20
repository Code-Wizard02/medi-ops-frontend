import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../application/use_cases/reset_password.dart';
import '../../domain/errors/auth_failure.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/password.dart';
import '../../domain/value_objects/verification_code.dart';

import 'reset_password_state.dart';

class ResetPasswordCubit extends Cubit<ResetPasswordState> {
  ResetPasswordCubit({
    required ResetPassword resetPasswordUseCase,
  })  : _resetPasswordUseCase = resetPasswordUseCase,
        super(const ResetPasswordInitial());

  final ResetPassword _resetPasswordUseCase;

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    emit(const ResetPasswordLoading());

    final emailVo = Email(email);
    final codeVo = VerificationCode(code);
    final passwordVo = Password(newPassword);

    if (!emailVo.isValid) {
      emit(ResetPasswordFailure(emailVo.validate()!));
      return;
    }
    if (!codeVo.isValid) {
      emit(ResetPasswordFailure(codeVo.validate()!));
      return;
    }
    if (!passwordVo.isValid) {
      emit(ResetPasswordFailure(passwordVo.validate()!));
      return;
    }

    final result = await _resetPasswordUseCase(
      ResetPasswordParams(
        email: emailVo,
        code: codeVo,
        newPassword: passwordVo,
      ),
    );

    switch (result) {
      case Success<void>():
        emit(const ResetPasswordSuccess());
      case FailureResult<void>(failure: final failure):
        if (failure is PasswordPolicyFailure) {
          emit(ResetPasswordFailure(failure.message));
        } else if (failure is UserNotFoundFailure) {
          emit(const ResetPasswordFailure('Usuario no encontrado o código expirado.'));
        } else {
          emit(ResetPasswordFailure(failure.message));
        }
    }
  }
}
