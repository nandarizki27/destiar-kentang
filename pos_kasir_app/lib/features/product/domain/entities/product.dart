class Product {
  const Product({
    required this.id,
    required this.name,
    required this.price,
    required this.stockQuantity,
    this.sku,
    this.imageUrl,
    this.categoryName,
    this.isLowStock = false,
  });

  final int id;
  final String name;
  final String? sku;
  final int price;
  final String? imageUrl;
  final String? categoryName;
  final int stockQuantity;
  final bool isLowStock;

  bool get isOutOfStock => stockQuantity <= 0;
}
