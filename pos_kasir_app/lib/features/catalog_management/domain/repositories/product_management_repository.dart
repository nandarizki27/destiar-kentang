import '../entities/managed_product.dart';

abstract class ProductManagementRepository {
  Future<({List<ManagedProduct> items, int currentPage, int lastPage})> getProducts({
    int page = 1,
    String? search,
    int? categoryId,
  });

  Future<ManagedProduct> create(ManagedProductInput input);

  Future<ManagedProduct> update(int id, ManagedProductInput input);

  Future<void> delete(int id);

  /// Perubahan stok SELALU lewat method ini (endpoint /stock/adjust),
  /// terpisah dari update() - supaya tercatat di riwayat stok backend.
  /// quantity di sini adalah ANGKA AKHIR yang diinginkan (bukan selisih),
  /// sesuai semantik "adjustment" di StockService backend.
  Future<void> adjustStock(int productId, int newQuantity);
}
