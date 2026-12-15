import '../../../../core/errors/failure.dart';

sealed class AuthFailure extends Failure {
  const AuthFailure(super.message);
}

final class InvalidCredentialsFailure extends AuthFailure {
  const InvalidCredentialsFailure([super.message = 'invalid_credentials']);
}

final class SessionUnavailableFailure extends AuthFailure {
  const SessionUnavailableFailure() : super('session_unavailable');
}

final class RegistrationFailure extends AuthFailure {
  const RegistrationFailure(super.message);
}

final class AccountSuspendedFailure extends AuthFailure {
  const AccountSuspendedFailure() : super('account_suspended');
}

final class AccountNotVerifiedFailure extends AuthFailure {
  const AccountNotVerifiedFailure(this.email) : super('account_not_verified');

  final String email;

  @override
  List<Object?> get props => [message, email];
}

final class ServerFailure extends AuthFailure {
  const ServerFailure() : super('server_error');
}

final class SessionExpiredFailure extends AuthFailure {
  const SessionExpiredFailure() : super('session_expired');
}

final class SessionRevokedFailure extends AuthFailure {
  const SessionRevokedFailure() : super('session_revoked');
}

final class TooManyRequestsFailure extends AuthFailure {
  const TooManyRequestsFailure() : super('too_many_requests');
}

final class UserNotFoundFailure extends AuthFailure {
  const UserNotFoundFailure() : super('user_not_found');
}

final class PasswordPolicyFailure extends AuthFailure {
  const PasswordPolicyFailure(super.message);
}

/// El código de un solo uso no coincide (`CODIGO_INVALIDO`).
final class InvalidCodeFailure extends AuthFailure {
  const InvalidCodeFailure() : super('invalid_code');
}

/// El código de un solo uso ya venció (`CODIGO_EXPIRADO`).
final class ExpiredCodeFailure extends AuthFailure {
  const ExpiredCodeFailure() : super('expired_code');
}

/// La petición no llegó al servidor (sin internet, el servidor no responde).
final class NetworkFailure extends AuthFailure {
  const NetworkFailure() : super('network');
}

/// El servidor rechazó el inicio con Google; [code] dice por qué (p. ej. `CORREO_NO_VERIFICADO`).
final class FederatedSignInFailure extends AuthFailure {
  const FederatedSignInFailure(super.message, {this.code});

  final String? code;

  @override
  List<Object?> get props => [message, code];
}
