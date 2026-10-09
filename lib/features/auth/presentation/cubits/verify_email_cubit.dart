import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/use_cases/confirm_email.dart';
import '../../application/use_cases/resend_code.dart';
import '../../domain/errors/auth_failure.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/value_object.dart';
import '../../domain/value_objects/verification_code.dart';
import '../utils/auth_failure_mapper.dart';
import 'verify_email_state.dart';

class VerifyEmailCubit extends Cubit<VerifyEmailState> {
  VerifyEmailCubit({
    required ConfirmEmail confirmEmailUseCase,
    required ResendCode resendCodeUseCase,
  })  : _confirmEmailUseCase = confirmEmailUseCase,
        _resendCodeUseCase = resendCodeUseCase,
        super(const VerifyEmailInitial());

  final ConfirmEmail _confirmEmailUseCase;
  final ResendCode _resendCodeUseCase;

  Future<void> submit({
    required String email,
    required String code,
  }) async {
    emit(const VerifyEmailLoading());

    final emailVO = Email(email);
    final codeVO = VerificationCode(code);

    final validationError = <ValueObject>[emailVO, codeVO].validateFirst();

    if (validationError != null) {
      emit(VerifyEmailFailed(validationError));
      return;
    }

    final result = await _confirmEmailUseCase(
      ConfirmEmailParams(email: emailVO, code: codeVO),
    );

    result.fold(
      (_) => emit(const VerifyEmailSucceeded()),
      (failure) => emit(VerifyEmailFailed(
        failure is AuthFailure
            ? failure.toUserFriendlyMessage()
            : failure.message,
      )),
    );
  }

  Future<void> resendCode({required String email}) async {
    emit(const CodeResentLoading());

    final emailVO = Email(email);
    final validationError = <ValueObject>[emailVO].validateFirst();

    if (validationError != null) {
      emit(CodeResentFailed(validationError));
      return;
    }

    final result = await _resendCodeUseCase(
      ResendCodeParams(email: emailVO),
    );

    result.fold(
      (_) => emit(const CodeResentSucceeded()),
      (failure) => emit(CodeResentFailed(
        failure is AuthFailure
            ? failure.toUserFriendlyMessage()
            : failure.message,
      )),
    );
  }
}