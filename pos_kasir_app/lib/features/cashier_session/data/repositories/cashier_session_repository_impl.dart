import '../../domain/entities/cashier_session.dart';
import '../../domain/repositories/cashier_session_repository.dart';
import '../datasources/cashier_session_remote_datasource.dart';

class CashierSessionRepositoryImpl implements CashierSessionRepository {
  CashierSessionRepositoryImpl(this._remoteDataSource);

  final CashierSessionRemoteDataSource _remoteDataSource;

  @override
  Future<CashierSession> open(int openingBalance) async {
    final model = await _remoteDataSource.open(openingBalance);
    return model.toEntity();
  }

  @override
  Future<CashierSession> close({required int closingBalance, String? note}) async {
    final model = await _remoteDataSource.close(closingBalance: closingBalance, note: note);
    return model.toEntity();
  }

  @override
  Future<CashierSession?> getCurrent() async {
    final model = await _remoteDataSource.getCurrent();
    return model?.toEntity();
  }

  @override
  Future<CashierSessionSummary?> getSessionSummary() async {
    return await _remoteDataSource.getSessionSummary();
  }
}
