import '../entities/order.dart';
import '../entities/promotion_option.dart';

abstract class OrderRepository {
  Future<List<PromotionOption>> getActivePromotions();

  Future<OrderEntity> checkout({
    required List<({int productId, int quantity})> items,
    required String paymentMethod,
    int? paidAmount,
    int? promotionId,
  });

  Future<OrderEntity> getOrderDetail(int orderId);

  /// Riwayat transaksi - backend otomatis membatasi hanya transaksi milik
  /// kasir yang login (kecuali role owner), jadi tidak perlu filter
  /// tambahan di sisi client untuk itu.
  Future<List<OrderEntity>> getOrders({
    String? dateFrom,
    String? dateTo,
    bool sessionOnly = false,
  });

  /// Untuk polling status pembayaran QRIS.
  Future<({String orderStatus, PaymentInfo? payment})> getPaymentStatus(int orderId);

  /// Membatalkan pesanan pending (misal transaksi QRIS yang tidak jadi dibayar).
  Future<OrderEntity> cancelOrder(int orderId);

  /// Refund PENUH untuk order QRIS yang sudah "paid" - dipicu owner dari
  /// layar detail transaksi. Backend yang validasi syarat (harus QRIS +
  /// status paid) dan permission (hanya owner) - client cukup panggil ini,
  /// error dari backend akan terlempar sebagai ApiException.
  Future<OrderEntity> refund(int orderId, {String? reason});
}