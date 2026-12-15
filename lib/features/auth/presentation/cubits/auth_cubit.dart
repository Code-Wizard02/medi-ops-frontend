import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/backend_error_code.dart';
import '../../../../core/usecases/use_case.dart';
import '../../../profile/application/use_cases/get_my_profile.dart';
import '../../../profile/domain/entities/user_profile.dart';
import '../../../profile/domain/errors/profile_failure.dart';
import '../../application/use_cases/get_current_session.dart';
import '../../application/use_cases/sign_in.dart';
import '../../application/use_cases/sign_out.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/entities/mfa_models.dart';
import '../../domain/errors/auth_failure.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/password.dart';
import '../../infrastructure/repositories/mfa_repository.dart';
import '../utils/auth_failure_mapper.dart';
import 'auth_state.dart';

class AuthCubit extends Cubit<AuthState> {
  AuthCubit({
    required GetCurrentSession getCurrentSessionUseCase,
    required SignIn signInUseCase,
    required SignOut signOutUseCase,
    required GetMyProfile getMyProfileUseCase,
    required MfaRepository mfaRepository,
    required Stream<void> logoutStream,
    required Stream<void> privacyPendingStream,
    required Stream<void> onboardingPendingStream,
  })  : _getCurrentSessionUseCase = getCurrentSessionUseCase,
        _signInUseCase = signInUseCase,
        _signOutUseCase = signOutUseCase,
        _getMyProfileUseCase = getMyProfileUseCase,
        _mfaRepository = mfaRepository,
        super(const AuthInitial()) {
    _logoutSubscription = logoutStream.listen((_) {
      emit(const Unauthenticated());
    });
    _privacySubscription = privacyPendingStream.listen((_) {
      emit(PrivacyConsentRequired(email: _email));
    });
    _onboardingSubscription = onboardingPendingStream.listen((_) {
      emit(OnboardingRequired(email: _email));
    });
  }

  final GetCurrentSession _getCurrentSessionUseCase;
  final SignIn _signInUseCase;
  final SignOut _signOutUseCase;
  final GetMyProfile _getMyProfileUseCase;
  final MfaRepository _mfaRepository;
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
    emit(const AuthSigningIn());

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
      (outcome) async {
        switch (outcome) {
          case SignInAuthenticated(session: final session):
            await _fetchProfileAndEmitState(session);
          case SignInMfaChallenge(challenge: final challenge):
            emit(MfaChallengeRequired(challenge: challenge));
        }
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

  /// Completa el desafío `SOFTWARE_TOKEN_MFA` durante el inicio de sesión (HU-002d).
  Future<void> verifyMfaChallenge({required String code}) async {
    final current = state;
    if (current is! MfaChallengeRequired) return;

    final trimmed = code.trim();
    if (!isValidTotpCode(trimmed)) {
      emit(
        MfaChallengeRequired(
          challenge: current.challenge,
          errorMessage: 'Ingresa un código numérico de 6 dígitos.',
        ),
      );
      return;
    }

    emit(
      MfaChallengeRequired(
        challenge: current.challenge,
        isSubmitting: true,
      ),
    );

    final result = await _mfaRepository.respondToChallenge(
      email: current.challenge.email,
      challengeSession: current.challenge.challengeSession,
      code: trimmed,
    );

    result.fold(
      (session) async {
        await _fetchProfileAndEmitState(session);
      },
      (failure) {
        final codeStr = failure is MfaFailure ? failure.code : null;
        if (codeStr == BackendErrorCode.mfaChallengeExpired) {
          emit(AuthFailureState(failure.message));
        } else {
          emit(
            MfaChallengeRequired(
              challenge: current.challenge,
              errorMessage: failure.message,
            ),
          );
        }
      },
    );
  }

  /// Cancela un desafío MFA en curso y regresa al formulario de correo y contraseña.
  void cancelMfaChallenge() {
    if (state is MfaChallengeRequired) {
      emit(const Unauthenticated());
    }
  }

  /// Sesión obtenida fuera del formulario, p. ej. al regresar de Google (HU-001a).
  Future<void> completeExternalSignIn(AuthSession session) async {
    emit(const AuthLoading());
    await _fetchProfileAndEmitState(session);
  }

  /// Vuelve a pedir el perfil tras quedarse sin conexión, sin soltar la sesión guardada.
  Future<void> retryConnection() async {
    final current = state;
    if (current is! AuthOffline || current.retrying) return;
    emit(AuthOffline(current.session, retrying: true, serverDown: current.serverDown));
    await _fetchProfileAndEmitState(current.session);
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

  /// Correo de la última sesión conocida: las pantallas de alta dicen con qué cuenta se entró.
  String? _email;

  Future<void> _fetchProfileAndEmitState(AuthSession session) async {
    _email = session.user.email;
    final profileResult = await _getMyProfileUseCase(const NoParams());
    profileResult.fold(
      (profile) {
        switch (profile.status) {
          case UserProfileStatus.active:
            emit(Authenticated(session, profile));
            break;
          case UserProfileStatus.privacyPending:
            emit(PrivacyConsentRequired(email: _email));
            break;
          case UserProfileStatus.onboardingPending:
            emit(OnboardingRequired(email: _email));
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
        // Sin conexión o con el servidor caído la sesión sigue guardada: no es lo mismo que no
        // tener sesión.
        emit(switch (failure) {
          ProfileOfflineFailure() => AuthOffline(session),
          ProfileServerFailure() => AuthOffline(session, serverDown: true),
          _ => const Unauthenticated(),
        });
      },
    );
  }
}