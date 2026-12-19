import '../entities/report_entities.dart';

abstract class ReportRepository {
  Future<SalesSummary> getSummary({
    required String dateFrom,
    required String dateTo,
    int? cashierId,
  });

  Future<List<SalesTrendPoint>> getSalesTrend({
    required String dateFrom,
    required String dateTo,
    int? cashierId,
  });

  Future<List<TopProduct>> getTopProducts({
    required String dateFrom,
    required String dateTo,
    int limit = 10,
    int? cashierId,
  });

  Future<List<CashierPerformance>> getByCashier({
    required String dateFrom,
    required String dateTo,
    int? cashierId,
  });
}