import '../entities/user.dart';

/// Kontrak akses data auth. Domain layer (usecase) bergantung pada
/// interface ini, bukan implementasi konkret - memudahkan testing (bisa
/// di-mock) dan mengganti sumber data tanpa mengubah business logic.
abstract class AuthRepository {
  Future<User> login({required String email, required String password});

  Future<void> logout();

  Future<User> getCurrentUser();

  Future<bool> hasValidToken();
}
