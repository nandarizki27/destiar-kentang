import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_exception.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/datasources/promotion_management_remote_datasource.dart';
import '../../data/repositories/promotion_management_repository_impl.dart';
import '../../domain/entities/managed_promotion.dart';
import '../../domain/repositories/promotion_management_repository.dart';

final Provider<PromotionManagementRepository> promotionManagementRepositoryProvider =
    Provider<PromotionManagementRepository>((ref) => PromotionManagementRepositoryImpl(
          PromotionManagementRemoteDataSource(ref.read(dioClientProvider))));

class PromotionManagementState {
  const PromotionManagementState({this.items = const [], this.currentPage = 1, this.lastPage = 1, this.isLoading = false, this.errorMessage});
  final List<ManagedPromotion> items;
  final int currentPage;
  final int lastPage;
  final bool isLoading;
  final String? errorMessage;

  PromotionManagementState copyWith({List<ManagedPromotion>? items, int? currentPage, int? lastPage, bool? isLoading, String? errorMessage}) =>
      PromotionManagementState(items: items ?? this.items, currentPage: currentPage ?? this.currentPage, lastPage: lastPage ?? this.lastPage, isLoading: isLoading ?? this.isLoading, errorMessage: errorMessage);
}

class PromotionManagementNotifier extends StateNotifier<PromotionManagementState> {
  PromotionManagementNotifier(this._repository) : super(const PromotionManagementState()) { load(); }
  final PromotionManagementRepository _repository;

  Future<void> load({int page = 1}) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final result = await _repository.getPromotions(page: page);
      state = state.copyWith(items: result.items, currentPage: result.currentPage, lastPage: result.lastPage, isLoading: false);
    } on ApiException catch (e) { state = state.copyWith(isLoading: false, errorMessage: e.message); }
  }

  Future<Map<String, String>?> create(PromotionInput input) async {
    try { await _repository.create(input); await load(page: 1); return null; }
    on ApiException catch (e) { return _extractErrors(e); }
  }

  Future<Map<String, String>?> update(int id, PromotionInput input) async {
    try { await _repository.update(id, input); await load(page: state.currentPage); return null; }
    on ApiException catch (e) { return _extractErrors(e); }
  }

  Future<String?> delete(int id) async {
    try { await _repository.delete(id); await load(page: state.currentPage); return null; }
    on ApiException catch (e) { return e.message; }
  }

  Map<String, String> _extractErrors(ApiException e) {
    if (e.validationErrors == null || e.validationErrors!.isEmpty) return {'_general': e.message};
    return e.validationErrors!.map((key, messages) => MapEntry(key, messages.first));
  }
}

final StateNotifierProvider<PromotionManagementNotifier, PromotionManagementState> promotionManagementProvider =
    StateNotifierProvider<PromotionManagementNotifier, PromotionManagementState>(
        (ref) => PromotionManagementNotifier(ref.read(promotionManagementRepositoryProvider)));
