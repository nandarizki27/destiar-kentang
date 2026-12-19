class TodaySummary {
  const TodaySummary({
    required this.totalRevenue,
    required this.cashRevenue,
    required this.qrisRevenue,
    required this.totalOpeningBalance,
    required this.totalExpenses,
    required this.totalTransactions,
    required this.averageTransactionValue,
    required this.totalItemsSold,
  });

  final int totalRevenue;
  final int cashRevenue;
  final int qrisRevenue;
  final int totalOpeningBalance;
  final int totalExpenses;
  final int totalTransactions;
  final int averageTransactionValue;
  final int totalItemsSold;

  int get netProfit => totalRevenue - totalExpenses;
}

class DashboardCashierStat {
  const DashboardCashierStat({
    required this.cashierName,
    required this.revenue,
    required this.expenses,
  });

  final String cashierName;
  final int revenue;
  final int expenses;
}

class LowStockProduct {
  const LowStockProduct({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.minStockAlert,
  });

  final int productId;
  final String productName;
  final int quantity;
  final int minStockAlert;
}

class DashboardOverview {
  const DashboardOverview({
    required this.today,
    required this.activeCashierSessions,
    required this.lowStockProducts,
    required this.cashierStats,
  });

  final TodaySummary today;
  final int activeCashierSessions;
  final List<LowStockProduct> lowStockProducts;
  final List<DashboardCashierStat> cashierStats;
}