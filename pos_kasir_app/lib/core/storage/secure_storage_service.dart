import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Menyimpan token autentikasi secara terenkripsi (Keychain di iOS,
/// EncryptedSharedPreferences di Android) - BUKAN pakai SharedPreferences
/// biasa yang tersimpan sebagai plain text dan bisa dibaca kalau device
/// di-root/jailbreak.
class SecureStorageService {
  SecureStorageService(this._storage);

  final FlutterSecureStorage _storage;

  static const _tokenKey = 'auth_token';

  Future<void> saveToken(String token) => _storage.write(key: _tokenKey, value: token);

  Future<String?> getToken() => _storage.read(key: _tokenKey);

  Future<void> deleteToken() => _storage.delete(key: _tokenKey);
}
