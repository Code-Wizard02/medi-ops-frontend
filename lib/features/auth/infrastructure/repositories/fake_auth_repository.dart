import '../../../../core/result/app_result.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/entities/mfa_models.dart';
import '../../domain/entities/user.dart';
import '../../domain/errors/auth_failure.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/password.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository();

  static const demoEmail = 'demo@mediops.com';
  static const demoPassword = 'Mediops123!';
  AuthSession? _session;

  @override
  Future<AppResult<SignInOutcome>> signIn({
    required Email email,
    required Password password,
  }) async {
    if (email.value != demoEmail || password.value != demoPassword) {
      return const FailureResult(InvalidCredentialsFailure());
    }

    final session = AuthSession(
      user: const User(
        id: 'demo-user',
        email: demoEmail,
        status: 'ACTIVE',
        displayName: 'Usuario demo',
      ),
      accessToken: 'fake_access_token',
      idToken: 'fake_id_token',
      refreshToken: 'fake_refresh_token',
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
    );
    _session = session;
    return Success(SignInAuthenticated(session));
  }

  @override
  Future<AppResult<AuthSession?>> currentSession() async => Success(_session);

  @override
  Future<AppResult<AuthSession>> refreshSession(String refreshToken) async {
    await Future<void>.delayed(const Duration(seconds: 1));
    return Success(
      AuthSession(
        user: const User(
          id: 'fake-user-id',
          email: 'test@mediops.com',
          status: 'ACTIVE',
        ),
        accessToken: 'new-fake-jwt-token',
        idToken: 'new-fake-id-token',
        refreshToken: 'new-fake-refresh-token',
        tokenType: 'Bearer',
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
      ),
    );
  }

  @override
  Future<AppResult<void>> signOut({
    required String refreshToken,
    String? sessionId,
    bool allDevices = false,
  }) async {
    await Future<void>.delayed(const Duration(seconds: 1));
    _session = null;
    return const Success(null);
  }
}