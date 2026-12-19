import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../../data/datasources/auth_remote_datasource.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/usecases/get_current_user_usecase.dart';
import '../../domain/usecases/login_usecase.dart';
import '../../domain/usecases/logout_usecase.dart';
import 'auth_notifier.dart';
import 'auth_state.dart';

final Provider<SecureStorageService> secureStorageProvider = Provider<SecureStorageService>((ref) {
  return SecureStorageService(const FlutterSecureStorage());
});

/// dioClientProvider sengaja diberi callback onUnauthorized yang me-refer
/// balik ke authNotifierProvider - ini AMAN meski terlihat seperti circular
/// dependency, karena callback baru benar-benar dieksekusi belakangan (saat
/// ada response 401), bukan saat provider ini pertama kali dibuat.
///
/// CATATAN PENTING: tipe variabel (Provider<DioClient>) HARUS dituliskan
/// eksplisit di sini (bukan cuma lewat generic constructor-nya) - tanpa ini,
/// Dart gagal compile dengan error "circularity found during type inference"
/// karena dioClientProvider dan authNotifierProvider saling mereferensi
/// (langsung & lewat rantai authRepositoryProvider).
final Provider<DioClient> dioClientProvider = Provider<DioClient>((ref) {
  return DioClient(
    ref.read(secureStorageProvider),
    onUnauthorized: () => ref.read(authNotifierProvider.notifier).forceLogout(),
  );
});

final Provider<AuthRemoteDataSource> authRemoteDataSourceProvider = Provider<AuthRemoteDataSource>((ref) {
  return AuthRemoteDataSource(ref.read(dioClientProvider));
});

final Provider<AuthRepository> authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl(
    ref.read(authRemoteDataSourceProvider),
    ref.read(secureStorageProvider),
  );
});

final StateNotifierProvider<AuthNotifier, AuthState> authNotifierProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final repository = ref.read(authRepositoryProvider);
  final secureStorage = ref.read(secureStorageProvider);

  return AuthNotifier(
    loginUseCase: LoginUseCase(repository),
    logoutUseCase: LogoutUseCase(repository),
    getCurrentUserUseCase: GetCurrentUserUseCase(repository),
    hasValidToken: repository.hasValidToken,
    clearToken: secureStorage.deleteToken,
  );
});
