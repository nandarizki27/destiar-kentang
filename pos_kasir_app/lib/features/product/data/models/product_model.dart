import '../../domain/entities/product.dart';

class ProductModel {
  const ProductModel({
    required this.id,
    required this.name,
    required this.price,
    this.sku,
    this.imageUrl,
    this.categoryName,
    this.stockQuantity = 0,
    this.isLowStock = false,
  });

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    final stock = json['stock'] as Map<String, dynamic>?;
    final category = json['category'] as Map<String, dynamic>?;

    return ProductModel(
      id: json['id'] as int,
      name: json['name'] as String,
      sku: json['sku'] as String?,
      price: json['price'] as int,
      imageUrl: json['image_url'] as String?,
      categoryName: category?['name'] as String?,
      stockQuantity: stock?['quantity'] as int? ?? 0,
      isLowStock: stock?['is_low_stock'] as bool? ?? false,
    );
  }

  final int id;
  final String name;
  final String? sku;
  final int price;
  final String? imageUrl;
  final String? categoryName;
  final int stockQuantity;
  final bool isLowStock;

  Product toEntity() => Product(
        id: id,
        name: name,
        sku: sku,
        price: price,
        imageUrl: imageUrl,
        categoryName: categoryName,
        stockQuantity: stockQuantity,
        isLowStock: isLowStock,
      );
}
