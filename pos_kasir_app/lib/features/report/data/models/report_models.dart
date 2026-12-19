import '../../domain/entities/report_entities.dart';

class SalesSummaryModel {
  const SalesSummaryModel({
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

  factory SalesSummaryModel.fromJson(Map<String, dynamic> json) {
    return SalesSummaryModel(
      totalRevenue: (json['total_revenue'] as num?)?.toInt() ?? 0,
      totalTransactions: (json['total_transactions'] as num?)?.toInt() ?? 0,
      averageTransactionValue: (json['average_transaction_value'] as num?)?.toInt() ?? 0,
      totalItemsSold: (json['total_items_sold'] as num?)?.toInt() ?? 0,
      totalOpeningBalance: (json['total_opening_balance'] as num?)?.toInt() ?? 0,
      totalExpenses: (json['total_expenses'] as num?)?.toInt() ?? 0,
    );
  }

  SalesSummary toEntity() {
    return SalesSummary(
      totalRevenue: totalRevenue,
      totalTransactions: totalTransactions,
      averageTransactionValue: averageTransactionValue,
      totalItemsSold: totalItemsSold,
      totalOpeningBalance: totalOpeningBalance,
      totalExpenses: totalExpenses,
    );
  }
}

class SalesTrendPointModel {
  const SalesTrendPointModel({
    required this.date,
    required this.totalRevenue,
    required this.totalTransactions,
  });

  final DateTime date;
  final int totalRevenue;
  final int totalTransactions;

  factory SalesTrendPointModel.fromJson(Map<String, dynamic> json) {
    return SalesTrendPointModel(
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      totalRevenue: ((json['total_revenue'] ?? json['revenue']) as num?)?.toInt() ?? 0,
      totalTransactions: (json['total_transactions'] as num?)?.toInt() ?? 0,
    );
  }

  SalesTrendPoint toEntity() {
    return SalesTrendPoint(
      date: date,
      totalRevenue: totalRevenue,
      totalTransactions: totalTransactions,
    );
  }
}

class TopProductModel {
  const TopProductModel({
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

  factory TopProductModel.fromJson(Map<String, dynamic> json, {int rank = 1}) {
    final qty = json['total_quantity'] ?? json['quantity_sold'] ?? json['quantity'] ?? 0;
    final rev = json['total_revenue'] ?? json['revenue'] ?? 0;
    final name = json['product_name'] ?? json['name'] ?? 'Produk';
    final id = json['product_id'] ?? json['id'] ?? 0;

    return TopProductModel(
      productId: (id as num).toInt(),
      productName: name as String,
      totalQuantity: (qty as num).toInt(),
      totalRevenue: (rev as num).toInt(),
      rank: (json['rank'] as num?)?.toInt() ?? rank,
    );
  }

  TopProduct toEntity() {
    return TopProduct(
      productId: productId,
      productName: productName,
      totalQuantity: totalQuantity,
      totalRevenue: totalRevenue,
      rank: rank,
    );
  }
}

class CashierPerformanceModel {
  const CashierPerformanceModel({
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

  factory CashierPerformanceModel.fromJson(Map<String, dynamic> json) {
    final rawExpenses = json['expense_items'] as List<dynamic>? ?? [];
    final expensesList = rawExpenses.map((e) {
      final map = e as Map<String, dynamic>;
      return ExpenseItemDetail(
        title: map['title'] as String? ?? 'Pengeluaran',
        amount: (map['amount'] as num?)?.toInt() ?? 0,
      );
    }).toList();

    final rawTopProducts = json['cashier_top_products'] as List<dynamic>? ?? [];
    final topProductsList = rawTopProducts.indexed.map((entry) {
      final map = entry.$2 as Map<String, dynamic>;
      return TopProduct(
        productId: (map['product_id'] as num?)?.toInt() ?? 0,
        productName: map['product_name'] as String? ?? 'Produk',
        totalQuantity: ((map['total_quantity'] ?? map['quantity_sold']) as num?)?.toInt() ?? 0,
        totalRevenue: ((map['total_revenue'] ?? map['revenue']) as num?)?.toInt() ?? 0,
        rank: (map['rank'] as num?)?.toInt() ?? (entry.$1 + 1),
      );
    }).toList();

    return CashierPerformanceModel(
      cashierId: json['cashier_id'] as int? ?? 0,
      cashierName: json['cashier_name'] as String? ?? 'Kasir',
      branchName: json['branch_name'] as String?,
      sessionId: json['session_id'] as int? ?? 0,
      totalTransactions: (json['total_transactions'] as num?)?.toInt() ?? 0,
      totalRevenue: (json['total_revenue'] as num?)?.toInt() ?? 0,
      shiftName: json['shift_name'] as String? ?? 'Pagi',
      openingBalance: (json['opening_balance'] as num?)?.toInt() ?? 0,
      expenses: (json['expenses'] as num?)?.toInt() ?? 0,
      cashSales: (json['cash_sales'] as num?)?.toInt() ?? 0,
      qrisSales: (json['qris_sales'] as num?)?.toInt() ?? 0,
      finalCashBalance: (json['final_cash_balance'] as num?)?.toInt() ?? 0,
      note: json['note'] as String?, // <-- Membaca key 'note' dari respons API
      expenseItems: expensesList,
      cashierTopProducts: topProductsList,
    );
  }

  CashierPerformance toEntity() {
    return CashierPerformance(
      cashierId: cashierId,
      cashierName: cashierName,
      branchName: branchName,
      sessionId: sessionId,
      shiftName: shiftName,
      openingBalance: openingBalance,
      cashSales: cashSales,
      qrisSales: qrisSales,
      totalRevenue: totalRevenue,
      expenses: expenses,
      totalTransactions: totalTransactions,
      finalCashBalance: finalCashBalance,
      note: note, 
      expenseItems: expenseItems,
      cashierTopProducts: cashierTopProducts,
    );
  }
}