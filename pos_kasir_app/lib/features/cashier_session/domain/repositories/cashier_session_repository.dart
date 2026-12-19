import '../entities/cashier_session.dart';

abstract class CashierSessionRepository {
  Future<CashierSession> open(int openingBalance);

  Future<CashierSession> close({required int closingBalance, String? note});

  Future<CashierSession?> getCurrent();

  Future<CashierSessionSummary?> getSessionSummary();
}
