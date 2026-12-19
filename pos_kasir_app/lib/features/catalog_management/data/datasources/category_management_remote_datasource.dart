import '../../../../core/network/dio_client.dart';
import '../models/managed_category_model.dart';

class CategoryManagementRemoteDataSource {
  CategoryManagementRemoteDataSource(this._client);

  final DioClient _client;

  Future<({List<ManagedCategoryModel> items, int currentPage, int lastPage})> getCategories({
    int page = 1,
    String? search,
  }) async {
    final response = await _client.get('/categories', queryParameters: {
      'page': page,
      if (search != null && search.isNotEmpty) 'search': search,
    });

    final items = (response['data'] as List)
        .map((json) => ManagedCategoryModel.fromJson(json as Map<String, dynamic>))
        .toList();
    final meta = response['meta'] as Map<String, dynamic>;

    return (items: items, currentPage: meta['current_page'] as int, lastPage: meta['last_page'] as int);
  }

  Future<ManagedCategoryModel> create(String name) async {
    final response = await _client.post('/categories', data: {'name': name});
    return ManagedCategoryModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<ManagedCategoryModel> update(int id, String name) async {
    final response = await _client.put('/categories/$id', data: {'name': name});
    return ManagedCategoryModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<void> delete(int id) => _client.delete('/categories/$id');
}
