import 'package:equatable/equatable.dart';

sealed class ResetPasswordState extends Equatable {
  const ResetPasswordState();

  @override
  List<Object?> get props => [];
}

final class ResetPasswordInitial extends ResetPasswordState {
  const ResetPasswordInitial();
}

final class ResetPasswordLoading extends ResetPasswordState {
  const ResetPasswordLoading();
}

final class ResetPasswordSuccess extends ResetPasswordState {
  const ResetPasswordSuccess();
}

/// Por qué no se guardó la contraseña: cada caso va en su campo o en su aviso.
enum ResetPasswordProblem {
  /// El código no coincide: va en las casillas.
  wrongCode,

  /// El código venció: se ofrece pedir otro.
  expiredCode,

  /// Cognito pausó los intentos con ese correo.
  tooManyAttempts,

  /// La contraseña no cumple la política: va en su campo.
  password,

  /// No hay cuenta con ese correo.
  unknownEmail,
  offline,
  other,
}

final class ResetPasswordFailure extends ResetPasswordState {
  const ResetPasswordFailure(this.message, {this.problem = ResetPasswordProblem.other});

  final String message;
  final ResetPasswordProblem problem;

  @override
  List<Object?> get props => [message, problem];
}