import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/datasources/expense_remote_datasource.dart';
import '../../data/repositories/expense_repository_impl.dart';
import '../../domain/entities/expense.dart';
import '../../domain/repositories/expense_repository.dart';

final Provider<ExpenseRepository> expenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  return ExpenseRepositoryImpl(ExpenseRemoteDataSource(ref.read(dioClientProvider)));
});

class ExpenseState {
  const ExpenseState({
    this.items = const [],
    this.isLoading = false,
    this.errorMessage,
  });

  final List<Expense> items;
  final bool isLoading;
  final String? errorMessage;

  int get totalAmount => items.fold(0, (sum, e) => sum + e.amount);

  ExpenseState copyWith({
    List<Expense>? items,
    bool? isLoading,
    String? errorMessage,
  }) {
    return ExpenseState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }
}

class ExpenseNotifier extends StateNotifier<ExpenseState> {
  ExpenseNotifier(this._repository) : super(const ExpenseState()) {
    load();
  }

  final ExpenseRepository _repository;

  Future<void> load() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final items = await _repository.getExpenses();
      state = state.copyWith(items: items, isLoading: false);
    } on ApiException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
    }
  }

  /// Return null kalau sukses, error message kalau gagal.
  Future<String?> create({required int amount, required String description}) async {
    try {
      final expense = await _repository.create(amount: amount, description: description);
      state = state.copyWith(items: [expense, ...state.items]);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> update({required int id, required int amount, required String description}) async {
    try {
      final updatedExpense = await _repository.update(id: id, amount: amount, description: description);
      state = state.copyWith(
        items: state.items.map((e) => e.id == id ? updatedExpense : e).toList(),
      );
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> delete(int id) async {
    try {
      await _repository.delete(id);
      state = state.copyWith(items: state.items.where((e) => e.id != id).toList());
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }
}

final StateNotifierProvider<ExpenseNotifier, ExpenseState> expenseProvider =
    StateNotifierProvider<ExpenseNotifier, ExpenseState>((ref) {
  return ExpenseNotifier(ref.read(expenseRepositoryProvider));
});