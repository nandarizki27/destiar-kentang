import '../../domain/entities/user.dart';

/// Model = representasi data mentah dari API. Berbeda dari entity domain
/// (User) karena model tahu detail struktur JSON, sementara entity murni
/// business object. toEntity() adalah titik konversi satu-satunya.
class UserModel {
  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.roles,
    required this.permissions,
    this.storeName,
    this.branchName,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] as int,
      name: json['name'] as String,
      email: json['email'] as String,
      roles: List<String>.from(json['roles'] as List? ?? []),
      permissions: List<String>.from(json['permissions'] as List? ?? []),
      storeName: (json['store'] as Map<String, dynamic>?)?['name'] as String?,
      branchName: json['branch_name'] as String?,
    );
  }

  final int id;
  final String name;
  final String email;
  final List<String> roles;
  final List<String> permissions;
  final String? storeName;
  final String? branchName;

  User toEntity() => User(
        id: id,
        name: name,
        email: email,
        roles: roles,
        permissions: permissions,
        storeName: storeName,
        branchName: branchName,
      );
}