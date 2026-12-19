class ManagedCategory {
  const ManagedCategory({
    required this.id,
    required this.name,
    required this.isActive,
    this.productCount = 0,
  });

  final int id;
  final String name;
  final bool isActive;
  final int productCount;
}
