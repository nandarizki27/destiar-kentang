import '../../../../core/network/dio_client.dart';
import '../../domain/repositories/employee_management_repository.dart';
import '../models/managed_employee_model.dart';

class EmployeeManagementRemoteDataSource {
  EmployeeManagementRemoteDataSource(this._client);
  final DioClient _client;

  Future<({List<ManagedEmployeeModel> items, int currentPage, int lastPage})> getEmployees({
    int page = 1,
    String? search,
  }) async {
    final response = await _client.get(
      '/employees',
      queryParameters: {'page': page, if (search != null && search.isNotEmpty) 'search': search},
    );
    final items = (response['data'] as List)
        .map((json) => ManagedEmployeeModel.fromJson(json as Map<String, dynamic>))
        .toList();
    final meta = response['meta'] as Map<String, dynamic>;
    return (items: items, currentPage: meta['current_page'] as int, lastPage: meta['last_page'] as int);
  }

  Future<ManagedEmployeeModel> create(EmployeeCreateInput input) async {
    final response = await _client.post(
      '/employees',
      data: {
        'name': input.name,
        'email': input.email,
        'password': input.password,
        'branch_name': input.branchName,
        'phone': input.phone,
        'address': input.address,
      },
    );
    return ManagedEmployeeModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<ManagedEmployeeModel> update(int id, EmployeeUpdateInput input) async {
    final response = await _client.put(
      '/employees/$id',
      data: {
        if (input.name != null) 'name': input.name,
        if (input.email != null) 'email': input.email,
        if (input.password != null && input.password!.isNotEmpty) 'password': input.password,
        'branch_name': input.branchName,
        'phone': input.phone,
        'address': input.address,
        if (input.isActive != null) 'is_active': input.isActive,
      },
    );
    return ManagedEmployeeModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<void> deactivate(int id) => _client.delete('/employees/$id');
}