import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/entities/auth_session.dart';
import '../../domain/entities/user.dart';

class SecureTokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _keyAccessToken = 'access_token';
  static const _keyIdToken = 'id_token';
  static const _keyRefreshToken = 'refresh_token';
  static const _keyTokenType = 'token_type';
  static const _keyExpiresAt = 'expires_at';
  
  static const _keyUserId = 'user_id';
  static const _keyUserEmail = 'user_email';
  static const _keyUserStatus = 'user_status';
  static const _keyUserFullName = 'user_full_name';

  Future<void> saveSession(AuthSession session) async {
    // Escrituras en serie: en web la primera escritura crea la llave de cifrado,
    // y escribir en paralelo genera varias llaves y deja valores ilegibles.
    final values = {
      _keyAccessToken: session.accessToken,
      _keyIdToken: session.idToken,
      _keyRefreshToken: session.refreshToken,
      _keyTokenType: session.tokenType,
      _keyExpiresAt: session.expiresAt.toIso8601String(),
      _keyUserId: session.user.id,
      _keyUserEmail: session.user.email,
      _keyUserStatus: session.user.status,
      _keyUserFullName: session.user.displayName ?? '',
    };
    for (final entry in values.entries) {
      await _storage.write(key: entry.key, value: entry.value);
    }
  }

  Future<AuthSession?> loadSession() async {
    try {
      return await _readSession();
    } catch (_) {
      // Valores que ya no se pueden descifrar: se descarta la sesión.
      await clearSession();
      return null;
    }
  }

  Future<AuthSession?> _readSession() async {
    final accessToken = await _storage.read(key: _keyAccessToken);
    final idToken = await _storage.read(key: _keyIdToken);
    final refreshToken = await _storage.read(key: _keyRefreshToken);
    final tokenType = await _storage.read(key: _keyTokenType);
    final expiresAtStr = await _storage.read(key: _keyExpiresAt);
    
    final userId = await _storage.read(key: _keyUserId);
    final userEmail = await _storage.read(key: _keyUserEmail);
    final userStatus = await _storage.read(key: _keyUserStatus);
    final userFullName = await _storage.read(key: _keyUserFullName);

    if (accessToken == null ||
        idToken == null ||
        refreshToken == null ||
        tokenType == null ||
        expiresAtStr == null ||
        userId == null ||
        userEmail == null ||
        userStatus == null) {
      return null;
    }

    final expiresAt = DateTime.tryParse(expiresAtStr);
    if (expiresAt == null) return null;

    final user = User(
      id: userId,
      email: userEmail,
      status: userStatus,
      displayName: userFullName?.isEmpty == true ? null : userFullName,
    );

    return AuthSession(
      user: user,
      accessToken: accessToken,
      idToken: idToken,
      refreshToken: refreshToken,
      tokenType: tokenType,
      expiresAt: expiresAt,
    );
  }

  Future<void> clearSession() async {
    await _storage.deleteAll();
  }
}