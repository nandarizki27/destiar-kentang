import '../../domain/entities/promotion_option.dart';

class PromotionOptionModel {
  const PromotionOptionModel({
    required this.id,
    required this.name,
    required this.type,
    required this.value,
    required this.scope,       
    required this.productIds,
    this.minPurchase,
    this.maxDiscount,
  });

  factory PromotionOptionModel.fromJson(Map<String, dynamic> json) {
    final productsJson = json['products'] as List? ?? [];
    
    return PromotionOptionModel(
      id: json['id'] as int,
      name: json['name'] as String,
      type: json['type'] as String,
      value: json['value'] as int,
      scope: json['scope'] as String? ?? 'order',
      minPurchase: json['min_purchase'] as int?,
      maxDiscount: json['max_discount'] as int?,
      productIds: productsJson.map((p) => p['id'] as int).toList(),
    );
  }

  final int id;
  final String name;
  final String type;
  final int value;
  final String scope;
  final int? minPurchase;
  final int? maxDiscount;
  final List<int> productIds;

  PromotionOption toEntity() => PromotionOption(
        id: id,
        name: name,
        type: type,
        value: value,
        scope: scope,
        minPurchase: minPurchase,
        maxDiscount: maxDiscount,
        productIds: productIds,
      );
}