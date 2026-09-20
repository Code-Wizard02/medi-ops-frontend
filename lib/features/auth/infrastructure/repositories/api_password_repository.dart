import 'package:dio/dio.dart';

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
      if (e.response != null) {
        final statusCode = e.response!.statusCode;
        final data = e.response!.data;
        print('DioException in forgotPassword: $statusCode - $data');
        if (statusCode == 429) {
          return const FailureResult(TooManyRequestsFailure());
        } else if (statusCode == 400) {
          if (data is Map<String, dynamic>) {
            final detail = data['detail'] ?? data['title'];
            if (detail is String) return FailureResult(ServerFailure());
          }
        }
      } else {
        print('DioException in forgotPassword (no response): ${e.message}');
      }
      return const FailureResult(ServerFailure());
    } catch (e) {
      print('Unknown exception in forgotPassword: $e');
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
      if (e.response != null) {
        final statusCode = e.response!.statusCode;
        final data = e.response!.data;

        if (statusCode == 404) {
          return const FailureResult(UserNotFoundFailure());
        } else if (statusCode == 400 && data is Map<String, dynamic>) {
          String errorMessage = '';

          final invalidParams = data['invalid_params'];
          if (invalidParams is List && invalidParams.isNotEmpty) {
            final reasons = invalidParams
                .whereType<Map<String, dynamic>>()
                .map((param) => param['reason'])
                .whereType<String>();
            if (reasons.isNotEmpty) {
              errorMessage = reasons.join('\n');
            }
          }

          if (errorMessage.isEmpty) {
            final detail = data['detail'] ?? data['title'];
            if (detail is String && detail.isNotEmpty) {
              errorMessage = detail;
            }
          }

          if (errorMessage.isNotEmpty) {
            return FailureResult(PasswordPolicyFailure(errorMessage));
          }
        }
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
        final data = e.response!.data;

        if (statusCode == 401) {
          return const FailureResult(InvalidCredentialsFailure());
        } else if (statusCode == 400 && data is Map<String, dynamic>) {
          String errorMessage = '';

          final invalidParams = data['invalid_params'];
          if (invalidParams is List && invalidParams.isNotEmpty) {
            final reasons = invalidParams
                .whereType<Map<String, dynamic>>()
                .map((param) => param['reason'])
                .whereType<String>();
            if (reasons.isNotEmpty) {
              errorMessage = reasons.join('\n');
            }
          }

          if (errorMessage.isEmpty) {
            final detail = data['detail'] ?? data['title'];
            if (detail is String && detail.isNotEmpty) {
              errorMessage = detail;
            }
          }

          if (errorMessage.isNotEmpty) {
            return FailureResult(PasswordPolicyFailure(errorMessage));
          }
        }
      }
      return const FailureResult(ServerFailure());
    } catch (_) {
      return const FailureResult(ServerFailure());
    }
  }
}