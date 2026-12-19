class StoreInfo {
  const StoreInfo({
    required this.name,
    required this.branchName,
    required this.address,
    required this.phone,
  });

  final String name;
  final String branchName;
  final String address;
  final String phone;

  // Alias agar kompatibel baik memanggil .name maupun .brandName
  String get brandName => name;
}

class CashierInfo {
  const CashierInfo({
    required this.id,
    required this.name,
    this.branchName,
    this.phone,
    this.address,
  });

  final int id;
  final String name;
  final String? branchName;
  final String? phone;
  final String? address;
}

class OrderItemEntity {
  const OrderItemEntity({
    required this.productName,
    required this.price,
    required this.quantity,
    required this.subtotal,
  });

  final String productName;
  final int price;
  final int quantity;
  final int subtotal;
}

class PaymentInfo {
  const PaymentInfo({
    required this.status,
    this.qrUrl,
    this.qrString,
    this.expiredAt,
    this.paidAt,
  });

  final String status;
  final String? qrUrl;
  final String? qrString;
  final DateTime? expiredAt;
  final DateTime? paidAt;
}

class OrderEntity {
  const OrderEntity({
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

  final int id;
  final String orderNumber;
  final int? queueNumber; // Nullable agar tidak dipaksa menjadi 1 sebelum lunas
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
  final DateTime? paidAt; // Waktu pembayaran resmi pelanggan

  bool get isPaid => status == 'paid';
  bool get isPending => status == 'pending';
  bool get isCash => paymentMethod == 'cash';
}