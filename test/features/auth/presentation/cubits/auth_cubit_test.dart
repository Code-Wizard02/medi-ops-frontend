import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/core/result/app_result.dart';
import 'package:medi_ops_frontend/core/usecases/use_case.dart';
import 'package:medi_ops_frontend/features/auth/application/use_cases/get_current_session.dart';
import 'package:medi_ops_frontend/features/auth/application/use_cases/sign_in.dart';
import 'package:medi_ops_frontend/features/auth/application/use_cases/sign_out.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/auth_session.dart';
import 'package:medi_ops_frontend/features/auth/domain/entities/user.dart';
import 'package:medi_ops_frontend/features/auth/domain/errors/auth_failure.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_cubit.dart';
import 'package:medi_ops_frontend/features/auth/presentation/cubits/auth_state.dart';
import 'package:medi_ops_frontend/features/profile/application/use_cases/get_my_profile.dart';
import 'package:medi_ops_frontend/features/profile/domain/entities/user_profile.dart';
import 'package:mocktail/mocktail.dart';

class MockGetCurrentSession extends Mock implements GetCurrentSession {}

class MockSignIn extends Mock implements SignIn {}

class MockSignOut extends Mock implements SignOut {}

class MockGetMyProfile extends Mock implements GetMyProfile {}

class FakeSignInParams extends Fake implements SignInParams {}

class FakeNoParams extends Fake implements NoParams {}

void main() {
  late AuthCubit cubit;
  late MockGetCurrentSession mockGetCurrentSession;
  late MockSignIn mockSignIn;
  late MockSignOut mockSignOut;
  late MockGetMyProfile mockGetMyProfile;

  setUpAll(() {
    registerFallbackValue(FakeSignInParams());
    registerFallbackValue(FakeNoParams());
  });

  setUp(() {
    mockGetCurrentSession = MockGetCurrentSession();
    mockSignIn = MockSignIn();
    mockSignOut = MockSignOut();
    mockGetMyProfile = MockGetMyProfile();

    cubit = AuthCubit(
      getCurrentSessionUseCase: mockGetCurrentSession,
      signInUseCase: mockSignIn,
      signOutUseCase: mockSignOut,
      getMyProfileUseCase: mockGetMyProfile,
      logoutStream: const Stream.empty(),
      onboardingPendingStream: const Stream.empty(),
      privacyPendingStream: const Stream.empty(),
    );
  });

  const tEmail = 'test@example.com';
  const tPassword = 'password123';
  const tUser =
      User(id: '1', email: tEmail, status: 'ACTIVE', displayName: 'Test User');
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
        when(() => mockSignIn(any()))
            .thenAnswer((_) async => Success(tAuthSession));
        when(() => mockGetMyProfile(any()))
            .thenAnswer((_) async => const Success(tProfile));
        return cubit;
      },
      act: (cubit) => cubit.signIn(email: tEmail, password: tPassword),
      expect: () =>
          [const AuthSigningIn(), Authenticated(tAuthSession, tProfile)],
      verify: (_) {
        verify(() => mockSignIn(any())).called(1);
        verify(() => mockGetMyProfile(any())).called(1);
      },
    );

    blocTest<AuthCubit, AuthState>(
      'should emit [AuthSigningIn, AuthFailureState] when sign in fails',
      build: () {
        when(() => mockSignIn(any())).thenAnswer(
          (_) async =>
              const FailureResult<AuthSession>(InvalidCredentialsFailure()),
        );
        return cubit;
      },
      act: (cubit) => cubit.signIn(email: tEmail, password: tPassword),
      expect: () => [
        const AuthSigningIn(),
        const AuthFailureState('invalid_credentials'),
      ],
      verify: (_) {
        verify(() => mockSignIn(any())).called(1);
        verifyNever(() => mockGetMyProfile(any()));
      },
    );
  });
}