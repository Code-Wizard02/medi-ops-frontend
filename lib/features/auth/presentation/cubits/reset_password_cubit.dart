import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/use_cases/reset_password.dart';
import '../../domain/errors/auth_failure.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/password.dart';
import '../../domain/value_objects/value_object.dart';
import '../../domain/value_objects/verification_code.dart';
import '../utils/auth_failure_mapper.dart';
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

    final validationError =
        <ValueObject>[emailVo, codeVo, passwordVo].validateFirst();
    if (validationError != null) {
      emit(ResetPasswordFailure(
        validationError,
        problem: codeVo.validate() != null
            ? ResetPasswordProblem.wrongCode
            : ResetPasswordProblem.password,
      ));
      return;
    }

    final result = await _resetPasswordUseCase(
      ResetPasswordParams(
        email: emailVo,
        code: codeVo,
        newPassword: passwordVo,
      ),
    );

    result.fold(
      (_) => emit(const ResetPasswordSuccess()),
      (failure) => emit(ResetPasswordFailure(
        failure is AuthFailure
            ? failure.toUserFriendlyMessage()
            : failure.message,
        problem: switch (failure) {
          InvalidCodeFailure() => ResetPasswordProblem.wrongCode,
          ExpiredCodeFailure() => ResetPasswordProblem.expiredCode,
          TooManyRequestsFailure() => ResetPasswordProblem.tooManyAttempts,
          PasswordPolicyFailure() => ResetPasswordProblem.password,
          UserNotFoundFailure() => ResetPasswordProblem.unknownEmail,
          NetworkFailure() => ResetPasswordProblem.offline,
          _ => ResetPasswordProblem.other,
        },
      )),
    );
  }
}