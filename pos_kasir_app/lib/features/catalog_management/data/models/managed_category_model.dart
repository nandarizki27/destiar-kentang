import '../../domain/entities/managed_category.dart';

class ManagedCategoryModel {
  const ManagedCategoryModel({
    required this.id,
    required this.name,
    required this.isActive,
    this.productCount = 0,
  });

  factory ManagedCategoryModel.fromJson(Map<String, dynamic> json) {
    return ManagedCategoryModel(
      id: json['id'] as int,
      name: json['name'] as String,
      isActive: json['is_active'] as bool? ?? true,
      productCount: json['product_count'] as int? ?? 0,
    );
  }

  final int id;
  final String name;
  final bool isActive;
  final int productCount;

  ManagedCategory toEntity() => ManagedCategory(
        id: id,
        name: name,
        isActive: isActive,
        productCount: productCount,
      );
}
