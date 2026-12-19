import '../../../../core/network/dio_client.dart';
import '../models/expense_model.dart';

class ExpenseRemoteDataSource {
  ExpenseRemoteDataSource(this._client);

  final DioClient _client;

  Future<List<ExpenseModel>> getExpenses() async {
    final response = await _client.get('/expenses');
    final data = response['data'] as List;
    return data.map((json) => ExpenseModel.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<ExpenseModel> create({required int amount, required String description}) async {
    final response = await _client.post('/expenses', data: {
      'amount': amount,
      'description': description,
    });
    return ExpenseModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<ExpenseModel> update({required int id, required int amount, required String description}) async {
    final response = await _client.put('/expenses/$id', data: {
      'amount': amount,
      'description': description,
    });
    return ExpenseModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<void> delete(int id) => _client.delete('/expenses/$id');
}