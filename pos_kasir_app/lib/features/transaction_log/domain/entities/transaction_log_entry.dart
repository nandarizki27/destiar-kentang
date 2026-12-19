class TransactionLogEntry {
  const TransactionLogEntry({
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

  /// Alasan refund (gabungan dropdown + catatan tambahan dari dialog
  /// konfirmasi) - null kalau order belum pernah direfund, atau kalau
  /// refund terjadi lewat webhook Midtrans (bukan tombol di app, jadi tidak
  /// ada alasan yang diinput).
  final String? refundReason;
  final DateTime? refundedAt;

  bool get isCash => paymentMethod == 'cash';
  bool get isPaid => status == 'paid';
  bool get isRefunded => status == 'refunded';

  /// Refund berlaku untuk order QRIS maupun tunai, selama statusnya masih
  /// "paid" - dipakai layar untuk menentukan kapan tombol Refund ditampilkan.
  bool get isRefundable => isPaid;
}