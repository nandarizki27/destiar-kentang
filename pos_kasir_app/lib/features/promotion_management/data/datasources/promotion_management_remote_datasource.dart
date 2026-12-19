import 'package:intl/intl.dart';
import '../../../../core/network/dio_client.dart';
import '../../domain/repositories/promotion_management_repository.dart';
import '../models/managed_promotion_model.dart';

class PromotionManagementRemoteDataSource {
  PromotionManagementRemoteDataSource(this._client);
  final DioClient _client;
  static final _dateFormat = DateFormat('yyyy-MM-dd');

  Future<({List<ManagedPromotionModel> items, int currentPage, int lastPage})> getPromotions({int page = 1}) async {
    final response = await _client.get('/promotions', queryParameters: {'page': page});
    final items = (response['data'] as List).map((json) => ManagedPromotionModel.fromJson(json as Map<String, dynamic>)).toList();
    final meta = response['meta'] as Map<String, dynamic>;
    return (items: items, currentPage: meta['current_page'] as int, lastPage: meta['last_page'] as int);
  }

  Future<ManagedPromotionModel> create(PromotionInput input) async {
    final response = await _client.post('/promotions', data: _toPayload(input));
    return ManagedPromotionModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<ManagedPromotionModel> update(int id, PromotionInput input) async {
    final response = await _client.put('/promotions/$id', data: _toPayload(input));
    return ManagedPromotionModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<void> delete(int id) => _client.delete('/promotions/$id');

  Map<String, dynamic> _toPayload(PromotionInput input) => {
    'name': input.name,
    'scope': input.scope,
    'type': input.type,
    'value': input.value,
    'start_date': _dateFormat.format(input.startDate),
    'end_date': _dateFormat.format(input.endDate),
    'is_active': input.isActive,
    // Selalu kirim min_purchase dan max_discount (termasuk saat null)
    // agar saat diedit menjadi kosong, database ikut ter-update menjadi NULL.
    'min_purchase': input.minPurchase,
    'max_discount': input.type == 'percentage' ? input.maxDiscount : null,
    if (input.scope == 'product') 'product_ids': input.productIds,
  };
}