import '../entities/managed_promotion.dart';

class PromotionInput {
  const PromotionInput({
    required this.name,
    required this.scope,
    required this.type,
    required this.value,
    required this.startDate,
    required this.endDate,
    this.minPurchase,
    this.maxDiscount,
    this.isActive = true,
    this.productIds = const [],
  });

  final String name;
  final String scope;
  final String type;
  final int value;
  final int? minPurchase;
  final int? maxDiscount;
  final DateTime startDate;
  final DateTime endDate;
  final bool isActive;
  final List<int> productIds;
}

abstract class PromotionManagementRepository {
  Future<({List<ManagedPromotion> items, int currentPage, int lastPage})> getPromotions({int page = 1});
  Future<ManagedPromotion> create(PromotionInput input);
  Future<ManagedPromotion> update(int id, PromotionInput input);
  Future<void> delete(int id);
}
