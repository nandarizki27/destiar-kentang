import '../../../../core/network/dio_client.dart';
import '../models/dashboard_overview_model.dart';

class DashboardRemoteDataSource {
  DashboardRemoteDataSource(this._client);

  final DioClient _client;

  Future<DashboardOverviewModel> getOverview() async {
    final response = await _client.get('/dashboard/overview');
    return DashboardOverviewModel.fromJson(response['data'] as Map<String, dynamic>);
  }
}
