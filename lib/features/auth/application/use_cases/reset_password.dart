import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/repositories/password_repository.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/password.dart';
import '../../domain/value_objects/verification_code.dart';

class ResetPassword implements UseCase<AppResult<void>, ResetPasswordParams> {
  const ResetPassword(this.repository);

  final PasswordRepository repository;

  @override
  Future<AppResult<void>> call(ResetPasswordParams params) {
    return repository.resetPassword(
      email: params.email,
      code: params.code,
      newPassword: params.newPassword,
    );
  }
}

class ResetPasswordParams {
  const ResetPasswordParams({
    required this.email,
    required this.code,
    required this.newPassword,
  });

  final Email email;
  final VerificationCode code;
  final Password newPassword;
}