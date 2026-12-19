import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/datasources/dashboard_remote_datasource.dart';
import '../../data/repositories/dashboard_repository_impl.dart';
import '../../domain/entities/dashboard_overview.dart';
import '../../domain/repositories/dashboard_repository.dart';

final Provider<DashboardRepository> dashboardRepositoryProvider = Provider<DashboardRepository>((ref) {
  return DashboardRepositoryImpl(DashboardRemoteDataSource(ref.read(dioClientProvider)));
});

final AutoDisposeFutureProvider<DashboardOverview> dashboardOverviewProvider =
    FutureProvider.autoDispose<DashboardOverview>((ref) {
  return ref.read(dashboardRepositoryProvider).getOverview();
});
