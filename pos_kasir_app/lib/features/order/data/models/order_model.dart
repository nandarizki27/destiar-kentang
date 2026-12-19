import '../../domain/entities/order.dart';

class OrderModel {
  const OrderModel({
    required this.id,
    required this.orderNumber,
    this.queueNumber,
    required this.subtotal,
    required this.discount,
    required this.total,
    required this.paymentMethod,
    required this.status,
    required this.items,
    this.store,
    this.cashier,
    this.paidAmount,
    this.changeAmount,
    this.promotionName,
    this.payment,
    this.createdAt,
    this.paidAt,
  });

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    final itemsJson = json['items'] as List? ?? [];
    final paymentJson = json['payment'] as Map<String, dynamic>?;
    final storeJson = json['store'] as Map<String, dynamic>?;
    final cashierJson = json['cashier'] as Map<String, dynamic>?;

    return OrderModel(
      id: json['id'] as int,
      orderNumber: json['order_number'] as String,
      // Mengambil queue_number langsung dari server tanpa fallback paksa ke angka 1
      queueNumber: (json['queue_number'] as num?)?.toInt(),
      subtotal: (json['subtotal'] as num).toInt(),
      discount: (json['discount'] as num).toInt(),
      total: (json['total'] as num).toInt(),
      paymentMethod: json['payment_method'] as String,
      status: json['status'] as String,
      paidAmount: (json['paid_amount'] as num?)?.toInt(),
      changeAmount: (json['change_amount'] as num?)?.toInt(),
      promotionName: json['promotion_name'] as String?,
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'] as String) : null,
      paidAt: json['paid_at'] != null ? DateTime.tryParse(json['paid_at'] as String) : null,
      store: storeJson != null
          ? StoreInfo(
              name: storeJson['name'] as String? ?? (storeJson['brand_name'] as String? ?? 'VECTRA POS'),
              branchName: storeJson['branch_name'] as String? ?? '',
              address: storeJson['address'] as String? ?? '',
              phone: storeJson['phone'] as String? ?? '',
            )
          : null,
      cashier: cashierJson != null
          ? CashierInfo(
              id: (cashierJson['id'] as num?)?.toInt() ?? 0,
              name: cashierJson['name'] as String? ?? 'Kasir',
              branchName: cashierJson['branch_name'] as String?,
              phone: cashierJson['phone'] as String?,
              address: cashierJson['address'] as String?,
            )
          : null,
      items: itemsJson
          .map((e) => OrderItemEntity(
                productName: e['product_name'] as String,
                price: (e['price'] as num).toInt(),
                quantity: (e['quantity'] as num).toInt(),
                subtotal: (e['subtotal'] as num).toInt(),
              ))
          .toList(),
      payment: paymentJson != null
          ? PaymentInfo(
              status: paymentJson['status'] as String,
              qrUrl: paymentJson['qr_url'] as String?,
              qrString: paymentJson['qr_string'] as String?,
              expiredAt: paymentJson['expired_at'] != null
                  ? DateTime.tryParse(paymentJson['expired_at'] as String)
                  : null,
              paidAt: paymentJson['paid_at'] != null
                  ? DateTime.tryParse(paymentJson['paid_at'] as String)
                  : null,
            )
          : null,
    );
  }

  final int id;
  final String orderNumber;
  final int? queueNumber;
  final int subtotal;
  final int discount;
  final int total;
  final String paymentMethod;
  final String status;
  final int? paidAmount;
  final int? changeAmount;
  final String? promotionName;
  final StoreInfo? store;
  final CashierInfo? cashier;
  final List<OrderItemEntity> items;
  final PaymentInfo? payment;
  final DateTime? createdAt;
  final DateTime? paidAt;

  OrderEntity toEntity() => OrderEntity(
        id: id,
        orderNumber: orderNumber,
        queueNumber: queueNumber,
        subtotal: subtotal,
        discount: discount,
        total: total,
        paymentMethod: paymentMethod,
        status: status,
        paidAmount: paidAmount,
        changeAmount: changeAmount,
        promotionName: promotionName,
        store: store,
        cashier: cashier,
        items: items,
        payment: payment,
        createdAt: createdAt,
        paidAt: paidAt,
      );
}