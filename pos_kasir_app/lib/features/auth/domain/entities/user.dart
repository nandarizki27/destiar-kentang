/// Entity domain untuk User yang sedang login. Sengaja terpisah dari
/// UserModel (data layer) - entity ini murni representasi bisnis, tidak
/// tahu-menahu soal format JSON API. Kalau format API berubah, cukup
/// UserModel yang disesuaikan, entity & seluruh business logic yang
/// bergantung padanya tidak perlu disentuh.
class User {
  const User({
    required this.id,
    required this.name,
    required this.email,
    required this.roles,
    required this.permissions,
    this.storeName,
    this.branchName,
  });

  final int id;
  final String name;
  final String email;
  final List<String> roles;
  final List<String> permissions;
  final String? storeName;
  final String? branchName;

  bool get isOwner => roles.contains('owner');

  bool get isCashier => roles.contains('cashier');

  bool hasPermission(String permission) => permissions.contains(permission);
}