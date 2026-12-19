import '../../domain/entities/order.dart';
import '../../domain/entities/promotion_option.dart';
import '../../domain/repositories/order_repository.dart';
import '../datasources/order_remote_datasource.dart';

class OrderRepositoryImpl implements OrderRepository {
  OrderRepositoryImpl(this._remoteDataSource);

  final OrderRemoteDataSource _remoteDataSource;

  @override
  Future<List<PromotionOption>> getActivePromotions() async {
    final models = await _remoteDataSource.getActivePromotions();
    return models.map((m) => m.toEntity()).toList();
  }

  @override
  Future<OrderEntity> checkout({
    required List<({int productId, int quantity})> items,
    required String paymentMethod,
    int? paidAmount,
    int? promotionId,
  }) async {
    final model = await _remoteDataSource.checkout(
      items: items,
      paymentMethod: paymentMethod,
      paidAmount: paidAmount,
      promotionId: promotionId,
    );
    return model.toEntity();
  }

  @override
  Future<OrderEntity> getOrderDetail(int orderId) async {
    final model = await _remoteDataSource.getOrderDetail(orderId);
    return model.toEntity();
  }

  @override
  Future<List<OrderEntity>> getOrders({
    String? dateFrom,
    String? dateTo,
    bool sessionOnly = false,
  }) async {
    final models = await _remoteDataSource.getOrders(
      dateFrom: dateFrom,
      dateTo: dateTo,
      sessionOnly: sessionOnly,
    );
    return models.map((m) => m.toEntity()).toList();
  }

  @override
  Future<({String orderStatus, PaymentInfo? payment})> getPaymentStatus(int orderId) async {
    final data = await _remoteDataSource.getPaymentStatus(orderId);
    final paymentJson = data['payment'] as Map<String, dynamic>?;

    return (
      orderStatus: data['order_status'] as String,
      payment: paymentJson != null
          ? PaymentInfo(
              status: paymentJson['status'] as String,
              qrUrl: paymentJson['qr_url'] as String?,
              qrString: paymentJson['qr_string'] as String?,
              expiredAt:
                  paymentJson['expired_at'] != null ? DateTime.tryParse(paymentJson['expired_at'] as String) : null,
            )
          : null,
    );
  }

  @override
  Future<OrderEntity> cancelOrder(int orderId) async {
    final model = await _remoteDataSource.cancelOrder(orderId);
    return model.toEntity();
  }

  @override
  Future<OrderEntity> refund(int orderId, {String? reason}) async {
    final model = await _remoteDataSource.refund(orderId, reason: reason);
    return model.toEntity();
  }
}