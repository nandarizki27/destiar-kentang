import '../entities/expense.dart';

abstract class ExpenseRepository {
  Future<List<Expense>> getExpenses();

  Future<Expense> create({required int amount, required String description});

  Future<Expense> update({required int id, required int amount, required String description});

  Future<void> delete(int id);
}