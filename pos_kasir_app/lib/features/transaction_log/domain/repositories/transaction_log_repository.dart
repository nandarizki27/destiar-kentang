import '../entities/cashier_option.dart';
import '../entities/transaction_log_entry.dart';

abstract class TransactionLogRepository {
  /// Daftar SEMUA transaksi toko (lintas kasir & sesi, semua metode bayar
  /// & status) - khusus owner. Beda dari OrderRepository.getOrders() yang
  /// dipakai kasir dan dibatasi ke transaksi/sesi sendiri.
  Future<({List<TransactionLogEntry> items, int currentPage, int lastPage})> getTransactions({
    int page = 1,
    int perPage = 10,
    String? search,
    String? dateFrom,
    String? dateTo,
    String? paymentMethod,
    String? status,
    int? cashierId,
  });

  /// Refund PENUH untuk order QRIS yang sudah "paid". Backend yang
  /// memvalidasi syarat & permission - error dari server terlempar sebagai
  /// ApiException.
  Future<void> refund(int orderId, String? reason);

  /// Daftar kasir yang pernah bertransaksi di toko ini - dipakai populate
  /// dropdown filter "Semua Kasir".
  Future<List<CashierOption>> getCashiers();
}