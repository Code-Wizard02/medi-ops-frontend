import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/repositories/auth_repository.dart';

class RefreshSession
    implements UseCase<AppResult<AuthSession>, RefreshSessionParams> {
  const RefreshSession(this.repository);

  final AuthRepository repository;

  @override
  Future<AppResult<AuthSession>> call(RefreshSessionParams params) {
    return repository.refreshSession(params.refreshToken);
  }
}

class RefreshSessionParams {
  const RefreshSessionParams({required this.refreshToken});

  final String refreshToken;
}