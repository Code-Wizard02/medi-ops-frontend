import 'package:equatable/equatable.dart';

import '../../../profile/domain/entities/user_profile.dart';
import '../../domain/entities/auth_session.dart';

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

final class Unauthenticated extends AuthState {
  const Unauthenticated();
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
  const PrivacyConsentRequired();
}

final class OnboardingRequired extends AuthState {
  const OnboardingRequired();
}
