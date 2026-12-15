import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../../../../core/errors/dio_exception_extension.dart';
import '../../../../core/result/app_result.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/entities/user.dart';
import '../../domain/errors/auth_failure.dart';
import '../datasources/secure_token_storage.dart';
import 'browser.dart' as browser;

/// Inicio de sesión con Google por el Hosted UI de Cognito (HU-001a).
///
/// [start] pide al backend el endpoint de Cognito, genera el verificador PKCE y el
/// `state`, los guarda en sessionStorage y manda al navegador a Google. Al regresar,
/// [complete] comprueba el `state` y canjea el código en `POST /auth/federated`, que
/// responde igual que el login con contraseña.
class GoogleSignInService {
  GoogleSignInService({
    required Dio client,
    required SecureTokenStorage storage,
    Random? random,
  })  : _client = client,
        _storage = storage,
        _random = random ?? Random.secure();

  static const callbackPath = '/auth/callback';
  static const _verifierKey = 'mediops.google.verifier';
  static const _stateKey = 'mediops.google.state';
  static const _linkRetryKey = 'mediops.google.linkRetry';

  final Dio _client;
  final SecureTokenStorage _storage;
  final Random _random;

  /// Esquema con el que Cognito regresa a la app móvil (registrado en el cliente
  /// del pool y en el AndroidManifest).
  static const mobileCallbackScheme = 'mediops';
  static const mobileRedirectUri = '$mobileCallbackScheme://callback';

  /// En la web Cognito regresa a la raíz del sitio (siempre sirve la app); `main`
  /// lleva de ahí a `#/auth/callback`. En el móvil regresa a `mediops://callback`.
  String get redirectUri =>
      kIsWeb ? '${browser.currentOrigin()}/' : mobileRedirectUri;

  /// Manda a Google. Si falla antes de salir de la app, devuelve el error.
  ///
  /// En la web el navegador sale de la app y el resultado llega por la ruta de
  /// regreso, así que devuelve `null`. En el móvil abre una pestaña del navegador y
  /// devuelve los parámetros del regreso (`code`, `state` o `error`) para que los
  /// procese [AuthCallbackPage]; también `null` si el usuario cerró la pestaña.
  Future<AppResult<Map<String, String>?>> start() async {
    try {
      final response =
          await _client.get<Map<String, dynamic>>('auth/federated/config');
      final config = response.data;
      if (config == null) return const FailureResult(ServerFailure());

      final verifier = _randomString(64);
      final state = _randomString(32);
      browser.writeSession(_verifierKey, verifier);
      browser.writeSession(_stateKey, state);

      final challenge = base64Url
          .encode(sha256.convert(utf8.encode(verifier)).bytes)
          .replaceAll('=', '');
      final scopes = (config['scopes'] as List<dynamic>?)?.join(' ') ??
          'openid email profile';
      final url = Uri.parse(config['authorizeEndpoint'] as String).replace(
        queryParameters: {
          'identity_provider': config['provider'] as String? ?? 'Google',
          'client_id': config['clientId'] as String,
          'response_type': 'code',
          'scope': scopes,
          'redirect_uri': redirectUri,
          'state': state,
          'code_challenge': challenge,
          'code_challenge_method': 'S256',
        },
      );
      if (kIsWeb) {
        browser.redirectTo(url.toString());
        return const Success(null);
      }
      try {
        final result = await FlutterWebAuth2.authenticate(
          url: url.toString(),
          callbackUrlScheme: mobileCallbackScheme,
        );
        return Success(Uri.parse(result).queryParameters);
      } on PlatformException catch (e) {
        _clearPending();
        if (e.code == 'CANCELED') return const Success(null);
        rethrow;
      }
    } on DioException catch (_) {
      return const FailureResult(ServerFailure());
    } catch (_) {
      return const FailureResult(ServerFailure());
    }
  }

  /// Si el regreso trae `CUENTA_VINCULADA`, Cognito acaba de unir Google con la cuenta
  /// de contraseña y hay que volver a pedir el inicio. Sólo se reintenta una vez.
  bool shouldRetryAfterLink(String? errorDescription) {
    if (errorDescription == null ||
        !errorDescription.contains('CUENTA_VINCULADA')) {
      return false;
    }
    if (browser.readSession(_linkRetryKey) != null) return false;
    browser.writeSession(_linkRetryKey, '1');
    return true;
  }

  Future<AppResult<AuthSession>> complete({
    required String code,
    required String? state,
  }) async {
    final verifier = browser.readSession(_verifierKey);
    final expectedState = browser.readSession(_stateKey);
    _clearPending();
    if (verifier == null || expectedState == null || state != expectedState) {
      return const FailureResult(
          InvalidCredentialsFailure('El inicio con Google expiró. Vuelve a intentarlo.'));
    }

    try {
      final response = await _client.post<Map<String, dynamic>>(
        'auth/federated',
        data: {
          'code': code,
          'codeVerifier': verifier,
          'redirectUri': redirectUri,
        },
      );
      final data = response.data;
      if (data == null) return const FailureResult(ServerFailure());

      final userData = data['user'] as Map<String, dynamic>;
      final session = AuthSession(
        user: User(
          id: userData['userId'] as String,
          email: userData['email'] as String,
          status: userData['status'] as String,
          displayName: userData['fullName'] as String?,
        ),
        accessToken: data['accessToken'] as String,
        idToken: data['idToken'] as String,
        refreshToken: data['refreshToken'] as String,
        tokenType: data['tokenType'] as String? ?? 'Bearer',
        expiresAt:
            DateTime.now().add(Duration(seconds: data['expiresIn'] as int)),
      );
      await _storage.saveSession(session);
      browser.removeSession(_linkRetryKey);
      return Success(session);
    } on DioException catch (e) {
      final message = e.userFriendlyMessage;
      if (e.isOffline) return const FailureResult(NetworkFailure());
      return switch (e.response?.statusCode) {
        400 || 403 || 409 when message != null =>
          FailureResult(FederatedSignInFailure(message, code: e.problemDetails.code)),
        _ => const FailureResult(ServerFailure()),
      };
    } catch (_) {
      return const FailureResult(ServerFailure());
    }
  }

  void _clearPending() {
    browser.removeSession(_verifierKey);
    browser.removeSession(_stateKey);
  }

  String _randomString(int length) {
    const alphabet =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    return List.generate(
      length,
      (_) => alphabet[_random.nextInt(alphabet.length)],
    ).join();
  }
}
