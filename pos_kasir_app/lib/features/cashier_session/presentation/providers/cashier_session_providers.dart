import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/datasources/cashier_session_remote_datasource.dart';
import '../../data/repositories/cashier_session_repository_impl.dart';
import '../../domain/entities/cashier_session.dart';
import '../../domain/repositories/cashier_session_repository.dart';

enum CashierSessionStatus { initial, loading, active, none, error }

class CashierSessionState {
  const CashierSessionState({
    this.status = CashierSessionStatus.initial,
    this.session,
    this.errorMessage,
  });

  final CashierSessionStatus status;
  final CashierSession? session;
  final String? errorMessage;

  CashierSessionState copyWith({
    CashierSessionStatus? status,
    CashierSession? session,
    bool clearSession = false,
    String? errorMessage,
  }) {
    return CashierSessionState(
      status: status ?? this.status,
      session: clearSession ? null : (session ?? this.session),
      errorMessage: errorMessage,
    );
  }
}

class CashierSessionNotifier extends StateNotifier<CashierSessionState> {
  CashierSessionNotifier(this._repository) : super(const CashierSessionState());

  final CashierSessionRepository _repository;

  Future<void> checkCurrent() async {
    state = state.copyWith(status: CashierSessionStatus.loading);
    try {
      final session = await _repository.getCurrent();
      state = session != null
          ? state.copyWith(status: CashierSessionStatus.active, session: session)
          : state.copyWith(status: CashierSessionStatus.none, clearSession: true);
    } on ApiException catch (e) {
      state = state.copyWith(status: CashierSessionStatus.error, errorMessage: e.message);
    }
  }

  Future<CashierSessionSummary?> fetchSessionSummary() async {
    try {
      // Panggil datasource melalui repository
      return await _repository.getSessionSummary();
    } on ApiException {
      return null;
    }
  }

  Future<bool> open(int openingBalance) async {
    state = state.copyWith(status: CashierSessionStatus.loading, errorMessage: null);
    try {
      final session = await _repository.open(openingBalance);
      state = state.copyWith(status: CashierSessionStatus.active, session: session);
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(status: CashierSessionStatus.none, errorMessage: e.message);
      return false;
    }
  }

  Future<bool> close({required int closingBalance, String? note}) async {
    state = state.copyWith(status: CashierSessionStatus.loading, errorMessage: null);
    try {
      await _repository.close(closingBalance: closingBalance, note: note);
      state = state.copyWith(status: CashierSessionStatus.none, clearSession: true);
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(status: CashierSessionStatus.active, errorMessage: e.message);
      return false;
    }
  }
}

final Provider<CashierSessionRemoteDataSource> cashierSessionRemoteDataSourceProvider =
    Provider<CashierSessionRemoteDataSource>((ref) {
  return CashierSessionRemoteDataSource(ref.read(dioClientProvider));
});

final Provider<CashierSessionRepository> cashierSessionRepositoryProvider =
    Provider<CashierSessionRepository>((ref) {
  return CashierSessionRepositoryImpl(ref.read(cashierSessionRemoteDataSourceProvider));
});

final StateNotifierProvider<CashierSessionNotifier, CashierSessionState> cashierSessionProvider =
    StateNotifierProvider<CashierSessionNotifier, CashierSessionState>((ref) {
  return CashierSessionNotifier(ref.read(cashierSessionRepositoryProvider));
});