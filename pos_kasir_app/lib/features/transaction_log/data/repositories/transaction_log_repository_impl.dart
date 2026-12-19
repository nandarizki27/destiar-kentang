import '../../domain/entities/cashier_option.dart';
import '../../domain/entities/transaction_log_entry.dart';
import '../../domain/repositories/transaction_log_repository.dart';
import '../datasources/transaction_log_remote_datasource.dart';

class TransactionLogRepositoryImpl implements TransactionLogRepository {
  TransactionLogRepositoryImpl(this._remoteDataSource);

  final TransactionLogRemoteDataSource _remoteDataSource;

  @override
  Future<({List<TransactionLogEntry> items, int currentPage, int lastPage})> getTransactions({
    int page = 1,
    int perPage = 10,
    String? search,
    String? dateFrom,
    String? dateTo,
    String? paymentMethod,
    String? status,
    int? cashierId,
  }) async {
    final result = await _remoteDataSource.getTransactions(
      page: page,
      search: search,
      dateFrom: dateFrom,
      dateTo: dateTo,
      paymentMethod: paymentMethod,
      status: status,
      cashierId: cashierId,
    );

    return (
      items: result.items.map((m) => m.toEntity()).toList(),
      currentPage: result.currentPage,
      lastPage: result.lastPage,
    );
  }

  @override
  Future<void> refund(int orderId, String? reason) {
    return _remoteDataSource.refund(orderId, reason);
  }

  @override
  Future<List<CashierOption>> getCashiers() {
    return _remoteDataSource.getCashiers();
  }
}