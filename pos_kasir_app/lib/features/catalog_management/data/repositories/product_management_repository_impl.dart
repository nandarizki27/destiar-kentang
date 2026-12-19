import '../../domain/entities/managed_product.dart';
import '../../domain/repositories/product_management_repository.dart';
import '../datasources/product_management_remote_datasource.dart';

class ProductManagementRepositoryImpl implements ProductManagementRepository {
  ProductManagementRepositoryImpl(this._remoteDataSource);

  final ProductManagementRemoteDataSource _remoteDataSource;

  @override
  Future<({List<ManagedProduct> items, int currentPage, int lastPage})> getProducts({
    int page = 1,
    String? search,
    int? categoryId,
  }) async {
    final result = await _remoteDataSource.getProducts(page: page, search: search, categoryId: categoryId);
    return (
      items: result.items.map((m) => m.toEntity()).toList(),
      currentPage: result.currentPage,
      lastPage: result.lastPage,
    );
  }

  @override
  Future<ManagedProduct> create(ManagedProductInput input) async {
    final model = await _remoteDataSource.create(input);
    return model.toEntity();
  }

  @override
  Future<ManagedProduct> update(int id, ManagedProductInput input) async {
    final model = await _remoteDataSource.update(id, input);
    return model.toEntity();
  }

  @override
  Future<void> delete(int id) => _remoteDataSource.delete(id);

  @override
  Future<void> adjustStock(int productId, int newQuantity) => _remoteDataSource.adjustStock(productId, newQuantity);
}
