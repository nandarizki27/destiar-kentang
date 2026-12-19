import '../../domain/entities/managed_promotion.dart';

class ManagedPromotionModel {
  const ManagedPromotionModel({
    required this.id,
    required this.name,
    required this.scope,
    required this.type,
    required this.value,
    required this.startDate,
    required this.endDate,
    required this.isActive,
    required this.isCurrentlyActive,
    this.minPurchase,
    this.maxDiscount,
    this.productIds = const [],
    this.productNames = const [],
  });

  factory ManagedPromotionModel.fromJson(Map<String, dynamic> json) {
    final productsJson = json['products'] as List? ?? [];
    return ManagedPromotionModel(
      id: json['id'] as int,
      name: json['name'] as String,
      scope: json['scope'] as String,
      type: json['type'] as String,
      value: json['value'] as int,
      minPurchase: json['min_purchase'] as int?,
      maxDiscount: json['max_discount'] as int?,
      startDate: DateTime.parse(json['start_date'] as String),
      endDate: DateTime.parse(json['end_date'] as String),
      isActive: json['is_active'] as bool? ?? true,
      isCurrentlyActive: json['is_currently_active'] as bool? ?? false,
      productIds: productsJson.map((p) => p['id'] as int).toList(),
      productNames: productsJson.map((p) => p['name'] as String).toList(),
    );
  }

  final int id;
  final String name;
  final String scope;
  final String type;
  final int value;
  final int? minPurchase;
  final int? maxDiscount;
  final DateTime startDate;
  final DateTime endDate;
  final bool isActive;
  final bool isCurrentlyActive;
  final List<int> productIds;
  final List<String> productNames;

  ManagedPromotion toEntity() => ManagedPromotion(
        id: id, name: name, scope: scope, type: type, value: value,
        minPurchase: minPurchase, maxDiscount: maxDiscount,
        startDate: startDate, endDate: endDate,
        isActive: isActive, isCurrentlyActive: isCurrentlyActive,
        productIds: productIds, productNames: productNames,
      );
}
