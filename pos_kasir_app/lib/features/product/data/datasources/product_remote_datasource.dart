import '../../../../core/network/dio_client.dart';
import '../models/category_model.dart';
import '../models/product_model.dart';

class ProductRemoteDataSource {
  ProductRemoteDataSource(this._client);

  final DioClient _client;

  Future<List<CategoryModel>> getCategories() async {
    final response = await _client.get('/categories', queryParameters: {
      'per_page': 100, // katalog UMKM biasanya masih kecil, 1 halaman cukup
    });

    final data = response['data'] as List;
    return data.map((json) => CategoryModel.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<List<ProductModel>> getProducts({int? categoryId, String? search}) async {
    final response = await _client.get('/products', queryParameters: {
      'per_page': 100,
      if (categoryId != null) 'category_id': categoryId,
      if (search != null && search.isNotEmpty) 'search': search,
    });

    final data = response['data'] as List;
    return data.map((json) => ProductModel.fromJson(json as Map<String, dynamic>)).toList();
  }
}
