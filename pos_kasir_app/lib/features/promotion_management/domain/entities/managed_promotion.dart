class ManagedPromotion {
  const ManagedPromotion({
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

  String get displayValue => type == 'percentage' ? '$value%' : 'Rp$value';
}
