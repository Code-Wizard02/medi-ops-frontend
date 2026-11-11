import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/usecases/use_case.dart';
import '../../../profile/application/use_cases/get_my_profile.dart';
import '../../../profile/domain/entities/user_profile.dart';
import '../../application/use_cases/get_current_session.dart';
import '../../application/use_cases/sign_in.dart';
import '../../application/use_cases/sign_out.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/errors/auth_failure.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/password.dart';
import '../utils/auth_failure_mapper.dart';
import 'auth_state.dart';

class AuthCubit extends Cubit<AuthState> {
  AuthCubit({
    required GetCurrentSession getCurrentSessionUseCase,
    required SignIn signInUseCase,
    required SignOut signOutUseCase,
    required GetMyProfile getMyProfileUseCase,
    required Stream<void> logoutStream,
    required Stream<void> privacyPendingStream,
    required Stream<void> onboardingPendingStream,
  })  : _getCurrentSessionUseCase = getCurrentSessionUseCase,
        _signInUseCase = signInUseCase,
        _signOutUseCase = signOutUseCase,
        _getMyProfileUseCase = getMyProfileUseCase,
        super(const AuthInitial()) {
    _logoutSubscription = logoutStream.listen((_) {
      emit(const Unauthenticated());
    });
    _privacySubscription = privacyPendingStream.listen((_) {
      emit(const PrivacyConsentRequired());
    });
    _onboardingSubscription = onboardingPendingStream.listen((_) {
      emit(const OnboardingRequired());
    });
  }

  final GetCurrentSession _getCurrentSessionUseCase;
  final SignIn _signInUseCase;
  final SignOut _signOutUseCase;
  final GetMyProfile _getMyProfileUseCase;
  late final StreamSubscription<void> _logoutSubscription;
  late final StreamSubscription<void> _privacySubscription;
  late final StreamSubscription<void> _onboardingSubscription;

  @override
  Future<void> close() {
    _logoutSubscription.cancel();
    _privacySubscription.cancel();
    _onboardingSubscription.cancel();
    return super.close();
  }

  Future<void> initialize() async {
    emit(const AuthLoading());
    final result = await _getCurrentSessionUseCase(const NoParams());

    result.fold(
      (session) async {
        if (session != null) {
          await _fetchProfileAndEmitState(session);
        } else {
          emit(const Unauthenticated());
        }
      },
      (failure) => emit(AuthFailureState(
        failure is AuthFailure
            ? failure.toUserFriendlyMessage()
            : failure.message,
      )),
    );
  }

  Future<void> signIn({required String email, required String password}) async {
    emit(const AuthLoading());

    final emailVo = Email(email);
    final passwordVo = Password(password);

    final validationError =
        emailVo.validate() ?? passwordVo.validateNotEmpty();
    if (validationError != null) {
      emit(AuthFailureState(validationError));
      return;
    }

    final result = await _signInUseCase(
      SignInParams(email: emailVo, password: passwordVo),
    );

    result.fold(
      (session) async {
        await _fetchProfileAndEmitState(session);
      },
      (failure) {
        if (failure is AccountNotVerifiedFailure) {
          emit(AccountNotVerified(failure.email));
        } else {
          emit(AuthFailureState(
            failure is AuthFailure
                ? failure.toUserFriendlyMessage()
                : failure.message,
          ));
        }
      },
    );
  }

  /// Sesión obtenida fuera del formulario, p. ej. al regresar de Google (HU-001a).
  Future<void> completeExternalSignIn(AuthSession session) async {
    emit(const AuthLoading());
    await _fetchProfileAndEmitState(session);
  }

  /// Relee /users/me sin pasar por la pantalla de carga, p. ej. tras unirse a
  /// otra organización.
  Future<void> refreshProfile() async {
    final current = state;
    if (current is! Authenticated) return;
    await _fetchProfileAndEmitState(current.session);
  }

  Future<void> signOut({bool allDevices = false}) async {
    final currentState = state;
    if (currentState is! Authenticated) return;

    final session = currentState.session;

    emit(const Unauthenticated());

    await _signOutUseCase(
      SignOutParams(
        refreshToken: session.refreshToken,
        allDevices: allDevices,
      ),
    );
  }

  Future<void> _fetchProfileAndEmitState(AuthSession session) async {
    final profileResult = await _getMyProfileUseCase(const NoParams());
    profileResult.fold(
      (profile) {
        switch (profile.status) {
          case UserProfileStatus.active:
            emit(Authenticated(session, profile));
            break;
          case UserProfileStatus.privacyPending:
            emit(const PrivacyConsentRequired());
            break;
          case UserProfileStatus.onboardingPending:
            emit(const OnboardingRequired());
            break;
          case UserProfileStatus.pendingVerification:
            emit(AccountNotVerified(profile.email));
            break;
          case UserProfileStatus.suspended:
            emit(const AuthFailureState('Cuenta suspendida.'));
            break;
          case UserProfileStatus.unknown:
            emit(const Unauthenticated());
            break;
        }
      },
      (failure) {
        emit(const Unauthenticated());
      },
    );
  }
}