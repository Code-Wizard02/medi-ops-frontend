import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/repositories/password_repository.dart';
import '../../domain/value_objects/password.dart';

class ChangePassword implements UseCase<AppResult<void>, ChangePasswordParams> {
  const ChangePassword(this.repository);

  final PasswordRepository repository;

  @override
  Future<AppResult<void>> call(ChangePasswordParams params) {
    return repository.changePassword(
      oldPassword: params.oldPassword,
      newPassword: params.newPassword,
    );
  }
}

class ChangePasswordParams {
  const ChangePasswordParams({
    required this.oldPassword,
    required this.newPassword,
  });

  final Password oldPassword;
  final Password newPassword;
}