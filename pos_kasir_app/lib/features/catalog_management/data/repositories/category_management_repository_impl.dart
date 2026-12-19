import '../../domain/entities/managed_category.dart';
import '../../domain/repositories/category_management_repository.dart';
import '../datasources/category_management_remote_datasource.dart';

class CategoryManagementRepositoryImpl implements CategoryManagementRepository {
  CategoryManagementRepositoryImpl(this._remoteDataSource);

  final CategoryManagementRemoteDataSource _remoteDataSource;

  @override
  Future<({List<ManagedCategory> items, int currentPage, int lastPage})> getCategories({
    int page = 1,
    String? search,
  }) async {
    final result = await _remoteDataSource.getCategories(page: page, search: search);
    return (
      items: result.items.map((m) => m.toEntity()).toList(),
      currentPage: result.currentPage,
      lastPage: result.lastPage,
    );
  }

  @override
  Future<ManagedCategory> create(String name) async {
    final model = await _remoteDataSource.create(name);
    return model.toEntity();
  }

  @override
  Future<ManagedCategory> update(int id, String name) async {
    final model = await _remoteDataSource.update(id, name);
    return model.toEntity();
  }

  @override
  Future<void> delete(int id) => _remoteDataSource.delete(id);
}
