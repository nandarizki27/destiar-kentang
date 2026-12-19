import '../../domain/entities/managed_employee.dart';
import '../../domain/repositories/employee_management_repository.dart';
import '../datasources/employee_management_remote_datasource.dart';

class EmployeeManagementRepositoryImpl implements EmployeeManagementRepository {
  EmployeeManagementRepositoryImpl(this._remoteDataSource);
  final EmployeeManagementRemoteDataSource _remoteDataSource;

  @override
  Future<({List<ManagedEmployee> items, int currentPage, int lastPage})> getEmployees({int page = 1, String? search}) async {
    final result = await _remoteDataSource.getEmployees(page: page, search: search);
    return (items: result.items.map((m) => m.toEntity()).toList(), currentPage: result.currentPage, lastPage: result.lastPage);
  }

  @override
  Future<ManagedEmployee> create(EmployeeCreateInput input) async { return (await _remoteDataSource.create(input)).toEntity(); }

  @override
  Future<ManagedEmployee> update(int id, EmployeeUpdateInput input) async { return (await _remoteDataSource.update(id, input)).toEntity(); }

  @override
  Future<void> deactivate(int id) => _remoteDataSource.deactivate(id);
}
