import '../../domain/entities/dashboard_overview.dart';

class DashboardOverviewModel {
  const DashboardOverviewModel({
    required this.today,
    required this.activeCashierSessions,
    required this.lowStockProducts,
    required this.cashierStats,
  });

  factory DashboardOverviewModel.fromJson(Map<String, dynamic> json) {
    final today = json['today'] as Map<String, dynamic>? ?? {};
    final lowStockJson = json['low_stock_products'] as List? ?? [];
    final cashierJson = json['cashier_performance'] as List? ?? [];

    return DashboardOverviewModel(
      today: TodaySummary(
        totalRevenue: (today['total_revenue'] as num?)?.toInt() ?? 0,
        cashRevenue: (today['cash_revenue'] as num?)?.toInt() ?? 0,
        qrisRevenue: (today['qris_revenue'] as num?)?.toInt() ?? 0,
        totalOpeningBalance: (today['total_opening_balance'] as num?)?.toInt() ?? 0,
        totalExpenses: (today['total_expenses'] as num?)?.toInt() ?? 0,
        totalTransactions: (today['total_transactions'] as num?)?.toInt() ?? 0,
        averageTransactionValue: (today['average_transaction_value'] as num?)?.toInt() ?? 0,
        totalItemsSold: (today['total_items_sold'] as num?)?.toInt() ?? 0,
      ),
      activeCashierSessions: (json['active_cashier_sessions'] as num?)?.toInt() ?? 0,
      lowStockProducts: lowStockJson
          .map((e) => LowStockProduct(
                productId: (e['product_id'] as num?)?.toInt() ?? 0,
                productName: e['product_name'] as String? ?? 'Produk',
                quantity: (e['quantity'] as num?)?.toInt() ?? 0,
                minStockAlert: (e['min_stock_alert'] as num?)?.toInt() ?? 0,
              ))
          .toList(),
      cashierStats: cashierJson
          .map((e) => DashboardCashierStat(
                cashierName: e['cashier_name'] as String? ?? 'Kasir',
                revenue: (e['total_revenue'] as num?)?.toInt() ?? 0,
                expenses: (e['expenses'] as num?)?.toInt() ?? 0,
              ))
          .toList(),
    );
  }

  final TodaySummary today;
  final int activeCashierSessions;
  final List<LowStockProduct> lowStockProducts;
  final List<DashboardCashierStat> cashierStats;

  DashboardOverview toEntity() => DashboardOverview(
        today: today,
        activeCashierSessions: activeCashierSessions,
        lowStockProducts: lowStockProducts,
        cashierStats: cashierStats,
      );
}