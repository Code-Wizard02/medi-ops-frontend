import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/repositories/password_repository.dart';
import '../../domain/value_objects/email.dart';

class ForgotPassword implements UseCase<AppResult<void>, ForgotPasswordParams> {
  const ForgotPassword(this.repository);

  final PasswordRepository repository;

  @override
  Future<AppResult<void>> call(ForgotPasswordParams params) {
    return repository.forgotPassword(email: params.email);
  }
}

class ForgotPasswordParams {
  const ForgotPasswordParams({required this.email});

  final Email email;
}