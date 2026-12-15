import 'package:dio/dio.dart';

import '../../../../core/errors/dio_exception_extension.dart';
import '../../../../core/result/app_result.dart';
import '../../domain/errors/auth_failure.dart';
import '../../domain/repositories/password_repository.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/password.dart';
import '../../domain/value_objects/verification_code.dart';

class ApiPasswordRepository implements PasswordRepository {
  const ApiPasswordRepository({
    required Dio publicClient,
    required Dio authenticatedClient,
  })  : _publicClient = publicClient,
        _authenticatedClient = authenticatedClient;

  final Dio _publicClient;
  final Dio _authenticatedClient;

  @override
  Future<AppResult<void>> forgotPassword({required Email email}) async {
    try {
      await _publicClient.post<Map<String, dynamic>>(
        'auth/forgot-password',
        data: {'email': email.value},
      );
      return const Success(null);
    } on DioException catch (e) {
      if (e.isOffline) return const FailureResult(NetworkFailure());
      if (e.response != null) {
        final statusCode = e.response!.statusCode;
        return switch (statusCode) {
          429 => const FailureResult(TooManyRequestsFailure()),
          400 when e.userFriendlyMessage != null =>
            const FailureResult(ServerFailure()),
          _ => const FailureResult(ServerFailure()),
        };
      }
      return const FailureResult(ServerFailure());
    } catch (_) {
      return const FailureResult(ServerFailure());
    }
  }

  @override
  Future<AppResult<void>> resetPassword({
    required Email email,
    required VerificationCode code,
    required Password newPassword,
  }) async {
    try {
      await _publicClient.post<Map<String, dynamic>>(
        'auth/reset-password',
        data: {
          'email': email.value,
          'code': code.value,
          'newPassword': newPassword.value,
        },
      );
      return const Success(null);
    } on DioException catch (e) {
      if (e.isOffline) return const FailureResult(NetworkFailure());
      if (e.response != null) {
        final statusCode = e.response!.statusCode;
        final code = e.problemDetails.code;

        return switch ((statusCode, code)) {
          (_, 'CODIGO_INVALIDO') => const FailureResult(InvalidCodeFailure()),
          (_, 'CODIGO_EXPIRADO') => const FailureResult(ExpiredCodeFailure()),
          // El servidor responde 400 AUTH_ERROR cuando Cognito pausa los intentos
          // (LimitExceededException); 429 por si un día lo dice como en forgot-password.
          (429, _) || (_, 'LIMITE_EXCEDIDO') || (400, 'AUTH_ERROR') =>
            const FailureResult(TooManyRequestsFailure()),
          (404, _) => const FailureResult(UserNotFoundFailure()),
          (400, _) when e.userFriendlyMessage != null =>
            FailureResult(PasswordPolicyFailure(e.userFriendlyMessage!)),
          _ => const FailureResult(ServerFailure()),
        };
      }
      return const FailureResult(ServerFailure());
    } catch (_) {
      return const FailureResult(ServerFailure());
    }
  }

  @override
  Future<AppResult<void>> changePassword({
    required Password oldPassword,
    required Password newPassword,
  }) async {
    try {
      await _authenticatedClient.post<Map<String, dynamic>>(
        'auth/change-password',
        data: {
          'oldPassword': oldPassword.value,
          'newPassword': newPassword.value,
        },
      );
      return const Success(null);
    } on DioException catch (e) {
      if (e.response != null) {
        final statusCode = e.response!.statusCode;

        return switch (statusCode) {
          401 => FailureResult(InvalidCredentialsFailure(
              e.userFriendlyMessage ?? 'invalid_credentials')),
          400 when e.userFriendlyMessage != null =>
            FailureResult(PasswordPolicyFailure(e.userFriendlyMessage!)),
          _ => const FailureResult(ServerFailure()),
        };
      }
      return const FailureResult(ServerFailure());
    } catch (_) {
      return const FailureResult(ServerFailure());
    }
  }
}