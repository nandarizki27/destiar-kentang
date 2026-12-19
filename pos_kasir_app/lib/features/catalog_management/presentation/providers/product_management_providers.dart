import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/datasources/product_management_remote_datasource.dart';
import '../../data/repositories/product_management_repository_impl.dart';
import '../../domain/entities/managed_product.dart';
import '../../domain/repositories/product_management_repository.dart';

final Provider<ProductManagementRepository> productManagementRepositoryProvider =
    Provider<ProductManagementRepository>((ref) {
  return ProductManagementRepositoryImpl(ProductManagementRemoteDataSource(ref.read(dioClientProvider)));
});

class ProductManagementState {
  const ProductManagementState({
    this.items = const [],
    this.currentPage = 1,
    this.lastPage = 1,
    this.isLoading = false,
    this.errorMessage,
    this.search,
    this.categoryId,
  });

  final List<ManagedProduct> items;
  final int currentPage;
  final int lastPage;
  final bool isLoading;
  final String? errorMessage;
  final String? search;
  final int? categoryId;

  ProductManagementState copyWith({
    List<ManagedProduct>? items,
    int? currentPage,
    int? lastPage,
    bool? isLoading,
    String? errorMessage,
    String? search,
    int? categoryId,
    bool clearCategory = false,
  }) {
    return ProductManagementState(
      items: items ?? this.items,
      currentPage: currentPage ?? this.currentPage,
      lastPage: lastPage ?? this.lastPage,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      search: search ?? this.search,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
    );
  }
}

class ProductManagementNotifier extends StateNotifier<ProductManagementState> {
  ProductManagementNotifier(this._repository) : super(const ProductManagementState()) {
    load();
  }

  final ProductManagementRepository _repository;

  Future<void> load({int page = 1}) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final result = await _repository.getProducts(page: page, search: state.search, categoryId: state.categoryId);
      state = state.copyWith(
        items: result.items,
        currentPage: result.currentPage,
        lastPage: result.lastPage,
        isLoading: false,
      );
    } on ApiException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
    }
  }

  void setSearch(String value) {
    state = state.copyWith(search: value.isEmpty ? null : value);
    load(page: 1);
  }

  void setCategoryFilter(int? categoryId) {
    state = state.copyWith(categoryId: categoryId, clearCategory: categoryId == null);
    load(page: 1);
  }

  /// Return null kalau sukses, atau Map error per-field kalau gagal validasi.
  Future<Map<String, String>?> create(ManagedProductInput input) async {
    try {
      await _repository.create(input);
      await load(page: 1);
      return null;
    } on ApiException catch (e) {
      return _extractFieldErrors(e);
    }
  }

  Future<Map<String, String>?> update(int id, ManagedProductInput input) async {
    try {
      await _repository.update(id, input);
      await load(page: state.currentPage);
      return null;
    } on ApiException catch (e) {
      return _extractFieldErrors(e);
    }
  }

  Future<String?> delete(int id) async {
    try {
      await _repository.delete(id);
      await load(page: state.currentPage);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  /// Dipanggil terpisah dari update() saat mode edit dan nilai stok berubah.
  Future<String?> adjustStock(int productId, int newQuantity) async {
    try {
      await _repository.adjustStock(productId, newQuantity);
      await load(page: state.currentPage);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Map<String, String> _extractFieldErrors(ApiException e) {
    if (e.validationErrors == null || e.validationErrors!.isEmpty) {
      return {'_general': e.message};
    }
    return e.validationErrors!.map((key, messages) => MapEntry(key, messages.first));
  }
}

final StateNotifierProvider<ProductManagementNotifier, ProductManagementState> productManagementProvider =
    StateNotifierProvider<ProductManagementNotifier, ProductManagementState>((ref) {
  return ProductManagementNotifier(ref.read(productManagementRepositoryProvider));
});
