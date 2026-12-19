import '../../domain/entities/expense.dart';
import '../../domain/repositories/expense_repository.dart';
import '../datasources/expense_remote_datasource.dart';

class ExpenseRepositoryImpl implements ExpenseRepository {
  ExpenseRepositoryImpl(this._remoteDataSource);

  final ExpenseRemoteDataSource _remoteDataSource;

  @override
  Future<List<Expense>> getExpenses() async {
    final models = await _remoteDataSource.getExpenses();
    return models.map((m) => m.toEntity()).toList();
  }

  @override
  Future<Expense> create({required int amount, required String description}) async {
    final model = await _remoteDataSource.create(amount: amount, description: description);
    return model.toEntity();
  }

  @override
  Future<Expense> update({required int id, required int amount, required String description}) async {
    final model = await _remoteDataSource.update(id: id, amount: amount, description: description);
    return model.toEntity();
  }

  @override
  Future<void> delete(int id) => _remoteDataSource.delete(id);
}