import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../domain/usecases/get_current_user_usecase.dart';
import '../../domain/usecases/login_usecase.dart';
import '../../domain/usecases/logout_usecase.dart';
import 'auth_state.dart';

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier({
    required LoginUseCase loginUseCase,
    required LogoutUseCase logoutUseCase,
    required GetCurrentUserUseCase getCurrentUserUseCase,
    required Future<bool> Function() hasValidToken,
    required Future<void> Function() clearToken,
  })  : _loginUseCase = loginUseCase,
        _logoutUseCase = logoutUseCase,
        _getCurrentUserUseCase = getCurrentUserUseCase,
        _hasValidToken = hasValidToken,
        _clearToken = clearToken,
        super(const AuthState());

  final LoginUseCase _loginUseCase;
  final LogoutUseCase _logoutUseCase;
  final GetCurrentUserUseCase _getCurrentUserUseCase;
  final Future<bool> Function() _hasValidToken;
  final Future<void> Function() _clearToken;

  /// Dipanggil sekali saat app start - cek apakah ada token tersimpan dari
  /// sesi sebelumnya, dan kalau ada, validasi ke server (bukan cuma percaya
  /// token ada di storage - token bisa saja sudah di-revoke dari sisi lain).
  Future<void> checkAuthStatus() async {
    state = state.copyWith(status: AuthStatus.loading);

    final hasToken = await _hasValidToken();
    if (!hasToken) {
      state = state.copyWith(status: AuthStatus.unauthenticated);
      return;
    }

    try {
      final user = await _getCurrentUserUseCase();
      state = state.copyWith(status: AuthStatus.authenticated, user: user);
    } catch (_) {
      // Token ada tapi sudah tidak valid (expired/di-revoke) - anggap
      // belum login, jangan biarkan user stuck di loading screen.
      state = state.copyWith(status: AuthStatus.unauthenticated);
    }
  }

  Future<void> login({required String email, required String password}) async {
    state = state.copyWith(status: AuthStatus.loading, clearError: true);

    try {
      final user = await _loginUseCase(email: email, password: password);
      state = state.copyWith(status: AuthStatus.authenticated, user: user);
    } on ApiException catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        errorMessage: e.firstErrorFor('email') ?? e.message,
      );
    } catch (e) {
      // Tangkap SEMUA exception lain (JSON parse error, null safety, dll)
      // supaya state tidak pernah stuck di loading.
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        errorMessage: 'Terjadi kesalahan tidak terduga. $e',
      );
    }
  }

  Future<void> logout() async {
    await _logoutUseCase();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  /// Dipanggil oleh DioClient saat menerima 401 dari request MANAPUN
  /// (token expired di tengah pemakaian) - beda dari logout() biasa karena
  /// tidak perlu panggil API logout lagi (token sudah pasti invalid di server).
  void forceLogout() {
    _clearToken();
    state = const AuthState(
      status: AuthStatus.unauthenticated,
      errorMessage: 'Sesi Anda telah berakhir, silakan login kembali.',
    );
  }
}
