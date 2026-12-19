import '../../../../core/network/dio_client.dart';
import '../../domain/entities/cashier_session.dart';
import '../models/cashier_session_model.dart';

class CashierSessionRemoteDataSource {
  CashierSessionRemoteDataSource(this._client);

  final DioClient _client;

  Future<CashierSessionModel> open(int openingBalance) async {
    final response = await _client.post('/cashier-sessions/open', data: {
      'opening_balance': openingBalance,
    });
    return CashierSessionModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<CashierSessionModel> close({required int closingBalance, String? note}) async {
    final response = await _client.post('/cashier-sessions/close', data: {
      'closing_balance': closingBalance,
      if (note != null && note.isNotEmpty) 'note': note,
    });
    return CashierSessionModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<CashierSessionModel?> getCurrent() async {
    final response = await _client.get('/cashier-sessions/current');
    final data = response['data'];
    if (data == null) return null;
    return CashierSessionModel.fromJson(data as Map<String, dynamic>);
  }

  Future<CashierSessionSummary?> getSessionSummary() async {
    final response = await _client.get('/cashier-sessions/summary');
    final data = response['data'] as Map<String, dynamic>?;
    if (data == null) return null;

    final expensesJson = data['expenses'] as List? ?? [];

    return CashierSessionSummary(
      openingBalance:  data['opening_balance']  as int,
      cashSales:       data['cash_sales']        as int,
      qrisSales:       data['qris_sales']        as int,
      totalSales:      data['total_sales']       as int,
      totalExpenses:   data['total_expenses']    as int? ?? 0,   // <-- baru
      expectedBalance: data['expected_balance']  as int,
      expenses: expensesJson                                      // <-- baru
          .map((e) => ExpenseSummaryItem(
                amount:      e['amount']      as int,
                description: e['description'] as String,
              ))
          .toList(),
    );
  }
}