import '../../domain/entities/expense.dart';

class ExpenseModel {
  const ExpenseModel({
    required this.id,
    required this.amount,
    required this.description,
    required this.createdAt,
  });

  factory ExpenseModel.fromJson(Map<String, dynamic> json) {
    return ExpenseModel(
      id: json['id'] as int,
      amount: json['amount'] as int,
      description: json['description'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  final int id;
  final int amount;
  final String description;
  final DateTime createdAt;

  Expense toEntity() => Expense(
        id: id,
        amount: amount,
        description: description,
        createdAt: createdAt,
      );
}
