import '../../domain/entities/report_entities.dart';
import '../../domain/repositories/report_repository.dart';
import '../datasources/report_remote_datasource.dart';
import '../models/report_models.dart';

class ReportRepositoryImpl implements ReportRepository {
  const ReportRepositoryImpl(this._remoteDataSource);

  final ReportRemoteDataSource _remoteDataSource;

  @override
  Future<SalesSummary> getSummary({
    required String dateFrom,
    required String dateTo,
    int? cashierId,
  }) async {
    final model = await _remoteDataSource.getSummary(
      dateFrom: dateFrom,
      dateTo: dateTo,
      cashierId: cashierId,
    );
    return model.toEntity();
  }

  @override
  Future<List<SalesTrendPoint>> getSalesTrend({
    required String dateFrom,
    required String dateTo,
    int? cashierId,
  }) async {
    final models = await _remoteDataSource.getSalesTrend(
      dateFrom: dateFrom,
      dateTo: dateTo,
      cashierId: cashierId,
    );
    return models.map((m) => m.toEntity()).toList();
  }

  @override
  Future<List<TopProduct>> getTopProducts({
    required String dateFrom,
    required String dateTo,
    int limit = 10,
    int? cashierId,
  }) async {
    final models = await _remoteDataSource.getTopProducts(
      dateFrom: dateFrom,
      dateTo: dateTo,
      limit: limit,
      cashierId: cashierId,
    );
    return models.map((m) => m.toEntity()).toList();
  }

  @override
  Future<List<CashierPerformance>> getByCashier({
    required String dateFrom,
    required String dateTo,
    int? cashierId,
  }) async {
    final models = await _remoteDataSource.getByCashier(
      dateFrom: dateFrom,
      dateTo: dateTo,
      cashierId: cashierId,
    );
    return models.map((m) => m.toEntity()).toList();
  }
}