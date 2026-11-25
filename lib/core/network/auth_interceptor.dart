import 'dart:async';

import 'package:dio/dio.dart';

import '../../core/errors/backend_error_code.dart';
import '../../core/errors/dio_exception_extension.dart';
import '../../core/result/app_result.dart';
import '../../features/auth/application/use_cases/refresh_session.dart';
import '../../features/auth/infrastructure/datasources/secure_token_storage.dart';

class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required SecureTokenStorage storage,
    required RefreshSession refreshSessionUseCase,
    required Dio publicDio,
    required StreamController<void> logoutController,
    required StreamController<void> privacyPendingController,
    required StreamController<void> onboardingPendingController,
    required StreamController<void> mfaRequiredController,
  })  : _storage = storage,
        _refreshSessionUseCase = refreshSessionUseCase,
        _publicDio = publicDio,
        _logoutController = logoutController,
        _privacyPendingController = privacyPendingController,
        _onboardingPendingController = onboardingPendingController,
        _mfaRequiredController = mfaRequiredController;

  final SecureTokenStorage _storage;
  final RefreshSession _refreshSessionUseCase;
  final Dio _publicDio;
  final StreamController<void> _logoutController;
  final StreamController<void> _privacyPendingController;
  final StreamController<void> _onboardingPendingController;
  final StreamController<void> _mfaRequiredController;

  bool _isRefreshing = false;
  final _requestsQueue = <Map<String, dynamic>>[];

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final session = await _storage.loadSession();
    if (session != null) {
      options.headers['Authorization'] = 'Bearer ${session.accessToken}';
    }
    return handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final statusCode = err.response?.statusCode;
    final problem = err.problemDetails;

    if (statusCode == 403) {
      switch (problem.code) {
        case BackendErrorCode.privacyPending:
          _privacyPendingController.add(null);
          return handler.next(err);
        case BackendErrorCode.onboardingPending:
          _onboardingPendingController.add(null);
          return handler.next(err);
        case BackendErrorCode.mfaRequired:
          // HU-002d / AP-12: no borrar la sesión para que el usuario pueda
          // configurar TOTP en /profile/seguridad sin cerrar sesión.
          _mfaRequiredController.add(null);
          return handler.next(err);
        case BackendErrorCode.accountSuspended:
        case BackendErrorCode.accountDeactivated:
        case BackendErrorCode.accountSuspendedLegacy:
          await _storage.clearSession();
          _logoutController.add(null);
          return handler.next(err);
        default:
          return handler.next(err);
      }
    }

    if (statusCode == 401) {
      final session = await _storage.loadSession();
      final refreshToken = session?.refreshToken;

      if (refreshToken == null) {
        await _storage.clearSession();
        _logoutController.add(null);
        return handler.next(err);
      }

      if (_isRefreshing) {
        final completer = Completer<Response<dynamic>>();
        _requestsQueue.add({
          'options': err.requestOptions,
          'completer': completer,
        });

        try {
          final response = await completer.future;
          return handler.resolve(response);
        } on DioException catch (e) {
          return handler.next(e);
        }
      }

      _isRefreshing = true;

      final result = await _refreshSessionUseCase(
        RefreshSessionParams(refreshToken: refreshToken),
      );

      _isRefreshing = false;

      switch (result) {
        case Success():
          final newSession = await _storage.loadSession();
          final newAccessToken = newSession?.accessToken;

          if (newAccessToken != null) {
            err.requestOptions.headers['Authorization'] =
                'Bearer $newAccessToken';
            try {
              final response = await _publicDio.fetch<dynamic>(
                err.requestOptions,
              );

              for (final request in _requestsQueue) {
                final options = request['options'] as RequestOptions;
                final completer =
                    request['completer'] as Completer<Response<dynamic>>;

                options.headers['Authorization'] = 'Bearer $newAccessToken';
                _publicDio.fetch<dynamic>(options).then((res) {
                  completer.complete(res);
                }).catchError((dynamic error) {
                  if (error is DioException) {
                    completer.completeError(error);
                  } else {
                    completer.completeError(
                        DioException(requestOptions: options, error: error));
                  }
                });
              }
              _requestsQueue.clear();
              return handler.resolve(response);
            } on DioException catch (retryErr) {
              _requestsQueue.clear();
              return handler.next(retryErr);
            }
          } else {
            _requestsQueue.clear();
            await _storage.clearSession();
            _logoutController.add(null);
            return handler.next(err);
          }

        case FailureResult():
          _requestsQueue.clear();
          await _storage.clearSession();
          _logoutController.add(null);
          return handler.next(err);
      }
    }

    return handler.next(err);
  }
}