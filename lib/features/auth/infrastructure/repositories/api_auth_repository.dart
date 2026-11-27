import 'dart:developer';

import 'package:dio/dio.dart';

import '../../../../core/errors/dio_exception_extension.dart';
import '../../../../core/result/app_result.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/entities/mfa_models.dart';
import '../../domain/entities/user.dart';
import '../../domain/errors/auth_failure.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/value_objects/email.dart';
import '../../domain/value_objects/password.dart';
import '../datasources/secure_token_storage.dart';

class ApiAuthRepository implements AuthRepository {
  const ApiAuthRepository({
    required Dio client,
    required SecureTokenStorage storage,
  })  : _client = client,
        _storage = storage;

  final Dio _client;
  final SecureTokenStorage _storage;

  @override
  Future<AppResult<SignInOutcome>> signIn({
    required Email email,
    required Password password,
  }) async {
    try {
      final response = await _client.post<Map<String, dynamic>>(
        'auth/login',
        data: {
          'email': email.value,
          'password': password.value,
        },
      );

      final data = response.data;
      if (data == null) {
        return const FailureResult(ServerFailure());
      }

      // HU-002d: desafío MFA TOTP cuando el usuario tiene 2FA activo.
      if (data['mfaRequired'] == true) {
        final challenge = MfaChallenge.fromJson(data, email: email.value);
        if (challenge.challengeSession.isEmpty) {
          return const FailureResult(ServerFailure());
        }
        return Success(SignInMfaChallenge(challenge));
      }

      final userData = data['user'] as Map<String, dynamic>;
      final user = User(
        id: userData['userId'] as String,
        email: userData['email'] as String,
        status: userData['status'] as String,
        displayName: userData['fullName'] as String?,
      );

      final expiresIn = data['expiresIn'] as int;
      final expiresAt = DateTime.now().add(Duration(seconds: expiresIn));

      final session = AuthSession(
        user: user,
        accessToken: data['accessToken'] as String,
        idToken: data['idToken'] as String,
        refreshToken: data['refreshToken'] as String,
        tokenType: data['tokenType'] as String? ?? 'Bearer',
        expiresAt: expiresAt,
      );

      await _storage.saveSession(session);

      return Success(SignInAuthenticated(session));
    } on DioException catch (e) {
      log('DioException en signIn: ${e.message}',
          name: 'ApiAuthRepository', error: e);
      if (e.response != null) {
        final statusCode = e.response!.statusCode;
        final data = e.response!.data;
        log('Response Status: $statusCode, Data: $data',
            name: 'ApiAuthRepository');

        return switch (statusCode) {
          400 when e.userFriendlyMessage != null =>
            FailureResult(RegistrationFailure(e.userFriendlyMessage!)),
          401 => FailureResult(InvalidCredentialsFailure(
              e.userFriendlyMessage ?? 'invalid_credentials')),
          403 => const FailureResult(AccountSuspendedFailure()),
          409 => FailureResult(AccountNotVerifiedFailure(email.value)),
          _ => const FailureResult(ServerFailure()),
        };
      }
      return const FailureResult(ServerFailure());
    } catch (e, stackTrace) {
      log('Error desconocido en signIn: $e',
          name: 'ApiAuthRepository', error: e, stackTrace: stackTrace);
      return const FailureResult(ServerFailure());
    }
  }

  @override
  Future<AppResult<AuthSession?>> currentSession() async {
    try {
      final session = await _storage.loadSession();
      return Success(session);
    } catch (_) {
      return const Success(null);
    }
  }

  @override
  Future<AppResult<AuthSession>> refreshSession(String refreshToken) async {
    try {
      final response = await _client.post<Map<String, dynamic>>(
        'auth/refresh',
        data: {'refreshToken': refreshToken},
      );

      final data = response.data;
      if (data == null) {
        return const FailureResult(ServerFailure());
      }

      final userData = data['user'] as Map<String, dynamic>;
      final user = User(
        id: userData['userId'] as String,
        email: userData['email'] as String,
        status: userData['status'] as String,
        displayName: userData['fullName'] as String?,
      );

      final expiresIn = data['expiresIn'] as int;
      final expiresAt = DateTime.now().add(Duration(seconds: expiresIn));

      final session = AuthSession(
        user: user,
        accessToken: data['accessToken'] as String,
        idToken: data['idToken'] as String,
        refreshToken: data['refreshToken'] as String,
        tokenType: data['tokenType'] as String? ?? 'Bearer',
        expiresAt: expiresAt,
      );

      await _storage.saveSession(session);

      return Success(session);
    } on DioException catch (e) {
      if (e.response != null) {
        final statusCode = e.response!.statusCode;
        return switch (statusCode) {
          401 => const FailureResult(SessionExpiredFailure()),
          403 => const FailureResult(SessionRevokedFailure()),
          404 => const FailureResult(UserNotFoundFailure()),
          _ => const FailureResult(ServerFailure()),
        };
      }
      return const FailureResult(ServerFailure());
    } catch (_) {
      return const FailureResult(ServerFailure());
    }
  }

  @override
  Future<AppResult<void>> signOut({
    required String refreshToken,
    String? sessionId,
    bool allDevices = false,
  }) async {
    final session = await _storage.loadSession();
    final accessToken = session?.accessToken;
    await _storage.clearSession();

    try {
      await _client.post<void>(
        'auth/logout',
        data: {
          'refreshToken': refreshToken,
          'sessionId': ?sessionId,
          'allDevices': allDevices,
        },
        options: Options(
          headers: {
            if (accessToken != null) 'Authorization': 'Bearer $accessToken',
          },
        ),
      );
    } catch (_) {}
    return const Success(null);
  }
}