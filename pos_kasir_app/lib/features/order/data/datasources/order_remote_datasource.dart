import '../../../../core/network/dio_client.dart';
import '../../domain/entities/order.dart';
import '../models/order_model.dart';
import '../models/promotion_option_model.dart';

class OrderRemoteDataSource {
  OrderRemoteDataSource(this._client);

  final DioClient _client;

  Future<List<PromotionOptionModel>> getActivePromotions() async {
    final response = await _client.get('/promotions/active');
    final data = response['data'] as List;
    return data.map((json) => PromotionOptionModel.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<OrderModel> checkout({
    required List<({int productId, int quantity})> items,
    required String paymentMethod,
    int? paidAmount,
    int? promotionId,
  }) async {
    final response = await _client.post('/orders', data: {
      'items': items.map((i) => {'product_id': i.productId, 'quantity': i.quantity}).toList(),
      'payment_method': paymentMethod,
      if (paidAmount != null) 'paid_amount': paidAmount,
      if (promotionId != null) 'promotion_id': promotionId,
    });

    return OrderModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<OrderModel> getOrderDetail(int orderId) async {
    final response = await _client.get('/orders/$orderId');
    return OrderModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<List<OrderModel>> getOrders({
    String? dateFrom,
    String? dateTo,
    bool sessionOnly = false,
  }) async {
    final response = await _client.get('/orders', queryParameters: {
      'per_page': 50,
      if (dateFrom != null) 'date_from': dateFrom,
      if (dateTo != null) 'date_to': dateTo,
      if (sessionOnly) 'session_only': true,
    });

    final data = response['data'] as List;
    return data.map((json) => OrderModel.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<Map<String, dynamic>> getPaymentStatus(int orderId) async {
    final response = await _client.get('/orders/$orderId/payment/status');
    return response['data'] as Map<String, dynamic>;
  }

  /// Mengecek daftar order_id dari transaksi WhatsApp yang baru saja lunas
  Future<List<int>> getPaidWhatsAppOrderIds() async {
    final response = await _client.get('/orders/whatsapp-paid-notifications');
    final data = response['data'] as Map<String, dynamic>?;
    final rawList = data?['order_ids'] as List? ?? const [];
    return rawList.map((e) => (e as num).toInt()).toList();
  }

  Future<OrderModel> cancelOrder(int orderId) async {
    final response = await _client.post('/orders/$orderId/cancel');
    return OrderModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<OrderModel> refund(int orderId, {String? reason}) async {
    final response = await _client.post('/orders/$orderId/refund', data: {
      if (reason != null && reason.isNotEmpty) 'reason': reason,
    });

    return OrderModel.fromJson(response['data'] as Map<String, dynamic>);
  }
}