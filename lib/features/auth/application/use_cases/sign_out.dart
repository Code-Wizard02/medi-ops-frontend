import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/repositories/auth_repository.dart';

class SignOut implements UseCase<AppResult<void>, SignOutParams> {
  const SignOut(this._repository);

  final AuthRepository _repository;

  @override
  Future<AppResult<void>> call(SignOutParams params) => _repository.signOut(
        refreshToken: params.refreshToken,
        sessionId: params.sessionId,
        allDevices: params.allDevices,
      );
}

class SignOutParams {
  const SignOutParams({
    required this.refreshToken,
    this.sessionId,
    this.allDevices = false,
  });

  final String refreshToken;
  final String? sessionId;
  final bool allDevices;
}