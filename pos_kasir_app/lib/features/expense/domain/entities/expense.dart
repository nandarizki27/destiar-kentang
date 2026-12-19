class Expense {
  const Expense({
    required this.id,
    required this.amount,
    required this.description,
    required this.createdAt,
  });

  final int id;
  final int amount;
  final String description;
  final DateTime createdAt;
}
