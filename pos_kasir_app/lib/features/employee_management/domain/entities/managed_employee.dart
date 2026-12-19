class ManagedEmployee {
  const ManagedEmployee({
    required this.id,
    required this.name,
    required this.email,
    required this.isActive,
    this.branchName,
    this.phone,
    this.address,
    this.roles = const [],
  });

  final int id;
  final String name;
  final String email;
  final bool isActive;
  final String? branchName;
  final String? phone;
  final String? address;
  final List<String> roles;
}