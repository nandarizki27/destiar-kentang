import '../../domain/entities/cashier_session.dart';

class CashierSessionModel {
  const CashierSessionModel({
    required this.id,
    required this.openingBalance,
    required this.status,
    this.closingBalance,
    this.expectedBalance,
    this.difference,
    this.openedAt,
  });

  factory CashierSessionModel.fromJson(Map<String, dynamic> json) {
    return CashierSessionModel(
      id: json['id'] as int,
      openingBalance: json['opening_balance'] as int,
      closingBalance: json['closing_balance'] as int?,
      expectedBalance: json['expected_balance'] as int?,
      difference: json['difference'] as int?,
      status: json['status'] as String,
      openedAt: json['opened_at'] != null ? DateTime.tryParse(json['opened_at'] as String) : null,
    );
  }

  final int id;
  final int openingBalance;
  final int? closingBalance;
  final int? expectedBalance;
  final int? difference;
  final String status;
  final DateTime? openedAt;

  CashierSession toEntity() => CashierSession(
        id: id,
        openingBalance: openingBalance,
        closingBalance: closingBalance,
        expectedBalance: expectedBalance,
        difference: difference,
        status: status,
        openedAt: openedAt,
      );
}
