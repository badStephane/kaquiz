import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/api/api_exception.dart';

/// Where the server's access token is kept between launches.
abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

/// The stored access token, for an authenticated call. No session fails
/// like an expired token: a 401, so callers handle both the same way.
Future<String> requireAccessToken(TokenStore tokens) async {
  final token = await tokens.read();
  if (token == null || token.isEmpty) {
    throw const ApiException(statusCode: 401, message: 'not signed in');
  }
  return token;
}

/// Keychain on iOS, encrypted storage on Android.
class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'access_token';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
