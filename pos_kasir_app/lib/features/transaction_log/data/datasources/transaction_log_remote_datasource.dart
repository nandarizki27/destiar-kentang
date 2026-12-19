import '../../../../core/network/dio_client.dart';
import '../../domain/entities/cashier_option.dart';
import '../models/transaction_log_entry_model.dart';

class TransactionLogRemoteDataSource {
  TransactionLogRemoteDataSource(this._client);

  final DioClient _client;

  Future<({List<TransactionLogEntryModel> items, int currentPage, int lastPage})> getTransactions({
    int page = 1,
    int perPage = 10,
    String? search,
    String? dateFrom,
    String? dateTo,
    String? paymentMethod,
    String? status,
    int? cashierId,
  }) async {
    final response = await _client.get('/transaction-log', queryParameters: {
      'page': page,
      'per_page': 10,
      if (search != null && search.isNotEmpty) 'search': search,
      if (dateFrom != null) 'date_from': dateFrom,
      if (dateTo != null) 'date_to': dateTo,
      if (paymentMethod != null) 'payment_method': paymentMethod,
      if (status != null) 'status': status,
      if (cashierId != null) 'cashier_id': cashierId,
    });

    final data = response['data'] as List;
    final meta = response['meta'] as Map<String, dynamic>;

    return (
      items: data.map((json) => TransactionLogEntryModel.fromJson(json as Map<String, dynamic>)).toList(),
      currentPage: meta['current_page'] as int,
      lastPage: meta['last_page'] as int,
    );
  }

  Future<void> refund(int orderId, String? reason) async {
    await _client.post('/transaction-log/$orderId/refund', data: {
      if (reason != null && reason.isNotEmpty) 'reason': reason,
    });
  }

  Future<List<CashierOption>> getCashiers() async {
    final response = await _client.get('/transaction-log/cashiers');
    final data = response['data'] as List;

    return data
        .map((json) => CashierOption(
              id: (json as Map<String, dynamic>)['id'] as int,
              name: json['name'] as String,
            ))
        .toList();
  }
}