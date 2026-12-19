import '../entities/category.dart';
import '../entities/product.dart';

abstract class ProductRepository {
  Future<List<Category>> getCategories();

  Future<List<Product>> getProducts({int? categoryId, String? search});
}
