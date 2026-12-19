import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/async_state_views.dart';
import '../../promotion_management/presentation/providers/promotion_management_providers.dart';
import '../providers/cart_provider.dart';

class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(cartProvider);
    final subtotal = ref.watch(cartSubtotalProvider);
    final discount = ref.watch(cartDiscountProvider);
    final finalTotal = ref.watch(cartFinalTotalProvider);
    final selectedPromo = ref.watch(selectedPromotionProvider);
    final promoWarning = ref.watch(promotionEligibilityWarningProvider);

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text('Keranjang'),
        actions: [
          if (items.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: 'Kosongkan Keranjang',
              onPressed: () {
                ref.read(cartProvider.notifier).clear();
                ref.read(selectedPromotionProvider.notifier).state = null;
              },
            ),
        ],
      ),
      body: items.isEmpty
          ? const EmptyStateView(
              icon: Icons.shopping_cart_outlined,
              title: 'Keranjang masih kosong',
              subtitle: 'Pilih produk dulu di halaman utama',
            )
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // List Item Belanja
                      ...items.map((item) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _cartItemCard(context, ref, item),
                          )),

                      const SizedBox(height: 12),

                      // Section Pemilihan Promo
                      _promotionSection(context, ref, selectedPromo, promoWarning),
                    ],
                  ),
                ),
                _checkoutFooter(context, subtotal, discount, finalTotal),
              ],
            ),
    );
  }

  Widget _cartItemCard(BuildContext context, WidgetRef ref, dynamic item) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.product.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  '${CurrencyFormatter.format(item.product.price)} x${item.quantity}',
                  style: TextStyle(color: Colors.grey[600], fontSize: 12),
                ),
              ],
            ),
          ),
          _quantityStepper(ref, item.product.id, item.quantity, item.product.stockQuantity),
          const SizedBox(width: 12),
          SizedBox(
            width: 90,
            child: Text(
              CurrencyFormatter.format(item.subtotal),
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _promotionSection(
    BuildContext context,
    WidgetRef ref,
    dynamic selectedPromo,
    String? promoWarning,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.discount_outlined, size: 20, color: AppTheme.primaryColor),
              const SizedBox(width: 8),
              const Text(
                'Promosi / Diskon',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _showPromotionPicker(context, ref),
                child: Text(selectedPromo == null ? 'Pilih Promo' : 'Ganti Promo'),
              ),
            ],
          ),
          if (selectedPromo != null) ...[
            const Divider(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        selectedPromo.name,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      Text(
                        selectedPromo.scope == 'order'
                            ? 'Berlaku Seluruh Transaksi (${selectedPromo.displayValue})'
                            : 'Berlaku Produk Tertentu (${selectedPromo.displayValue})',
                        style: TextStyle(color: Colors.grey[600], fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18, color: Colors.grey),
                  tooltip: 'Batalkan Promo',
                  onPressed: () {
                    ref.read(selectedPromotionProvider.notifier).state = null;
                  },
                ),
              ],
            ),
            if (promoWarning != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  promoWarning,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ),
          ],
        ],
      ),
    );
  }

  void _showPromotionPicker(BuildContext context, WidgetRef ref) {
    final state = ref.read(promotionManagementProvider);
    final activePromos = state.items.where((p) => p.isCurrentlyActive).toList();

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        if (activePromos.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Tidak ada promo yang sedang aktif saat ini.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Pilih Promo Tersedia',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  itemCount: activePromos.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (ctx, index) {
                    final promo = activePromos[index];
                    return ListTile(
                      leading: const Icon(Icons.local_offer, color: AppTheme.primaryColor),
                      title: Text(promo.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        '${promo.displayValue} · Min. belanja ${promo.minPurchase != null ? CurrencyFormatter.format(promo.minPurchase!) : 'Rp0'}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onTap: () {
                        ref.read(selectedPromotionProvider.notifier).state = promo;
                        Navigator.pop(ctx);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _quantityStepper(WidgetRef ref, int productId, int quantity, int stock) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _stepperButton(
          icon: Icons.remove,
          onTap: () => ref.read(cartProvider.notifier).decrementItem(productId),
        ),
        SizedBox(
          width: 28,
          child: Text('$quantity', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        _stepperButton(
          icon: Icons.add,
          onTap: quantity < stock
              ? () {
                  final items = ref.read(cartProvider);
                  final item = items.firstWhere((i) => i.product.id == productId);
                  ref.read(cartProvider.notifier).addItem(item.product);
                }
              : null,
        ),
      ],
    );
  }

  Widget _stepperButton({required IconData icon, required VoidCallback? onTap}) {
    return SizedBox(
      width: 28,
      height: 28,
      child: Material(
        color: onTap == null ? Colors.grey.shade200 : AppTheme.primaryColor,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Icon(icon, size: 14, color: Colors.white),
        ),
      ),
    );
  }

  Widget _checkoutFooter(BuildContext context, int subtotal, int discount, int finalTotal) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Subtotal', style: TextStyle(color: Colors.grey[600], fontSize: 13)),
                Text(CurrencyFormatter.format(subtotal), style: const TextStyle(fontSize: 13)),
              ],
            ),
            if (discount > 0) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Diskon Promo', style: TextStyle(color: AppTheme.successColor, fontSize: 13)),
                  Text('- ${CurrencyFormatter.format(discount)}',
                      style: const TextStyle(color: AppTheme.successColor, fontWeight: FontWeight.bold, fontSize: 13)),
                ],
              ),
            ],
            const Divider(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total Bayar', style: TextStyle(color: Colors.grey[600], fontSize: 12)),
                      Text(
                        CurrencyFormatter.format(finalTotal),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                      ),
                    ],
                  ),
                ),
                ElevatedButton(
                  onPressed: () => context.push('/checkout'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  ),
                  child: const Text('Checkout'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}