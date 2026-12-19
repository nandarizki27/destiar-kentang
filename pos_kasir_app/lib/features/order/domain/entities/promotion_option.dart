class PromotionOption {
  const PromotionOption({
    required this.id,
    required this.name,
    required this.type,
    required this.value,
    required this.scope,   
    this.minPurchase,
    this.maxDiscount,
    this.productIds = const [],
  });

  final int id;
  final String name;
  final String type; // 'percentage' | 'fixed'
  final int value;
  final String scope;  
  final int? minPurchase;
  final int? maxDiscount;
  final List<int> productIds;

  String get displayValue => type == 'percentage' ? '$value%' : 'Rp$value';
}