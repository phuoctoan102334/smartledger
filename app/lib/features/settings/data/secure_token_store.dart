import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:smartledger/features/settings/domain/token_store.dart';

/// Token AI nằm trong keychain/Keystore — không bao giờ vào bảng CSDL (NFR-07).
class SecureTokenStore implements TokenStore {
  const SecureTokenStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String tokenKey = 'ai.token';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readToken() => _storage.read(key: tokenKey);

  @override
  Future<void> writeToken(String token) =>
      _storage.write(key: tokenKey, value: token);

  @override
  Future<void> deleteToken() => _storage.delete(key: tokenKey);
}
