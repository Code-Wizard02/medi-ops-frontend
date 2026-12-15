import 'package:equatable/equatable.dart';

sealed class ForgotPasswordState extends Equatable {
  const ForgotPasswordState();

  @override
  List<Object?> get props => [];
}

final class ForgotPasswordInitial extends ForgotPasswordState {
  const ForgotPasswordInitial();
}

final class ForgotPasswordLoading extends ForgotPasswordState {
  const ForgotPasswordLoading();
}

final class ForgotPasswordSuccess extends ForgotPasswordState {
  const ForgotPasswordSuccess(this.email);

  final String email;

  @override
  List<Object?> get props => [email];
}

/// Por qué no salió el código: cada caso se dice distinto en la pantalla.
enum ForgotPasswordProblem { tooManyRequests, offline, other }

final class ForgotPasswordFailure extends ForgotPasswordState {
  const ForgotPasswordFailure(this.message, {this.problem = ForgotPasswordProblem.other});

  final String message;
  final ForgotPasswordProblem problem;

  @override
  List<Object?> get props => [message, problem];
}