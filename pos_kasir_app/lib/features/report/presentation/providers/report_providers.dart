import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/network/api_exception.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/datasources/report_remote_datasource.dart';
import '../../data/repositories/report_repository_impl.dart';
import '../../domain/entities/report_entities.dart';
import '../../domain/repositories/report_repository.dart';

final Provider<ReportRepository> reportRepositoryProvider = Provider<ReportRepository>((ref) {
  return ReportRepositoryImpl(ReportRemoteDataSource(ref.read(dioClientProvider)));
});

enum DatePreset { today, last7Days, last30Days, custom }

// Provider mandiri untuk menampung pilihan filter kasir
final StateProvider<int?> reportCashierFilterProvider = StateProvider<int?>((ref) => null);

class ReportState {
  const ReportState({
    this.data,
    this.isLoading = false,
    this.errorMessage,
    this.preset = DatePreset.today,
    this.selectedCashierId,
    DateTime? dateFrom,
    DateTime? dateTo,
  })  : dateFrom = dateFrom,
        dateTo = dateTo;

  final ReportData? data;
  final bool isLoading;
  final String? errorMessage;
  final DatePreset preset;
  final int? selectedCashierId;
  final DateTime? dateFrom;
  final DateTime? dateTo;

  ReportState copyWith({
    ReportData? data,
    bool? isLoading,
    String? errorMessage,
    DatePreset? preset,
    int? selectedCashierId,
    bool clearCashier = false,
    DateTime? dateFrom,
    DateTime? dateTo,
    bool clearData = false,
    bool clearError = false,
  }) {
    return ReportState(
      data: clearData ? null : (data ?? this.data),
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      preset: preset ?? this.preset,
      selectedCashierId: clearCashier ? null : (selectedCashierId ?? this.selectedCashierId),
      dateFrom: dateFrom ?? this.dateFrom,
      dateTo: dateTo ?? this.dateTo,
    );
  }
}

class ReportNotifier extends StateNotifier<ReportState> {
  ReportNotifier(this._repository) : super(const ReportState()) {
    applyPreset(DatePreset.today);
  }

  final ReportRepository _repository;
  static final _fmt = DateFormat('yyyy-MM-dd');

  static (DateTime, DateTime) _presetRange(DatePreset preset) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (preset) {
      DatePreset.today => (today, today),
      DatePreset.last7Days => (today.subtract(const Duration(days: 6)), today),
      DatePreset.last30Days => (today.subtract(const Duration(days: 29)), today),
      DatePreset.custom => (today, today),
    };
  }

  Future<void> applyPreset(DatePreset preset) async {
    final (from, to) = _presetRange(preset);
    state = state.copyWith(preset: preset, dateFrom: from, dateTo: to);
    await _fetch(from, to, state.selectedCashierId);
  }

  Future<void> applyCustomRange(DateTime from, DateTime to) async {
    state = state.copyWith(preset: DatePreset.custom, dateFrom: from, dateTo: to);
    await _fetch(from, to, state.selectedCashierId);
  }

  Future<void> filterByCashier(int? cashierId) async {
    state = state.copyWith(
      selectedCashierId: cashierId,
      clearCashier: cashierId == null,
    );
    final from = state.dateFrom ?? DateTime.now();
    final to = state.dateTo ?? DateTime.now();
    await _fetch(from, to, cashierId);
  }

  Future<void> refresh() async {
    final from = state.dateFrom ?? DateTime.now();
    final to = state.dateTo ?? DateTime.now();
    await _fetch(from, to, state.selectedCashierId);
  }

  Future<void> _fetch(DateTime from, DateTime to, int? cashierId) async {
    state = state.copyWith(isLoading: true, clearError: true);

    final fromStr = _fmt.format(from);
    final toStr = _fmt.format(to);

    try {
      final results = await Future.wait([
        _repository.getSummary(dateFrom: fromStr, dateTo: toStr, cashierId: cashierId),
        _repository.getSalesTrend(dateFrom: fromStr, dateTo: toStr, cashierId: cashierId),
        _repository.getTopProducts(dateFrom: fromStr, dateTo: toStr, cashierId: cashierId),
        _repository.getByCashier(dateFrom: fromStr, dateTo: toStr, cashierId: cashierId),
      ]);

      state = state.copyWith(
        isLoading: false,
        data: ReportData(
          summary: results[0] as SalesSummary,
          trend: results[1] as List<SalesTrendPoint>,
          topProducts: results[2] as List<TopProduct>,
          byCashier: results[3] as List<CashierPerformance>,
          dateFrom: from,
          dateTo: to,
        ),
      );
    } on ApiException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
    }
  }
}

final StateNotifierProvider<ReportNotifier, ReportState> reportProvider =
    StateNotifierProvider<ReportNotifier, ReportState>((ref) {
  return ReportNotifier(ref.read(reportRepositoryProvider));
});