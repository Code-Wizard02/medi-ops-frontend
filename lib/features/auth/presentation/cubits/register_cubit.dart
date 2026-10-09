import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/use_cases/register.dart';
import '../../domain/errors/auth_failure.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/full_name.dart';
import '../../domain/value_objects/password.dart';
import '../../domain/value_objects/value_object.dart';
import '../utils/auth_failure_mapper.dart';
import 'register_state.dart';

class RegisterCubit extends Cubit<RegisterState> {
  RegisterCubit(this._register) : super(const RegisterInitial());

  final Register _register;

  Future<void> submit({
    required String email,
    required String fullName,
    required String password,
    required String privacyVersion,
  }) async {
    emit(const RegisterLoading());

    final emailVo = Email(email);
    final fullNameVo = FullName(fullName);
    final passwordVo = Password(password);

    final validationError =
        <ValueObject>[emailVo, fullNameVo, passwordVo].validateFirst();
    if (validationError != null) {
      emit(RegisterFailed(validationError));
      return;
    }

    final result = await _register(
      RegisterParams(
        email: emailVo,
        fullName: fullNameVo,
        password: passwordVo,
        privacyVersion: privacyVersion,
      ),
    );

    result.fold(
      (_) => emit(const RegisterSucceeded()),
      (failure) => emit(RegisterFailed(
        failure is AuthFailure
            ? failure.toUserFriendlyMessage()
            : failure.message,
      )),
    );
  }
}