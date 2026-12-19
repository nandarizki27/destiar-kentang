import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/network/api_exception.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/datasources/transaction_log_remote_datasource.dart';
import '../../data/repositories/transaction_log_repository_impl.dart';
import '../../domain/entities/cashier_option.dart';
import '../../domain/entities/transaction_log_entry.dart';
import '../../domain/repositories/transaction_log_repository.dart';

final Provider<TransactionLogRemoteDataSource> transactionLogRemoteDataSourceProvider =
    Provider<TransactionLogRemoteDataSource>((ref) {
  return TransactionLogRemoteDataSource(ref.read(dioClientProvider));
});

final Provider<TransactionLogRepository> transactionLogRepositoryProvider =
    Provider<TransactionLogRepository>((ref) {
  return TransactionLogRepositoryImpl(ref.read(transactionLogRemoteDataSourceProvider));
});

/// Daftar kasir untuk dropdown filter - di-fetch sekali dan di-cache selama
/// layar Log Transaksi masih terbuka (bukan autoDispose), karena datanya
/// jarang berubah dalam satu sesi pemakaian.
final FutureProvider<List<CashierOption>> transactionLogCashiersProvider =
    FutureProvider<List<CashierOption>>((ref) {
  return ref.read(transactionLogRepositoryProvider).getCashiers();
});

enum TransactionLogStatus { initial, loading, loaded, error }

/// Helper untuk format tanggal hari ini (yyyy-MM-dd)
String get _todayDateString => DateFormat('yyyy-MM-dd').format(DateTime.now());

class TransactionLogState {
  TransactionLogState({
    this.status = TransactionLogStatus.initial,
    this.items = const [],
    this.currentPage = 1,
    this.lastPage = 1,
    this.search,
    this.cashierId,
    String? dateFrom,
    String? dateTo,
    this.paymentMethod,
    this.transactionStatus,
    this.errorMessage,
    this.isRefunding = false,
  })  : dateFrom = dateFrom ?? _todayDateString,
        dateTo = dateTo ?? _todayDateString;

  final TransactionLogStatus status;
  final List<TransactionLogEntry> items;
  final int currentPage;
  final int lastPage;
  final String? search;
  final int? cashierId;
  final String? dateFrom;
  final String? dateTo;
  final String? paymentMethod;
  final String? transactionStatus;
  final String? errorMessage;
  final bool isRefunding;

  bool get hasNextPage => currentPage < lastPage;
  bool get hasPreviousPage => currentPage > 1;

  TransactionLogState copyWith({
    TransactionLogStatus? status,
    List<TransactionLogEntry>? items,
    int? currentPage,
    int? lastPage,
    String? search,
    bool clearSearch = false,
    int? cashierId,
    bool clearCashierId = false,
    String? dateFrom,
    bool clearDateFrom = false,
    String? dateTo,
    bool clearDateTo = false,
    String? paymentMethod,
    bool clearPaymentMethod = false,
    String? transactionStatus,
    bool clearTransactionStatus = false,
    String? errorMessage,
    bool? isRefunding,
  }) {
    return TransactionLogState(
      status: status ?? this.status,
      items: items ?? this.items,
      currentPage: currentPage ?? this.currentPage,
      lastPage: lastPage ?? this.lastPage,
      search: clearSearch ? null : (search ?? this.search),
      cashierId: clearCashierId ? null : (cashierId ?? this.cashierId),
      dateFrom: clearDateFrom ? null : (dateFrom ?? this.dateFrom),
      dateTo: clearDateTo ? null : (dateTo ?? this.dateTo),
      paymentMethod: clearPaymentMethod ? null : (paymentMethod ?? this.paymentMethod),
      transactionStatus: clearTransactionStatus ? null : (transactionStatus ?? this.transactionStatus),
      errorMessage: errorMessage,
      isRefunding: isRefunding ?? this.isRefunding,
    );
  }
}

class TransactionLogNotifier extends StateNotifier<TransactionLogState> {
  TransactionLogNotifier(this._repository) : super(TransactionLogState()) {
    // Otomatis fetch data transaksi hari ini saat provider dibuat
    load(
      dateFrom: state.dateFrom,
      dateTo: state.dateTo,
    );
  }

  final TransactionLogRepository _repository;

  Future<void> load({
    int page = 1,
    String? search,
    int? cashierId,
    String? dateFrom,
    String? dateTo,
    String? paymentMethod,
    String? status,
  }) async {
    state = state.copyWith(
      status: TransactionLogStatus.loading,
      search: search,
      clearSearch: search == null,
      cashierId: cashierId,
      clearCashierId: cashierId == null,
      dateFrom: dateFrom,
      clearDateFrom: dateFrom == null,
      dateTo: dateTo,
      clearDateTo: dateTo == null,
      paymentMethod: paymentMethod,
      clearPaymentMethod: paymentMethod == null,
      transactionStatus: status,
      clearTransactionStatus: status == null,
      errorMessage: null,
    );

    try {
      final result = await _repository.getTransactions(
        page: page,
        search: search,
        cashierId: cashierId,
        dateFrom: dateFrom,
        dateTo: dateTo,
        paymentMethod: paymentMethod,
        status: status,
      );

      state = state.copyWith(
        status: TransactionLogStatus.loaded,
        items: result.items,
        currentPage: result.currentPage,
        lastPage: result.lastPage,
      );
    } on ApiException catch (e) {
      state = state.copyWith(
        status: TransactionLogStatus.error,
        errorMessage: e.message,
      );
    } catch (e) {
      state = state.copyWith(
        status: TransactionLogStatus.error,
        errorMessage: 'Gagal memuat log transaksi: $e',
      );
    }
  }

  /// Return null kalau sukses, atau pesan error kalau gagal - dipakai layar
  /// untuk menampilkan SnackBar tanpa try/catch di widget.
  Future<String?> refund(int orderId, String? reason) async {
    state = state.copyWith(isRefunding: true);

    try {
      await _repository.refund(orderId, reason);

      // Reload halaman & filter yang sama supaya status item ter-update.
      await load(
        page: state.currentPage,
        search: state.search,
        cashierId: state.cashierId,
        dateFrom: state.dateFrom,
        dateTo: state.dateTo,
        paymentMethod: state.paymentMethod,
        status: state.transactionStatus,
      );

      state = state.copyWith(isRefunding: false);

      return null;
    } on ApiException catch (e) {
      state = state.copyWith(isRefunding: false);
      return e.message;
    } catch (e) {
      state = state.copyWith(isRefunding: false);
      return 'Gagal memproses refund: $e';
    }
  }
}

final StateNotifierProvider<TransactionLogNotifier, TransactionLogState> transactionLogProvider =
    StateNotifierProvider<TransactionLogNotifier, TransactionLogState>((ref) {
  return TransactionLogNotifier(ref.read(transactionLogRepositoryProvider));
});