import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../product/domain/entities/product.dart';
import '../../../promotion_management/domain/entities/managed_promotion.dart';
import '../../domain/entities/cart_item.dart';

class CartNotifier extends StateNotifier<List<CartItem>> {
  CartNotifier() : super([]);

  bool addItem(Product product) {
    final currentQty = quantityOf(product.id);

    if (currentQty + 1 > product.stockQuantity) {
      return false;
    }

    final index = state.indexWhere((item) => item.product.id == product.id);
    if (index >= 0) {
      state = [
        for (final item in state)
          if (item.product.id == product.id)
            item.copyWith(quantity: item.quantity + 1)
          else
            item,
      ];
    } else {
      state = [...state, CartItem(product: product, quantity: 1)];
    }
    return true;
  }

  void decrementItem(int productId) {
    final index = state.indexWhere((item) => item.product.id == productId);
    if (index < 0) return;

    final item = state[index];
    if (item.quantity <= 1) {
      state = state.where((i) => i.product.id != productId).toList();
    } else {
      state = [
        for (final i in state)
          if (i.product.id == productId)
            i.copyWith(quantity: i.quantity - 1)
          else
            i,
      ];
    }
  }

  void removeItem(int productId) {
    state = state.where((i) => i.product.id != productId).toList();
  }

  void clear() {
    state = [];
  }

  int quantityOf(int productId) {
    for (final item in state) {
      if (item.product.id == productId) return item.quantity;
    }
    return 0;
  }
}

final StateNotifierProvider<CartNotifier, List<CartItem>> cartProvider =
    StateNotifierProvider<CartNotifier, List<CartItem>>((ref) => CartNotifier());

/// Promo yang sedang dipilih/diterapkan oleh kasir
final StateProvider<ManagedPromotion?> selectedPromotionProvider =
    StateProvider<ManagedPromotion?>((ref) => null);

/// Total kotor belanjaan
final Provider<int> cartSubtotalProvider = Provider<int>((ref) {
  final items = ref.watch(cartProvider);
  return items.fold(0, (sum, item) => sum + item.subtotal);
});

final Provider<int> cartItemCountProvider = Provider<int>((ref) {
  final items = ref.watch(cartProvider);
  return items.fold(0, (sum, item) => sum + item.quantity);
});

/// Subtotal khusus untuk produk-produk yang terdaftar di promo terpilih
final Provider<int> eligiblePromotionSubtotalProvider = Provider<int>((ref) {
  final promo = ref.watch(selectedPromotionProvider);
  final items = ref.watch(cartProvider);

  if (promo == null || items.isEmpty) return 0;

  if (promo.scope == 'order') {
    return items.fold(0, (sum, item) => sum + item.subtotal);
  }

  // scope == 'product': hanya jumlahkan item yang product.id-nya ada di daftar promo
  return items
      .where((item) => promo.productIds.contains(item.product.id))
      .fold(0, (sum, item) => sum + item.subtotal);
});

/// Pesan peringatan jika promo yang dipilih belum memenuhi syarat (misal: min belanja belum sampai)
final Provider<String?> promotionEligibilityWarningProvider = Provider<String?>((ref) {
  final promo = ref.watch(selectedPromotionProvider);
  final items = ref.watch(cartProvider);

  if (promo == null || items.isEmpty) return null;

  if (promo.scope == 'product') {
    final eligibleSubtotal = ref.watch(eligiblePromotionSubtotalProvider);
    if (eligibleSubtotal <= 0) {
      return 'Tidak ada produk promo terpilih di keranjang.';
    }
    if (promo.minPurchase != null && eligibleSubtotal < promo.minPurchase!) {
      return 'Min. belanja produk promo Rp${promo.minPurchase} (kurang Rp${promo.minPurchase! - eligibleSubtotal}).';
    }
  } else {
    final subtotal = ref.watch(cartSubtotalProvider);
    if (promo.minPurchase != null && subtotal < promo.minPurchase!) {
      return 'Min. belanja transaksi Rp${promo.minPurchase} (kurang Rp${promo.minPurchase! - subtotal}).';
    }
  }

  return null;
});

/// Nominal potongan diskon (Rp) yang dihitung secara real-time
final Provider<int> cartDiscountProvider = Provider<int>((ref) {
  final promo = ref.watch(selectedPromotionProvider);
  final warning = ref.watch(promotionEligibilityWarningProvider);

  // Jika promo tidak ada atau belum memenuhi syarat, diskon = 0
  if (promo == null || warning != null) return 0;

  final eligibleSubtotal = ref.watch(eligiblePromotionSubtotalProvider);
  if (eligibleSubtotal <= 0) return 0;

  int discount = 0;
  if (promo.type == 'percentage') {
    discount = (eligibleSubtotal * promo.value / 100).round();
    if (promo.maxDiscount != null && promo.maxDiscount! > 0) {
      discount = min(discount, promo.maxDiscount!);
    }
  } else {
    // type == 'fixed'
    discount = promo.value;
  }

  // Diskon tidak boleh melebihi nilai belanja produk yang berlaku
  return min(discount, eligibleSubtotal);
});

/// Total akhir yang wajib dibayar pelanggan
final Provider<int> cartFinalTotalProvider = Provider<int>((ref) {
  final subtotal = ref.watch(cartSubtotalProvider);
  final discount = ref.watch(cartDiscountProvider);
  return max(0, subtotal - discount);
});