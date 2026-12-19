import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/datasources/product_remote_datasource.dart';
import '../../data/repositories/product_repository_impl.dart';
import '../../domain/entities/category.dart';
import '../../domain/entities/product.dart';
import '../../domain/repositories/product_repository.dart';

final Provider<ProductRemoteDataSource> productRemoteDataSourceProvider =
    Provider<ProductRemoteDataSource>((ref) {
  return ProductRemoteDataSource(ref.read(dioClientProvider));
});

final Provider<ProductRepository> productRepositoryProvider = Provider<ProductRepository>((ref) {
  return ProductRepositoryImpl(ref.read(productRemoteDataSourceProvider));
});

final FutureProvider<List<Category>> categoriesProvider = FutureProvider<List<Category>>((ref) {
  return ref.read(productRepositoryProvider).getCategories();
});

/// Filter aktif untuk grid produk - kategori terpilih (null = semua) dan
/// kata kunci pencarian. Widget cukup update provider ini, productsProvider
/// otomatis re-fetch karena watch ke sini.
class ProductFilter {
  const ProductFilter({this.categoryId, this.search});

  final int? categoryId;
  final String? search;

  ProductFilter copyWith({int? categoryId, bool clearCategory = false, String? search}) {
    return ProductFilter(
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      search: search ?? this.search,
    );
  }
}

final StateProvider<ProductFilter> productFilterProvider = StateProvider<ProductFilter>((ref) {
  return const ProductFilter();
});

final FutureProvider<List<Product>> productsProvider = FutureProvider<List<Product>>((ref) {
  final filter = ref.watch(productFilterProvider);
  return ref.read(productRepositoryProvider).getProducts(
        categoryId: filter.categoryId,
        search: filter.search,
      );
});
