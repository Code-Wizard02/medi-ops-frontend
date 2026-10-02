import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../../../core/usecases/use_case.dart';
import '../../application/use_cases/get_current_session.dart';
import '../../application/use_cases/sign_in.dart';
import '../../application/use_cases/sign_out.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/errors/auth_failure.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/password.dart';
import 'auth_state.dart';

class AuthCubit extends Cubit<AuthState> {
  AuthCubit({
    required GetCurrentSession getCurrentSessionUseCase,
    required SignIn signInUseCase,
    required SignOut signOutUseCase,
    required Stream<void> logoutStream,
    required Stream<void> privacyPendingStream,
    required Stream<void> onboardingPendingStream,
  })  : _getCurrentSessionUseCase = getCurrentSessionUseCase,
        _signInUseCase = signInUseCase,
        _signOutUseCase = signOutUseCase,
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
    switch (result) {
      case Success<AuthSession?>(value: final session?)
          when !session.isExpiredAt(DateTime.now()):
        emit(Authenticated(session));
      case Success<AuthSession?>():
        emit(const Unauthenticated());
      case FailureResult<AuthSession?>(failure: final failure):
        emit(AuthFailureState(failure.message));
    }
  }

  Future<void> signIn({required String email, required String password}) async {
    emit(const AuthLoading());

    final emailVo = Email(email);
    final passwordVo = Password(password);

    if (!emailVo.isValid) {
      emit(AuthFailureState(emailVo.validate()!));
      return;
    }
    if (!passwordVo.isValid) {
      emit(AuthFailureState(passwordVo.validate()!));
      return;
    }

    final result = await _signInUseCase(
      SignInParams(email: emailVo, password: passwordVo),
    );
    switch (result) {
      case Success<AuthSession>(value: final session):
        emit(Authenticated(session));
      case FailureResult<AuthSession>(failure: final failure):
        if (failure is AccountNotVerifiedFailure) {
          emit(AccountNotVerified(failure.email));
        } else {
          emit(AuthFailureState(failure.message));
        }
    }
  }

  Future<void> signOut() async {
    final currentState = state;
    if (currentState is! Authenticated) return;

    final session = currentState.session;

    // UX: Emitir inmediatamente para que la UI navegue al instante
    emit(const Unauthenticated());

    // La limpieza de sesión en SecureStorage se hace primero dentro del repositorio
    // Y luego hace la petición HTTP en background.
    await _signOutUseCase(
      SignOutParams(refreshToken: session.refreshToken),
    );
  }
}