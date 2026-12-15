import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/use_cases/change_password.dart';
import '../../domain/errors/auth_failure.dart';
import '../../domain/value_objects/password.dart';
import '../utils/auth_failure_mapper.dart';
import 'change_password_state.dart';

class ChangePasswordCubit extends Cubit<ChangePasswordState> {
  ChangePasswordCubit({
    required ChangePassword changePasswordUseCase,
  })  : _changePasswordUseCase = changePasswordUseCase,
        super(const ChangePasswordInitial());

  final ChangePassword _changePasswordUseCase;

  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    emit(const ChangePasswordLoading());

    final oldPasswordVo = Password(oldPassword);
    final newPasswordVo = Password(newPassword);

    final validationError =
        oldPasswordVo.validateNotEmpty() ?? newPasswordVo.validate();
    if (validationError != null) {
      emit(ChangePasswordFailure(validationError));
      return;
    }

    final result = await _changePasswordUseCase(
      ChangePasswordParams(
        oldPassword: oldPasswordVo,
        newPassword: newPasswordVo,
      ),
    );

    result.fold(
      (_) => emit(const ChangePasswordSuccess()),
      (failure) => emit(ChangePasswordFailure(
        failure is AuthFailure
            ? failure.toUserFriendlyMessage()
            : failure.message,
        wrongCurrent: failure is InvalidCredentialsFailure,
      )),
    );
  }
}