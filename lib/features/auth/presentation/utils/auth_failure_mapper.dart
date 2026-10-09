import '../../domain/errors/auth_failure.dart';

extension AuthFailureMapper on AuthFailure {
  String toUserFriendlyMessage() {
    return switch (this) {
      UserNotFoundFailure() => 'Usuario no encontrado o código expirado.',
      TooManyRequestsFailure() =>
        'Has excedido el límite de solicitudes. Intenta más tarde.',
      PasswordPolicyFailure(message: final msg) => msg,
      AccountNotVerifiedFailure() =>
        'Cuenta no verificada. Por favor, verifica tu correo electrónico.',
      _ => message,
    };
  }
}