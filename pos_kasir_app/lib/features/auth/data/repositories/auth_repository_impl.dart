import '../../../../core/storage/secure_storage_service.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_datasource.dart';

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl(this._remoteDataSource, this._secureStorage);

  final AuthRemoteDataSource _remoteDataSource;
  final SecureStorageService _secureStorage;

  @override
  Future<User> login({required String email, required String password}) async {
    final result = await _remoteDataSource.login(email: email, password: password);

    // Token disimpan di sini (data layer), bukan di provider/UI - supaya
    // provider tidak perlu tahu-menahu soal mekanisme penyimpanan token.
    await _secureStorage.saveToken(result.token);

    return result.user.toEntity();
  }

  @override
  Future<void> logout() async {
    try {
      // Tetap coba beri tahu server supaya token dicabut juga di sana
      // (bukan cuma dihapus lokal) - mencegah token lama masih valid
      // kalau device dicuri/hilang setelah user "logout".
      await _remoteDataSource.logout();
    } finally {
      // Token lokal WAJIB dihapus meskipun request ke server gagal
      // (misal sedang tidak ada internet) - user tetap harus ter-logout
      // dari sisi app, jangan sampai macet gara-gara masalah jaringan.
      await _secureStorage.deleteToken();
    }
  }

  @override
  Future<User> getCurrentUser() async {
    final model = await _remoteDataSource.getCurrentUser();
    return model.toEntity();
  }

  @override
  Future<bool> hasValidToken() async {
    final token = await _secureStorage.getToken();
    return token != null && token.isNotEmpty;
  }
}
