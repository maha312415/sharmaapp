import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'token_store.dart';

/// Android Keystore backed storage. Passwords are never stored.
class SecureTokenStore implements TokenStore {
  static const _key = 'session_token';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
