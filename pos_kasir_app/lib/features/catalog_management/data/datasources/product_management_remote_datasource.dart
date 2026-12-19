import 'package:dio/dio.dart';

import '../../../../core/network/dio_client.dart';
import '../../domain/entities/managed_product.dart';
import '../models/managed_product_model.dart';

class ProductManagementRemoteDataSource {
  ProductManagementRemoteDataSource(this._client);

  final DioClient _client;

  Future<({List<ManagedProductModel> items, int currentPage, int lastPage})> getProducts({
    int page = 1,
    String? search,
    int? categoryId,
  }) async {
    final response = await _client.get('/products', queryParameters: {
      'page': page,
      if (search != null && search.isNotEmpty) 'search': search,
      if (categoryId != null) 'category_id': categoryId,
    });

    final items = (response['data'] as List)
        .map((json) => ManagedProductModel.fromJson(json as Map<String, dynamic>))
        .toList();
    final meta = response['meta'] as Map<String, dynamic>;

    return (items: items, currentPage: meta['current_page'] as int, lastPage: meta['last_page'] as int);
  }

  Future<ManagedProductModel> create(ManagedProductInput input) async {
    final formData = await _buildFormData(input);
    if (input.initialStock != null) {
      formData.fields.add(MapEntry('initial_stock', input.initialStock.toString()));
    }
    final response = await _client.postMultipart('/products', formData);
    return ManagedProductModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<ManagedProductModel> update(int id, ManagedProductInput input) async {
    final formData = await _buildFormData(input);
    formData.fields.add(const MapEntry('_method', 'PUT'));

    final response = await _client.postMultipart('/products/$id', formData);
    return ManagedProductModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<void> delete(int id) => _client.delete('/products/$id');

  Future<void> adjustStock(int productId, int newQuantity) async {
    await _client.post('/products/$productId/stock/adjust', data: {
      'type': 'adjustment',
      'quantity': newQuantity,
      'note': 'Penyesuaian stok manual via Dashboard',
    });
  }

  Future<FormData> _buildFormData(ManagedProductInput input) async {
    final formData = FormData.fromMap({
      'name': input.name,
      'category_id': input.categoryId,
      'price': input.price,
      'is_active': input.isActive ? '1' : '0',
      if (input.costPrice != null) 'cost_price': input.costPrice,
      if (input.sku != null && input.sku!.isNotEmpty) 'sku': input.sku,
    });

    if (input.imageBytes != null && input.imageFileName != null) {
      formData.files.add(MapEntry(
        'image',
        MultipartFile.fromBytes(input.imageBytes!, filename: input.imageFileName),
      ));
    }

    return formData;
  }
}
