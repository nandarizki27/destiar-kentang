import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/datasources/category_management_remote_datasource.dart';
import '../../data/repositories/category_management_repository_impl.dart';
import '../../domain/entities/managed_category.dart';
import '../../domain/repositories/category_management_repository.dart';

final Provider<CategoryManagementRepository> categoryManagementRepositoryProvider =
    Provider<CategoryManagementRepository>((ref) {
  return CategoryManagementRepositoryImpl(CategoryManagementRemoteDataSource(ref.read(dioClientProvider)));
});

class CategoryManagementState {
  const CategoryManagementState({
    this.items = const [],
    this.currentPage = 1,
    this.lastPage = 1,
    this.isLoading = false,
    this.errorMessage,
    this.search,
  });

  final List<ManagedCategory> items;
  final int currentPage;
  final int lastPage;
  final bool isLoading;
  final String? errorMessage;
  final String? search;

  CategoryManagementState copyWith({
    List<ManagedCategory>? items,
    int? currentPage,
    int? lastPage,
    bool? isLoading,
    String? errorMessage,
    String? search,
  }) {
    return CategoryManagementState(
      items: items ?? this.items,
      currentPage: currentPage ?? this.currentPage,
      lastPage: lastPage ?? this.lastPage,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      search: search ?? this.search,
    );
  }
}

class CategoryManagementNotifier extends StateNotifier<CategoryManagementState> {
  CategoryManagementNotifier(this._repository) : super(const CategoryManagementState()) {
    load();
  }

  final CategoryManagementRepository _repository;

  Future<void> load({int page = 1}) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final result = await _repository.getCategories(page: page, search: state.search);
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

  /// Return null kalau sukses, atau pesan error kalau gagal - dipakai form
  /// modal untuk tahu harus tampilkan error di field mana tanpa exception
  /// menyebar sampai ke UI layer secara implisit.
  Future<String?> create(String name) async {
    try {
      await _repository.create(name);
      await load(page: 1);
      return null;
    } on ApiException catch (e) {
      return e.firstErrorFor('name') ?? e.message;
    }
  }

  Future<String?> update(int id, String name) async {
    try {
      await _repository.update(id, name);
      await load(page: state.currentPage);
      return null;
    } on ApiException catch (e) {
      return e.firstErrorFor('name') ?? e.message;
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
}

final StateNotifierProvider<CategoryManagementNotifier, CategoryManagementState> categoryManagementProvider =
    StateNotifierProvider<CategoryManagementNotifier, CategoryManagementState>((ref) {
  return CategoryManagementNotifier(ref.read(categoryManagementRepositoryProvider));
});
