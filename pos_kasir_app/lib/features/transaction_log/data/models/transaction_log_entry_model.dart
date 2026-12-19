import '../../domain/entities/transaction_log_entry.dart';

class TransactionLogEntryModel {
  const TransactionLogEntryModel({
    required this.id,
    required this.orderNumber,
    required this.total,
    required this.paymentMethod,
    required this.status,
    required this.createdAt,
    this.cashierName,
    this.refundReason,
    this.refundedAt,
  });

  final int id;
  final String orderNumber;
  final int total;
  final String paymentMethod;
  final String status;
  final DateTime createdAt;
  final String? cashierName;
  final String? refundReason;
  final DateTime? refundedAt;

  factory TransactionLogEntryModel.fromJson(Map<String, dynamic> json) {
    // Tangani cashier baik saat berupa Object Map maupun String
    String? resolvedCashierName;
    final rawCashier = json['cashier'];
    if (rawCashier is Map<String, dynamic>) {
      final name = rawCashier['name'] as String? ?? 'Kasir';
      final branch = rawCashier['branch_name'] as String?;
      resolvedCashierName = (branch != null && branch.isNotEmpty)
          ? '$name ($branch)'
          : name;
    } else if (rawCashier is String) {
      resolvedCashierName = rawCashier;
    }

    return TransactionLogEntryModel(
      id: json['id'] as int,
      orderNumber: json['order_number'] as String,
      total: (json['total'] as num).toInt(),
      paymentMethod: json['payment_method'] as String,
      status: json['status'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      cashierName: resolvedCashierName,
      refundReason: json['refund_reason'] as String?,
      refundedAt: json['refunded_at'] != null ? DateTime.tryParse(json['refunded_at'] as String) : null,
    );
  }

  TransactionLogEntry toEntity() {
    return TransactionLogEntry(
      id: id,
      orderNumber: orderNumber,
      total: total,
      paymentMethod: paymentMethod,
      status: status,
      createdAt: createdAt,
      cashierName: cashierName,
      refundReason: refundReason,
      refundedAt: refundedAt,
    );
  }
}