import '../entities/managed_category.dart';

abstract class CategoryManagementRepository {
  Future<({List<ManagedCategory> items, int currentPage, int lastPage})> getCategories({
    int page = 1,
    String? search,
  });

  Future<ManagedCategory> create(String name);

  Future<ManagedCategory> update(int id, String name);

  Future<void> delete(int id);
}
