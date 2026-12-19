import '../entities/user.dart';
import '../repositories/auth_repository.dart';

/// Usecase = 1 aksi bisnis spesifik. Dipisah per-usecase (bukan taruh
/// semua logic langsung di provider/repository) supaya setiap aksi mudah
/// ditest terpisah dan jelas apa saja "hal yang bisa dilakukan user" di
/// modul ini hanya dengan membaca daftar file di folder usecases/.
class LoginUseCase {
  LoginUseCase(this._repository);

  final AuthRepository _repository;

  Future<User> call({required String email, required String password}) {
    return _repository.login(email: email, password: password);
  }
}
