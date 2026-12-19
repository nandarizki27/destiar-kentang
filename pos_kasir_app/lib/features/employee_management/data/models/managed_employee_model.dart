import '../../domain/entities/managed_employee.dart';

class ManagedEmployeeModel {
  const ManagedEmployeeModel({
    required this.id,
    required this.name,
    required this.email,
    required this.isActive,
    this.branchName,
    this.phone,
    this.address,
    this.roles = const [],
  });

  factory ManagedEmployeeModel.fromJson(Map<String, dynamic> json) {
    final rolesJson = json['roles'] as List? ?? [];

    return ManagedEmployeeModel(
      id: json['id'] as int,
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      branchName: json['branch_name'] as String?,
      phone: json['phone'] as String?,
      address: json['address'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      roles: rolesJson.map((e) => e.toString()).toList(),
    );
  }

  final int id;
  final String name;
  final String email;
  final bool isActive;
  final String? branchName;
  final String? phone;
  final String? address;
  final List<String> roles;

  ManagedEmployee toEntity() => ManagedEmployee(
        id: id,
        name: name,
        email: email,
        isActive: isActive,
        branchName: branchName,
        phone: phone,
        address: address,
        roles: roles,
      );
}