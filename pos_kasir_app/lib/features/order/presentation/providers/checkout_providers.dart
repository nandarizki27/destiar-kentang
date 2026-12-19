import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../cart/domain/entities/cart_item.dart';
import '../../data/datasources/order_remote_datasource.dart';
import '../../data/repositories/order_repository_impl.dart';
import '../../domain/entities/order.dart';
import '../../domain/entities/promotion_option.dart';
import '../../domain/repositories/order_repository.dart';

final Provider<OrderRemoteDataSource> orderRemoteDataSourceProvider = Provider<OrderRemoteDataSource>((ref) {
  return OrderRemoteDataSource(ref.read(dioClientProvider));
});

final Provider<OrderRepository> orderRepositoryProvider = Provider<OrderRepository>((ref) {
  return OrderRepositoryImpl(ref.read(orderRemoteDataSourceProvider));
});

final FutureProvider<List<PromotionOption>> activePromotionsProvider = FutureProvider<List<PromotionOption>>((ref) {
  return ref.read(orderRepositoryProvider).getActivePromotions();
});

final FutureProviderFamily<OrderEntity, int> orderDetailProvider =
    FutureProvider.family<OrderEntity, int>((ref, orderId) {
  return ref.read(orderRepositoryProvider).getOrderDetail(orderId);
});

final AutoDisposeFutureProvider<List<OrderEntity>> orderHistoryProvider =
    FutureProvider.autoDispose<List<OrderEntity>>((ref) {
  return ref.read(orderRepositoryProvider).getOrders(
    sessionOnly: true,
  );
});

/// Hitung total diskon otomatis dari promo aktif yang memenuhi syarat.
int calculateAutoDiscount({
  required List<CartItem> cartItems,
  required List<PromotionOption> activePromotions,
}) {
  int totalDiscount = 0;
  final totalCartSubtotal = cartItems.fold(0, (sum, i) => sum + i.subtotal);

  for (final promo in activePromotions) {
    // 1. Hitung subtotal yang eligible berdasarkan scope
    final eligibleSubtotal = promo.scope == 'product'
        ? cartItems
            .where((i) => promo.productIds.contains(i.product.id))
            .fold(0, (sum, i) => sum + i.subtotal)
        : totalCartSubtotal;

    if (eligibleSubtotal <= 0) continue;

    // 2. Cek min_purchase berdasarkan scope
    // Scope product: dicek terhadap belanja produk promo saja.
    // Scope order: dicek terhadap total seluruh keranjang.
    final checkAmount = promo.scope == 'product' ? eligibleSubtotal : totalCartSubtotal;
    if (promo.minPurchase != null && checkAmount < promo.minPurchase!) continue;

    // 3. Hitung besaran diskon
    int discount = promo.type == 'percentage'
        ? (eligibleSubtotal * promo.value / 100).round()
        : promo.value;

    // 4. Batasi plafon max_discount jika bertipe percentage
    if (promo.type == 'percentage' && promo.maxDiscount != null && promo.maxDiscount! > 0) {
      discount = min(discount, promo.maxDiscount!);
    }

    // 5. Diskon tidak boleh melebihi belanja item yang bersangkutan
    totalDiscount += min(discount, eligibleSubtotal);
  }

  return totalDiscount;
}

/// Filter promo aktif yang benar-benar memenuhi syarat terhadap isi keranjang.
List<PromotionOption> eligiblePromotions({
  required List<CartItem> cartItems,
  required List<PromotionOption> activePromotions,
}) {
  final result = <PromotionOption>[];
  final totalCartSubtotal = cartItems.fold(0, (sum, i) => sum + i.subtotal);

  for (final promo in activePromotions) {
    final eligibleSubtotal = promo.scope == 'product'
        ? cartItems
            .where((i) => promo.productIds.contains(i.product.id))
            .fold(0, (sum, i) => sum + i.subtotal)
        : totalCartSubtotal;

    if (eligibleSubtotal <= 0) continue;

    final checkAmount = promo.scope == 'product' ? eligibleSubtotal : totalCartSubtotal;
    if (promo.minPurchase != null && checkAmount < promo.minPurchase!) continue;

    result.add(promo);
  }

  return result;
}

enum CheckoutStatus { idle, loading, success, error }

class CheckoutState {
  const CheckoutState({this.status = CheckoutStatus.idle, this.order, this.errorMessage});

  final CheckoutStatus status;
  final OrderEntity? order;
  final String? errorMessage;

  CheckoutState copyWith({CheckoutStatus? status, OrderEntity? order, String? errorMessage}) {
    return CheckoutState(
      status: status ?? this.status,
      order: order ?? this.order,
      errorMessage: errorMessage,
    );
  }
}

class CheckoutNotifier extends StateNotifier<CheckoutState> {
  CheckoutNotifier(this._repository) : super(const CheckoutState());

  final OrderRepository _repository;

  Future<void> checkout({
    required List<({int productId, int quantity})> items,
    required String paymentMethod,
    int? paidAmount,
    int? promotionId,
  }) async {
    state = state.copyWith(status: CheckoutStatus.loading, errorMessage: null);
    try {
      final order = await _repository.checkout(
        items: items,
        paymentMethod: paymentMethod,
        paidAmount: paidAmount,
        promotionId: promotionId,
      );
      state = state.copyWith(status: CheckoutStatus.success, order: order);
    } on ApiException catch (e) {
      state = state.copyWith(status: CheckoutStatus.error, errorMessage: e.message);
    }
  }

  void reset() => state = const CheckoutState();
}

final StateNotifierProvider<CheckoutNotifier, CheckoutState> checkoutProvider =
    StateNotifierProvider<CheckoutNotifier, CheckoutState>((ref) {
  return CheckoutNotifier(ref.read(orderRepositoryProvider));
});