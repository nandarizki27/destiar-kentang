import '../../../../core/network/dio_client.dart';
import '../models/report_models.dart';

class ReportRemoteDataSource {
  const ReportRemoteDataSource(this._client);

  final DioClient _client;

  Future<SalesSummaryModel> getSummary({
    required String dateFrom,
    required String dateTo,
    int? cashierId,
  }) async {
    final response = await _client.get(
      '/reports/summary',
      queryParameters: {
        'date_from': dateFrom,
        'date_to': dateTo,
        if (cashierId != null) 'cashier_id': cashierId,
      },
    );
    return SalesSummaryModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<List<SalesTrendPointModel>> getSalesTrend({
    required String dateFrom,
    required String dateTo,
    int? cashierId,
  }) async {
    final response = await _client.get(
      '/reports/sales-trend',
      queryParameters: {
        'date_from': dateFrom,
        'date_to': dateTo,
        if (cashierId != null) 'cashier_id': cashierId,
      },
    );
    final data = response['data'] as List<dynamic>;
    return data.map((json) => SalesTrendPointModel.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<List<TopProductModel>> getTopProducts({
    required String dateFrom,
    required String dateTo,
    int limit = 10,
    int? cashierId,
  }) async {
    final response = await _client.get(
      '/reports/top-products',
      queryParameters: {
        'date_from': dateFrom,
        'date_to': dateTo,
        'limit': limit,
        if (cashierId != null) 'cashier_id': cashierId,
      },
    );
    final data = response['data'] as List<dynamic>;
    return data.indexed.map((e) => TopProductModel.fromJson(e.$2 as Map<String, dynamic>, rank: e.$1 + 1)).toList();
  }

  Future<List<CashierPerformanceModel>> getByCashier({
    required String dateFrom,
    required String dateTo,
    int? cashierId,
  }) async {
    final response = await _client.get(
      '/reports/by-cashier',
      queryParameters: {
        'date_from': dateFrom,
        'date_to': dateTo,
        if (cashierId != null) 'cashier_id': cashierId,
      },
    );
    final data = response['data'] as List<dynamic>;
    return data.map((json) => CashierPerformanceModel.fromJson(json as Map<String, dynamic>)).toList();
  }
}