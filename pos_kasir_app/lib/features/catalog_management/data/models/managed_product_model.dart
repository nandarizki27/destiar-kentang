import '../../domain/entities/managed_product.dart';

class ManagedProductModel {
  const ManagedProductModel({
    required this.id,
    required this.name,
    required this.price,
    required this.isActive,
    this.sku,
    this.costPrice,
    this.imageUrl,
    this.categoryId,
    this.categoryName,
    this.stockQuantity = 0,
    this.isLowStock = false,
  });

  factory ManagedProductModel.fromJson(Map<String, dynamic> json) {
    final category = json['category'] as Map<String, dynamic>?;
    final stock = json['stock'] as Map<String, dynamic>?;

    return ManagedProductModel(
      id: json['id'] as int,
      name: json['name'] as String,
      sku: json['sku'] as String?,
      price: json['price'] as int,
      costPrice: json['cost_price'] as int?,
      imageUrl: json['image_url'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      categoryId: category?['id'] as int?,
      categoryName: category?['name'] as String?,
      stockQuantity: stock?['quantity'] as int? ?? 0,
      isLowStock: stock?['is_low_stock'] as bool? ?? false,
    );
  }

  final int id;
  final String name;
  final String? sku;
  final int price;
  final int? costPrice;
  final String? imageUrl;
  final int? categoryId;
  final String? categoryName;
  final bool isActive;
  final int stockQuantity;
  final bool isLowStock;

  ManagedProduct toEntity() => ManagedProduct(
        id: id,
        name: name,
        sku: sku,
        price: price,
        costPrice: costPrice,
        imageUrl: imageUrl,
        categoryId: categoryId,
        categoryName: categoryName,
        isActive: isActive,
        stockQuantity: stockQuantity,
        isLowStock: isLowStock,
      );
}
