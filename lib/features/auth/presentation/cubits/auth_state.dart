import 'package:equatable/equatable.dart';

import '../../../profile/domain/entities/user_profile.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/entities/mfa_models.dart';

sealed class AuthState extends Equatable {
  const AuthState();

  @override
  List<Object?> get props => [];
}

final class AuthInitial extends AuthState {
  const AuthInitial();
}

final class AuthLoading extends AuthState {
  const AuthLoading();
}

/// El usuario pulsó «Ingresar» y se espera al servidor. A diferencia de [AuthLoading]
/// (revisión de la sesión al abrir la app), el router no lo manda a `/splash`: la pantalla
/// de ingreso se queda con lo escrito para mostrar el error encima si falla.
final class AuthSigningIn extends AuthState {
  const AuthSigningIn();
}

final class Unauthenticated extends AuthState {
  const Unauthenticated();
}

/// Hay una sesión guardada pero no se pudo pedir el perfil por falta de conexión o porque el
/// servidor falló. No es «sin sesión»: la carga lo dice, reintenta y no manda al ingreso.
final class AuthOffline extends AuthState {
  const AuthOffline(this.session, {this.retrying = false, this.serverDown = false});

  final AuthSession session;

  /// Hay un reintento en curso.
  final bool retrying;

  /// Sí hubo conexión, pero el servidor respondió con un error (5xx).
  final bool serverDown;

  @override
  List<Object?> get props => [session, retrying, serverDown];
}

final class Authenticated extends AuthState {
  const Authenticated(this.session, this.profile);

  final AuthSession session;
  final UserProfile profile;

  @override
  List<Object?> get props => [session, profile];
}

final class AuthFailureState extends AuthState {
  const AuthFailureState(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

class AccountNotVerified extends AuthState {
  const AccountNotVerified(this.email);

  final String email;

  @override
  List<Object?> get props => [email];
}

final class RegistrationSucceeded extends AuthState {
  const RegistrationSucceeded();
}

final class PrivacyConsentRequired extends AuthState {
  const PrivacyConsentRequired({this.email});

  /// Correo de la sesión, para decir con qué cuenta se entró (si se conoce).
  final String? email;

  @override
  List<Object?> get props => [email];
}

final class OnboardingRequired extends AuthState {
  const OnboardingRequired({this.email});

  /// Correo de la sesión, para decir con qué cuenta se entró (si se conoce).
  final String? email;

  @override
  List<Object?> get props => [email];
}

/// Desafío MFA TOTP pendiente durante el inicio de sesión (HU-002d).
final class MfaChallengeRequired extends AuthState {
  const MfaChallengeRequired({
    required this.challenge,
    this.isSubmitting = false,
    this.errorMessage,
  });

  final MfaChallenge challenge;
  final bool isSubmitting;
  final String? errorMessage;

  @override
  List<Object?> get props => [challenge, isSubmitting, errorMessage];
}
