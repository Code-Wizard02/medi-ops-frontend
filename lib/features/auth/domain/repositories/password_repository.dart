import '../../../../core/result/app_result.dart';
import '../value_objects/email.dart';
import '../value_objects/password.dart';
import '../value_objects/verification_code.dart';

abstract interface class PasswordRepository {
  Future<AppResult<void>> forgotPassword({
    required Email email,
  });

  Future<AppResult<void>> resetPassword({
    required Email email,
    required VerificationCode code,
    required Password newPassword,
  });

  Future<AppResult<void>> changePassword({
    required Password oldPassword,
    required Password newPassword,
  });
}