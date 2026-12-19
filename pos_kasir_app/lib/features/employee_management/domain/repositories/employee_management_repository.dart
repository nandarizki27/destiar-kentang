import '../entities/managed_employee.dart';

class EmployeeCreateInput {
  const EmployeeCreateInput({
    required this.name,
    required this.email,
    required this.password,
    this.branchName,
    this.phone,
    this.address,
  });

  final String name;
  final String email;
  final String password;
  final String? branchName;
  final String? phone;
  final String? address;

  Map<String, dynamic> toJson() => {
        'name': name,
        'email': email,
        'password': password,
        if (branchName != null && branchName!.isNotEmpty) 'branch_name': branchName,
        if (phone != null && phone!.isNotEmpty) 'phone': phone,
        if (address != null && address!.isNotEmpty) 'address': address,
      };
}

class EmployeeUpdateInput {
  const EmployeeUpdateInput({
    this.name,
    this.email,
    this.password,
    this.branchName,
    this.phone,
    this.address,
    this.isActive,
  });

  final String? name;
  final String? email;
  final String? password;
  final String? branchName;
  final String? phone;
  final String? address;
  final bool? isActive;

  Map<String, dynamic> toJson() => {
        if (name != null) 'name': name,
        if (email != null) 'email': email,
        if (password != null && password!.isNotEmpty) 'password': password,
        'branch_name': branchName,
        'phone': phone,
        'address': address,
        if (isActive != null) 'is_active': isActive,
      };
}

abstract class EmployeeManagementRepository {
  Future<({List<ManagedEmployee> items, int currentPage, int lastPage})> getEmployees({
    int page = 1,
    String? search,
  });

  Future<ManagedEmployee> create(EmployeeCreateInput input);

  Future<ManagedEmployee> update(int id, EmployeeUpdateInput input);

  Future<void> deactivate(int id);
}