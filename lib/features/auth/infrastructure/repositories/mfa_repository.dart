import 'package:dio/dio.dart';

import '../../../../core/errors/backend_error_code.dart';
import '../../../../core/errors/dio_exception_extension.dart';
import '../../../../core/result/app_result.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/entities/mfa_models.dart';
import '../../domain/entities/user.dart';
import '../datasources/secure_token_storage.dart';

/// Repositorio de autenticación en dos pasos TOTP y política MFA (HU-002d, AP-12).
class MfaRepository {
  const MfaRepository({
    required Dio authenticatedClient,
    required Dio publicClient,
    required SecureTokenStorage storage,
  })  : _authDio = authenticatedClient,
        _publicDio = publicClient,
        _storage = storage;

  final Dio _authDio;
  final Dio _publicDio;
  final SecureTokenStorage _storage;

  Future<AppResult<T>> _call<T>(Future<T> Function() run) async {
    try {
      return Success(await run());
    } on DioException catch (e) {
      final data = e.response?.data;
      final code = data is Map<String, dynamic> ? data['code'] as String? : null;
      final fallback = switch (code) {
        BackendErrorCode.mfaInvalidCode =>
          'El código de 6 dígitos no es válido. Verifica tu autenticador e inténtalo de nuevo.',
        BackendErrorCode.mfaChallengeExpired =>
          'La sesión de verificación expiró. Inicia sesión nuevamente.',
        BackendErrorCode.mfaRequiredByOrg =>
          'Tu organización exige verificación en dos pasos activa.',
        _ => 'No se pudo completar la operación de seguridad.',
      };
      return FailureResult(
        MfaFailure(e.userFriendlyMessage ?? fallback, code: code),
      );
    } catch (_) {
      return const FailureResult(
        MfaFailure('Respuesta inesperada del servidor.'),
      );
    }
  }

  /// Consulta el estado MFA del usuario y las organizaciones que lo exigen.
  Future<AppResult<MfaStatus>> getStatus() => _call(() async {
        final r = await _authDio.get<Map<String, dynamic>>('/auth/mfa/status');
        return MfaStatus.fromJson(r.data ?? const {});
      });

  /// Inicia la asociación de una app autenticadora TOTP.
  Future<AppResult<TotpAssociation>> associateTotp() => _call(() async {
        final r =
            await _authDio.post<Map<String, dynamic>>('/auth/mfa/totp/associate');
        return TotpAssociation.fromJson(r.data ?? const {});
      });

  /// Verifica el código TOTP de 6 dígitos y activa MFA en la cuenta.
  Future<AppResult<bool>> verifyTotp({
    required String code,
    String? deviceName,
  }) =>
      _call(() async {
        final trimmedDevice = deviceName?.trim();
        final r = await _authDio.post<Map<String, dynamic>>(
          '/auth/mfa/totp/verify',
          data: {
            'code': code.trim(),
            if (trimmedDevice != null && trimmedDevice.isNotEmpty)
              'deviceName': trimmedDevice,
          },
        );
        return r.data?['mfaEnabled'] as bool? ?? true;
      });

  /// Desactiva MFA TOTP previa confirmación con un código vigente.
  Future<AppResult<bool>> disableTotp({required String code}) => _call(() async {
        final r = await _authDio.post<Map<String, dynamic>>(
          '/auth/mfa/totp/disable',
          data: {'code': code.trim()},
        );
        return r.data?['mfaEnabled'] as bool? ?? false;
      });

  /// Completa el desafío `SOFTWARE_TOKEN_MFA` durante el inicio de sesión.
  Future<AppResult<AuthSession>> respondToChallenge({
    required String email,
    required String challengeSession,
    required String code,
  }) =>
      _call(() async {
        final r = await _publicDio.post<Map<String, dynamic>>(
          '/auth/mfa/challenge',
          data: {
            'email': email,
            'challengeSession': challengeSession,
            'code': code.trim(),
          },
        );
        final data = r.data!;
        final userData = data['user'] as Map<String, dynamic>;
        final user = User(
          id: userData['userId'] as String,
          email: userData['email'] as String,
          status: userData['status'] as String,
          displayName: userData['fullName'] as String?,
        );
        final expiresIn = data['expiresIn'] as int;
        final session = AuthSession(
          user: user,
          accessToken: data['accessToken'] as String,
          idToken: data['idToken'] as String,
          refreshToken: data['refreshToken'] as String,
          tokenType: data['tokenType'] as String? ?? 'Bearer',
          expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
        );
        await _storage.saveSession(session);
        return session;
      });

  /// Actualiza la política MFA de una organización (`org.admin`, AP-12).
  Future<AppResult<OrganizationMfaPolicyResult>> updateOrganizationMfaPolicy(
    String organizationId, {
    required String mfaPolicy,
  }) =>
      _call(() async {
        final r = await _authDio.put<Map<String, dynamic>>(
          '/organizations/$organizationId/mfa-policy',
          data: {'mfaPolicy': mfaPolicy},
        );
        return OrganizationMfaPolicyResult.fromJson(r.data ?? const {});
      });
}
