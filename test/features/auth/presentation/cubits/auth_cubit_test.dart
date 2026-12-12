import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/core/usecases/use_case.dart';
import 'package:medi_ops_frontend/features/auth/application/use_cases/get_current_session.dart';
import 'package:medi_ops_frontend/features/auth/application/use_cases/sign_in.dart';
import 'package:medi_ops_frontend/features/auth/application/use_cases/sign_out.dart';
import 'package:medi_ops_frontend/core/errors/backend_error_code.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/auth_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/mfa_models.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/user.dart';
import 'package:medi_ops_frontend/features/auth/domain/errors/auth_failure.dart';
import 'package:medi_ops_frontend/features/auth/infrastructure/repositories/mfa_repository.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/profile/application/use_cases/get_my_profile.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:mocktail/mocktail.dart';

class MockGetCurrentSession extends Mock implements GetCurrentSession {}

class MockSignIn extends Mock implements SignIn {}

class MockSignOut extends Mock implements SignOut {}

class MockGetMyProfile extends Mock implements GetMyProfile {}

class MockMfaRepository extends Mock implements MfaRepository {}

class FakeSignInParams extends Fake implements SignInParams {}

class FakeNoParams extends Fake implements NoParams {}

void main() {
  late AuthCubit cubit;
  late MockGetCurrentSession mockGetCurrentSession;
  late MockSignIn mockSignIn;
  late MockSignOut mockSignOut;
  late MockGetMyProfile mockGetMyProfile;
  late MockMfaRepository mockMfa;

  setUpAll(() {
    registerFallbackValue(FakeSignInParams());
    registerFallbackValue(FakeNoParams());
  });

  setUp(() {
    mockGetCurrentSession = MockGetCurrentSession();
    mockSignIn = MockSignIn();
    mockSignOut = MockSignOut();
    mockGetMyProfile = MockGetMyProfile();
    mockMfa = MockMfaRepository();

    cubit = AuthCubit(
      getCurrentSessionUseCase: mockGetCurrentSession,
      signInUseCase: mockSignIn,
      signOutUseCase: mockSignOut,
      getMyProfileUseCase: mockGetMyProfile,
      mfaRepository: mockMfa,
      logoutStream: const Stream.empty(),
      onboardingPendingStream: const Stream.empty(),
      privacyPendingStream: const Stream.empty(),
    );
  });

  const tEmail = 'test@example.com';
  const tPassword = 'password123';
  const tUser = User(id: '1', email: tEmail, status: 'ACTIVE', displayName: 'Test User');
  final tAuthSession = AuthSession(
    user: tUser,
    accessToken: 'token',
    idToken: 'id',
    refreshToken: 'refresh',
    expiresAt: DateTime.now().add(const Duration(hours: 1)),
  );

  const tProfile = UserProfile(
    id: '1',
    email: tEmail,
    status: UserProfileStatus.active,
    displayName: 'Test User',
  );

  group('signIn', () {
    blocTest<AuthCubit, AuthState>(
      'should emit [AuthSigningIn, Authenticated] when sign in is successful and profile active',
      build: () {
        when(
          () => mockSignIn(any()),
        ).thenAnswer((_) async => Success(SignInAuthenticated(tAuthSession)));
        when(() => mockGetMyProfile(any())).thenAnswer((_) async => const Success(tProfile));
        return cubit;
      },
      act: (cubit) => cubit.signIn(email: tEmail, password: tPassword),
      expect: () => [const AuthSigningIn(), Authenticated(tAuthSession, tProfile)],
      verify: (_) {
        verify(() => mockSignIn(any())).called(1);
        verify(() => mockGetMyProfile(any())).called(1);
      },
    );

    blocTest<AuthCubit, AuthState>(
      'should emit [AuthSigningIn, AuthFailureState] when sign in fails',
      build: () {
        when(
          () => mockSignIn(any()),
        ).thenAnswer((_) async => const FailureResult<SignInOutcome>(InvalidCredentialsFailure()));
        return cubit;
      },
      act: (cubit) => cubit.signIn(email: tEmail, password: tPassword),
      expect: () => [const AuthSigningIn(), const AuthFailureState('invalid_credentials')],
      verify: (_) {
        verify(() => mockSignIn(any())).called(1);
        verifyNever(() => mockGetMyProfile(any()));
      },
    );
  });

  group('verificación en dos pasos', () {
    const challenge = MfaChallenge(
      email: tEmail,
      challengeName: 'SOFTWARE_TOKEN_MFA',
      challengeSession: 'session',
    );
    const waiting = MfaChallengeRequired(challenge: challenge);

    void respondWith(AppResult<AuthSession> result) {
      when(
        () => mockMfa.respondToChallenge(
          email: any(named: 'email'),
          challengeSession: any(named: 'challengeSession'),
          code: any(named: 'code'),
        ),
      ).thenAnswer((_) async => result);
    }

    blocTest<AuthCubit, AuthState>(
      'pide el código cuando la cuenta tiene verificación en dos pasos',
      build: () {
        when(
          () => mockSignIn(any()),
        ).thenAnswer((_) async => const Success(SignInMfaChallenge(challenge)));
        return cubit;
      },
      act: (cubit) => cubit.signIn(email: tEmail, password: tPassword),
      expect: () => [const AuthSigningIn(), waiting],
      verify: (_) => verifyNever(() => mockGetMyProfile(any())),
    );

    blocTest<AuthCubit, AuthState>(
      'un código válido completa el ingreso',
      build: () {
        respondWith(Success(tAuthSession));
        when(() => mockGetMyProfile(any())).thenAnswer((_) async => const Success(tProfile));
        return cubit;
      },
      seed: () => waiting,
      act: (cubit) => cubit.verifyMfaChallenge(code: ' 123456 '),
      expect: () => [
        const MfaChallengeRequired(challenge: challenge, isSubmitting: true),
        Authenticated(tAuthSession, tProfile),
      ],
      verify: (_) => verify(
        () =>
            mockMfa.respondToChallenge(email: tEmail, challengeSession: 'session', code: '123456'),
      ).called(1),
    );

    blocTest<AuthCubit, AuthState>(
      'un código incompleto no llega al servidor',
      build: () => cubit,
      seed: () => waiting,
      act: (cubit) => cubit.verifyMfaChallenge(code: '1234'),
      expect: () => [
        const MfaChallengeRequired(
          challenge: challenge,
          errorMessage: 'Ingresa un código numérico de 6 dígitos.',
        ),
      ],
      verify: (_) => verifyNever(
        () => mockMfa.respondToChallenge(
          email: any(named: 'email'),
          challengeSession: any(named: 'challengeSession'),
          code: any(named: 'code'),
        ),
      ),
    );

    blocTest<AuthCubit, AuthState>(
      'un código rechazado deja volver a intentarlo',
      build: () {
        respondWith(const FailureResult(MfaFailure('El código no es válido.')));
        return cubit;
      },
      seed: () => waiting,
      act: (cubit) => cubit.verifyMfaChallenge(code: '123456'),
      expect: () => [
        const MfaChallengeRequired(challenge: challenge, isSubmitting: true),
        const MfaChallengeRequired(challenge: challenge, errorMessage: 'El código no es válido.'),
      ],
    );

    blocTest<AuthCubit, AuthState>(
      'si el desafío expiró vuelve al formulario con el error',
      build: () {
        respondWith(
          const FailureResult(
            MfaFailure('La sesión expiró.', code: BackendErrorCode.mfaChallengeExpired),
          ),
        );
        return cubit;
      },
      seed: () => waiting,
      act: (cubit) => cubit.verifyMfaChallenge(code: '123456'),
      expect: () => [
        const MfaChallengeRequired(challenge: challenge, isSubmitting: true),
        const AuthFailureState('La sesión expiró.'),
      ],
    );

    blocTest<AuthCubit, AuthState>(
      'usar otra cuenta cancela el desafío',
      build: () => cubit,
      seed: () => waiting,
      act: (cubit) => cubit.cancelMfaChallenge(),
      expect: () => [const Unauthenticated()],
    );
  });
}
