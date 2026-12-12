import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/features/auth/application/use_cases/sign_in.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/auth_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/mfa_models.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/user.dart';
import 'package:medi_ops_frontend/features/auth/domain/errors/auth_failure.dart';
import 'package:medi_ops_frontend/features/auth/domain/repositories/auth_repository.dart';
import 'package:medi_ops_frontend/features/auth/domain/value_objects/email.dart';
import 'package:medi_ops_frontend/features/auth/domain/value_objects/password.dart';
import 'package:mocktail/mocktail.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late SignIn useCase;
  late MockAuthRepository mockRepository;

  setUp(() {
    mockRepository = MockAuthRepository();
    useCase = SignIn(mockRepository);
  });

  const tEmailStr = 'test@example.com';
  const tPasswordStr = 'password123';
  final tEmail = const Email(tEmailStr);
  final tPassword = const Password(tPasswordStr);
  const tUser = User(id: '1', email: tEmailStr, status: 'ACTIVE', displayName: 'Test User');
  final tAuthSession = AuthSession(
    user: tUser,
    accessToken: 'token',
    idToken: 'id',
    refreshToken: 'refresh',
    expiresAt: DateTime.now().add(const Duration(hours: 1)),
  );

  test(
    'should return the authenticated session from repository when sign in is successful',
    () async {
      when(
        () => mockRepository.signIn(email: tEmail, password: tPassword),
      ).thenAnswer((_) async => Success(SignInAuthenticated(tAuthSession)));

      final result = await useCase(SignInParams(email: tEmail, password: tPassword));

      expect(result, equals(Success<SignInOutcome>(SignInAuthenticated(tAuthSession))));
      verify(() => mockRepository.signIn(email: tEmail, password: tPassword)).called(1);
      verifyNoMoreInteractions(mockRepository);
    },
  );

  test('should return InvalidCredentialsFailure from repository when sign in fails', () async {
    when(
      () => mockRepository.signIn(email: tEmail, password: tPassword),
    ).thenAnswer((_) async => const FailureResult<SignInOutcome>(InvalidCredentialsFailure()));

    final result = await useCase(SignInParams(email: tEmail, password: tPassword));

    expect(result, equals(const FailureResult<SignInOutcome>(InvalidCredentialsFailure())));
    verify(() => mockRepository.signIn(email: tEmail, password: tPassword)).called(1);
    verifyNoMoreInteractions(mockRepository);
  });

  test(
    'should pass the MFA challenge through when the account has two-step verification',
    () async {
      const challenge = MfaChallenge(
        email: tEmailStr,
        challengeName: 'SOFTWARE_TOKEN_MFA',
        challengeSession: 'session',
      );
      when(
        () => mockRepository.signIn(email: tEmail, password: tPassword),
      ).thenAnswer((_) async => const Success(SignInMfaChallenge(challenge)));

      final result = await useCase(SignInParams(email: tEmail, password: tPassword));

      expect(result, equals(const Success<SignInOutcome>(SignInMfaChallenge(challenge))));
    },
  );
}
