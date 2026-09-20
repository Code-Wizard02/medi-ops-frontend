import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/result/app_result.dart';
import '../../application/use_cases/change_password.dart';
import '../../domain/value_objects/password.dart';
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

    if (!oldPasswordVo.isValid) {
      emit(ChangePasswordFailure(oldPasswordVo.validate()!));
      return;
    }
    if (!newPasswordVo.isValid) {
      emit(ChangePasswordFailure(newPasswordVo.validate()!));
      return;
    }

    final result = await _changePasswordUseCase(
      ChangePasswordParams(
        oldPassword: oldPasswordVo,
        newPassword: newPasswordVo,
      ),
    );

    switch (result) {
      case Success<void>():
        emit(const ChangePasswordSuccess());
      case FailureResult<void>(failure: final failure):
        emit(ChangePasswordFailure(failure.message));
    }
  }
}
