/// Ringkasan penjualan & kas periode tertentu
class SalesSummary {
  const SalesSummary({
    required this.totalRevenue,
    required this.totalTransactions,
    required this.averageTransactionValue,
    required this.totalItemsSold,
    required this.totalOpeningBalance,
    required this.totalExpenses,
  });

  final int totalRevenue;
  final int totalTransactions;
  final int averageTransactionValue;
  final int totalItemsSold;
  final int totalOpeningBalance;
  final int totalExpenses;
}

/// Data titik di grafik tren
class SalesTrendPoint {
  const SalesTrendPoint({
    required this.date,
    required this.totalRevenue,
    required this.totalTransactions,
  });

  final DateTime date;
  final int totalRevenue;
  final int totalTransactions;
}

/// Produk terlaris
class TopProduct {
  const TopProduct({
    required this.productId,
    required this.productName,
    required this.totalQuantity,
    required this.totalRevenue,
    required this.rank,
  });

  final int productId;
  final String productName;
  final int totalQuantity;
  final int totalRevenue;
  final int rank;

  factory TopProduct.fromJson(Map<String, dynamic> json) {
    return TopProduct(
      productId: json['product_id'] ?? 0,
      productName: json['product_name'] ?? '',
      totalQuantity: json['total_quantity'] ?? 0,
      totalRevenue: json['total_revenue'] ?? 0,
      rank: json['rank'] ?? 0,
    );
  }
}

/// Rincian pengeluaran per kasir
class ExpenseItemDetail {
  const ExpenseItemDetail({
    required this.title,
    required this.amount,
  });

  final String title;
  final int amount;

  factory ExpenseItemDetail.fromJson(Map<String, dynamic> json) {
    return ExpenseItemDetail(
      title: json['title'] ?? json['description'] ?? '',
      amount: json['amount'] ?? 0,
    );
  }
}

/// Performa kasir & sesi shift
class CashierPerformance {
  const CashierPerformance({
    required this.cashierId,
    required this.cashierName,
    this.branchName,
    required this.sessionId,
    required this.totalTransactions,
    required this.totalRevenue,
    required this.shiftName,
    required this.openingBalance,
    required this.expenses,
    required this.cashSales,
    required this.qrisSales,
    required this.finalCashBalance,
    this.note,
    required this.expenseItems,
    required this.cashierTopProducts,
  });

  final int cashierId;
  final String cashierName;
  final String? branchName;
  final int sessionId;
  final int totalTransactions;
  final int totalRevenue;
  final String shiftName;
  final int openingBalance;
  final int expenses;
  final int cashSales;
  final int qrisSales;
  final int finalCashBalance;
  final String? note;
  final List<ExpenseItemDetail> expenseItems;
  final List<TopProduct> cashierTopProducts;

  int get netProfit => totalRevenue - expenses;

  factory CashierPerformance.fromJson(Map<String, dynamic> json) {
    return CashierPerformance(
      cashierId: json['cashier_id'] ?? 0,
      cashierName: json['cashier_name'] ?? '',
      branchName: json['branch_name'],
      sessionId: json['session_id'] ?? 0,
      totalTransactions: json['total_transactions'] ?? 0,
      totalRevenue: json['total_revenue'] ?? 0,
      shiftName: json['shift_name'] ?? '',
      openingBalance: json['opening_balance'] ?? 0,
      expenses: json['expenses'] ?? 0,
      cashSales: json['cash_sales'] ?? 0,
      qrisSales: json['qris_sales'] ?? 0,
      finalCashBalance: json['final_cash_balance'] ?? 0,
      note: json['note'],
      expenseItems: (json['expense_items'] as List?) != null
          ? (json['expense_items'] as List).map((e) => ExpenseItemDetail.fromJson(e)).toList()
          : [],
      cashierTopProducts: (json['top_products'] as List?) != null
          ? (json['top_products'] as List).map((p) => TopProduct.fromJson(p)).toList()
          : [],
    );
  }
}

/// Wrapper seluruh data laporan
class ReportData {
  const ReportData({
    required this.summary,
    required this.trend,
    required this.topProducts,
    required this.byCashier,
    required this.dateFrom,
    required this.dateTo,
  });

  final SalesSummary summary;
  final List<SalesTrendPoint> trend;
  final List<TopProduct> topProducts;
  final List<CashierPerformance> byCashier;
  final DateTime dateFrom;
  final DateTime dateTo;
}