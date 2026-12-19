import 'dart:typed_data';

class ManagedProduct {
  const ManagedProduct({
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
}



/// Payload untuk create/update - terpisah dari entity karena bentuknya
/// beda (image berupa file path/bytes, bukan URL yang sudah di-upload).
class ManagedProductInput {
  const ManagedProductInput({
    required this.name,
    required this.categoryId,
    required this.price,
    this.costPrice,
    this.sku,
    this.isActive = true,
    this.imageBytes,
    this.imageFileName,
    this.initialStock,
  });

  final String name;
  final int categoryId;
  final int price;
  final int? costPrice;
  final String? sku;
  final bool isActive;

  /// Bytes dipakai (bukan File/path) supaya kompatibel di web juga -
  /// File.path tidak berfungsi di Flutter Web.
  final Uint8List? imageBytes;
  final String? imageFileName;

  /// HANYA dipakai saat CREATE produk baru. Untuk EDIT, perubahan stok
  /// dikirim lewat method terpisah (ProductManagementRepository.adjustStock)
  /// ke endpoint /stock/adjust - backend sengaja memisahkan ini supaya
  /// setiap perubahan stok tercatat di riwayat (stock_movements), bukan
  /// diam-diam berubah lewat update data produk biasa.
  final int? initialStock;
}
