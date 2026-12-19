class CashierSession {
  const CashierSession({
    required this.id,
    required this.openingBalance,
    required this.status,
    this.closingBalance,
    this.expectedBalance,
    this.difference,
    this.openedAt,
  });

  final int id;
  final int openingBalance;
  final int? closingBalance;
  final int? expectedBalance;
  final int? difference;
  final String status;
  final DateTime? openedAt;

  bool get isOpen => status == 'open';
}

/// Ringkasan penjualan sesi kasir yang sedang aktif — dipakai layar Tutup
/// Sesi untuk menampilkan Modal Awal, Penjualan Cash, Penjualan QRIS, Total
/// Penjualan, Pengeluaran, dan Kas Seharusnya sebelum kasir memasukkan kas fisik aktual.
class CashierSessionSummary {
  const CashierSessionSummary({
    required this.openingBalance,
    required this.cashSales,
    required this.qrisSales,
    required this.totalSales,
    required this.totalExpenses,
    required this.expectedBalance,
    this.expenses = const [],
  });

  final int openingBalance;
  final int cashSales;
  final int qrisSales;
  final int totalSales;

  /// Total pengeluaran yang dicatat kasir selama sesi.
  final int totalExpenses;

  /// Kas Seharusnya = Modal Awal + Penjualan Cash - Total Pengeluaran
  final int expectedBalance;

  /// Detail pengeluaran untuk ditampilkan di layar tutup sesi.
  final List<ExpenseSummaryItem> expenses;
}

/// Item ringkasan pengeluaran (cukup dari response API, tidak perlu
/// instance Expense penuh karena hanya untuk display di tutup sesi).
class ExpenseSummaryItem {
  const ExpenseSummaryItem({
    required this.amount,
    required this.description,
  });

  final int amount;
  final String description;
}