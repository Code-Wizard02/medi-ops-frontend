import '../../../../core/result/app_result.dart';
import '../entities/auth_session.dart';
import '../entities/mfa_models.dart';
import '../value_objects/email.dart';
import '../value_objects/password.dart';

abstract interface class AuthRepository {
  Future<AppResult<SignInOutcome>> signIn({
    required Email email,
    required Password password,
  });

  Future<AppResult<AuthSession?>> currentSession();

  Future<AppResult<AuthSession>> refreshSession(String refreshToken);

  Future<AppResult<void>> signOut({
    required String refreshToken,
    String? sessionId,
    bool allDevices = false,
  });
}