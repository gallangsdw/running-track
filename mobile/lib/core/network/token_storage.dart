import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class TokenStorage {
  Future<String?> readAccessToken();
  Future<String?> readRefreshToken();
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  });
  Future<void> clearTokens();

  Future<String?> readUserJson();
  Future<void> saveUserJson(String json);

  Future<bool> readOnboardingCompleted();
  Future<void> setOnboardingCompleted(bool completed);
}

class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  static const _keyAccessToken = 'rt_access_token';
  static const _keyRefreshToken = 'rt_refresh_token';
  static const _keyUserJson = 'rt_user_json';
  static const _keyOnboardingDone = 'rt_onboarding_done';

  @override
  Future<String?> readAccessToken() => _storage.read(key: _keyAccessToken);

  @override
  Future<String?> readRefreshToken() => _storage.read(key: _keyRefreshToken);

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await Future.wait([
      _storage.write(key: _keyAccessToken, value: accessToken),
      _storage.write(key: _keyRefreshToken, value: refreshToken),
    ]);
  }

  @override
  Future<void> clearTokens() async {
    await Future.wait([
      _storage.delete(key: _keyAccessToken),
      _storage.delete(key: _keyRefreshToken),
      _storage.delete(key: _keyUserJson),
      _storage.delete(key: _keyOnboardingDone),
    ]);
  }

  @override
  Future<String?> readUserJson() => _storage.read(key: _keyUserJson);

  @override
  Future<void> saveUserJson(String json) =>
      _storage.write(key: _keyUserJson, value: json);

  @override
  Future<bool> readOnboardingCompleted() async {
    final val = await _storage.read(key: _keyOnboardingDone);
    return val == 'true';
  }

  @override
  Future<void> setOnboardingCompleted(bool completed) => _storage.write(
        key: _keyOnboardingDone,
        value: completed ? 'true' : 'false',
      );
}

final tokenStorageProvider = Provider<TokenStorage>((ref) {
  return SecureTokenStorage();
});
