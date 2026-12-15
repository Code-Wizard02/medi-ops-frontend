import 'package:equatable/equatable.dart';

abstract class ChangePasswordState extends Equatable {
  const ChangePasswordState();

  @override
  List<Object> get props => [];
}

class ChangePasswordInitial extends ChangePasswordState {
  const ChangePasswordInitial();
}

class ChangePasswordLoading extends ChangePasswordState {
  const ChangePasswordLoading();
}

class ChangePasswordSuccess extends ChangePasswordState {
  const ChangePasswordSuccess();
}

class ChangePasswordFailure extends ChangePasswordState {
  final String message;

  /// La contraseña actual no es la de la cuenta: el error va junto a ese campo.
  final bool wrongCurrent;
  const ChangePasswordFailure(this.message, {this.wrongCurrent = false});

  @override
  List<Object> get props => [message, wrongCurrent];
}
