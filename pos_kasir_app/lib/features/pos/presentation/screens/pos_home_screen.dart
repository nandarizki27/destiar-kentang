import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/async_state_views.dart';
import '../../../auth/domain/entities/user.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../cart/domain/entities/cart_item.dart';
import '../../../cart/presentation/providers/cart_provider.dart';
import '../../../cart/presentation/widgets/cart_summary_bar.dart';
import '../../../cashier_session/presentation/providers/cashier_session_providers.dart';
import '../../../order/domain/entities/promotion_option.dart';
import '../../../order/presentation/providers/checkout_providers.dart';
import '../../../product/presentation/providers/product_providers.dart';
import '../../../product/presentation/widgets/category_chips.dart';
import '../../../product/presentation/widgets/product_card.dart';

const double _wideLayoutBreakpoint = 900;

class PosHomeScreen extends ConsumerStatefulWidget {
  const PosHomeScreen({super.key});

  @override
  ConsumerState<PosHomeScreen> createState() => _PosHomeScreenState();
}

class _PosHomeScreenState extends ConsumerState<PosHomeScreen> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(cashierSessionProvider.notifier).checkCurrent());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sessionState = ref.watch(cashierSessionProvider);

    if (sessionState.status == CashierSessionStatus.loading ||
        sessionState.status == CashierSessionStatus.initial) {
      return const Scaffold(body: LoadingView());
    }

    if (sessionState.status != CashierSessionStatus.active) {
      return _NoActiveSessionView(onOpenSession: () => context.push('/open-session'));
    }

    return _PosMainView(searchController: _searchController);
  }
}

class _NoActiveSessionView extends ConsumerWidget {
  const _NoActiveSessionView({required this.onOpenSession});

  final VoidCallback onOpenSession;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authNotifierProvider).user;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('POS Kasir'),
        centerTitle: true,
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Keluar',
            onPressed: () => ref.read(authNotifierProvider.notifier).logout(),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                children: [
                  const Spacer(flex: 2),
                  Container(
                    width: 100,
                    height: 100,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFF3E0),
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.lock_clock_rounded,
                        size: 52,
                        color: Color(0xFFE65100),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Halo, ${user?.name ?? 'Kasir'}',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Anda belum membuka sesi kasir. Buka sesi terlebih dahulu untuk mulai melayani transaksi.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[600],
                      height: 1.45,
                    ),
                  ),
                  const Spacer(flex: 3),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: onOpenSession,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE65100),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Buka Sesi Kasir',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PosMainView extends ConsumerWidget {
  const _PosMainView({required this.searchController});

  final TextEditingController searchController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productsAsync = ref.watch(productsProvider);
    final cartItems = ref.watch(cartProvider);
    final cartSubtotal = ref.watch(cartSubtotalProvider);
    final promotionsAsync = ref.watch(activePromotionsProvider);

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text('POS Kasir'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.point_of_sale_outlined),
            tooltip: 'Tutup Sesi',
            onPressed: () => context.push('/close-session'),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authNotifierProvider.notifier).logout(),
          ),
        ],
      ),
      drawer: _PosDrawer(user: ref.watch(authNotifierProvider).user),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= _wideLayoutBreakpoint;

          final catalogColumn = _CatalogColumn(
            searchController: searchController,
            productsAsync: productsAsync,
            cartItems: cartItems,
            cartSubtotal: cartSubtotal,
            promotionsAsync: promotionsAsync,
          );

          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: catalogColumn),
                const VerticalDivider(width: 1),
                const SizedBox(
                  width: 360,
                  child: _OrderPanel(),
                ),
              ],
            );
          }

          return Column(
            children: [
              Expanded(child: catalogColumn),
              CartSummaryBar(
                onTap: () => _showCartSheet(context),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showCartSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          minChildSize: 0.4,
          maxChildSize: 0.92,
          expand: false,
          builder: (context, scrollController) {
            return ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              child: Container(
                color: Colors.white,
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: _OrderPanel(scrollController: scrollController),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _CatalogColumn extends ConsumerWidget {
  const _CatalogColumn({
    required this.searchController,
    required this.productsAsync,
    required this.cartItems,
    required this.cartSubtotal,
    required this.promotionsAsync,
  });

  final TextEditingController searchController;
  final AsyncValue<List<dynamic>> productsAsync;
  final List<CartItem> cartItems;
  final int cartSubtotal;
  final AsyncValue<List<PromotionOption>> promotionsAsync;

  Future<void> _refreshCatalog(WidgetRef ref) async {
    ref.invalidate(productsProvider);
    ref.invalidate(categoriesProvider);
    ref.invalidate(activePromotionsProvider);
    await ref.read(cashierSessionProvider.notifier).checkCurrent();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final promotions = promotionsAsync.value ?? const <PromotionOption>[];
    final eligible = eligiblePromotions(cartItems: cartItems, activePromotions: promotions);

    return RefreshIndicator(
      color: const Color(0xFFE65100),
      backgroundColor: Colors.white,
      edgeOffset: 0,
      onRefresh: () => _refreshCatalog(ref),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          // 1. Pencarian Produk
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: searchController,
                decoration: const InputDecoration(
                  hintText: 'Cari produk...',
                  prefixIcon: Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: EdgeInsets.symmetric(vertical: 0),
                ),
                onChanged: (value) => ref.read(productFilterProvider.notifier).update(
                      (state) => state.copyWith(search: value),
                    ),
              ),
            ),
          ),

          // 2. Kategori Chips
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: CategoryChips(),
            ),
          ),

          // 3. Grid Produk
          productsAsync.when(
            loading: () => const SliverFillRemaining(
              hasScrollBody: false,
              child: LoadingView(),
            ),
            error: (error, _) => SliverFillRemaining(
              hasScrollBody: false,
              child: ErrorView(
                message: 'Gagal memuat produk.',
                onRetry: () => _refreshCatalog(ref),
              ),
            ),
            data: (products) {
              if (products.isEmpty) {
                return const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: EmptyStateView(
                      icon: Icons.inventory_2_outlined,
                      title: 'Produk tidak ditemukan',
                    ),
                  ),
                );
              }

              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 170,
                    childAspectRatio: 0.68,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final product = products[index];
                      final qtyInCart = cartItems
                          .where((item) => item.product.id == product.id)
                          .fold(0, (sum, item) => sum + item.quantity);

                      final promo = _findProductPromo(product.id, eligible);

                      return ProductCard(
                        product: product,
                        quantityInCart: qtyInCart,
                        hasPromo: promo != null,
                        promoLabel: promo?.displayValue,
                        onAdd: () {
                          final success = ref.read(cartProvider.notifier).addItem(product);
                          if (!success) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Stok tidak mencukupi.')),
                            );
                          }
                        },
                        onRemove: () => ref.read(cartProvider.notifier).decrementItem(product.id),
                      );
                    },
                    childCount: products.length,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _OrderPanel extends ConsumerWidget {
  const _OrderPanel({this.scrollController});

  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartItems = ref.watch(cartProvider);
    final cartSubtotal = ref.watch(cartSubtotalProvider);
    final promotionsAsync = ref.watch(activePromotionsProvider);

    final promotions = promotionsAsync.value ?? const <PromotionOption>[];
    final eligible = eligiblePromotions(cartItems: cartItems, activePromotions: promotions);
    final totalDiscount = calculateAutoDiscount(cartItems: cartItems, activePromotions: promotions);
    final total = cartSubtotal - totalDiscount;

    return Material(
      color: Colors.white,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Pesanan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE65100),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${cartItems.fold<int>(0, (s, i) => s + i.quantity)} item',
                    style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: cartItems.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Belum ada produk.\nTap produk di sebelah kiri untuk menambahkan.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: Colors.grey[500]),
                      ),
                    ),
                  )
                : ListView.separated(
                    controller: scrollController,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: cartItems.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = cartItems[index];
                      final promo = _findProductPromoForItem(item, eligible);
                      return _OrderPanelTile(item: item, promo: promo);
                    },
                  ),
          ),
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TotalsRow(label: 'Subtotal', value: CurrencyFormatter.format(cartSubtotal)),
                  if (totalDiscount > 0)
                    _TotalsRow(
                      label: 'Hemat Promo',
                      value: '-${CurrencyFormatter.format(totalDiscount)}',
                      color: AppTheme.successColor,
                    ),
                  const SizedBox(height: 4),
                  _TotalsRow(
                    label: 'Total',
                    value: CurrencyFormatter.format(total),
                    bold: true,
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: cartItems.isEmpty
                        ? null
                        : () {
                            if (scrollController != null) Navigator.of(context).pop();
                            context.push('/checkout');
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE65100),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey.shade200,
                      disabledForegroundColor: Colors.grey.shade400,
                      elevation: 1,
                      shadowColor: const Color(0xFFE65100).withOpacity(0.3),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Proses Pembayaran',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderPanelTile extends ConsumerWidget {
  const _OrderPanelTile({required this.item, required this.promo});

  final CartItem item;
  final PromotionOption? promo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          _productThumbnail(item.product.imageUrl),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                Text(
                  CurrencyFormatter.format(item.product.price),
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
                if (promo != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.successColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '🏷️ ${promo!.displayValue}',
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppTheme.successColor),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.remove_circle_outline, size: 20),
                onPressed: () => ref.read(cartProvider.notifier).decrementItem(item.product.id),
              ),
              Text('${item.quantity}', style: const TextStyle(fontWeight: FontWeight.w600)),
              IconButton(
                icon: const Icon(Icons.add_circle_outline, size: 20),
                onPressed: () => ref.read(cartProvider.notifier).addItem(item.product),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Widget _productThumbnail(String? imageUrl, {double size = 44}) {
  return ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: SizedBox(
      width: size,
      height: size,
      child: (imageUrl == null || imageUrl.isEmpty)
          ? _thumbnailPlaceholder(size)
          : Image.network(
              imageUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _thumbnailPlaceholder(size),
            ),
    ),
  );
}

Widget _thumbnailPlaceholder(double size) {
  return Container(
    color: Colors.grey.shade100,
    child: Icon(Icons.fastfood_rounded, size: size * 0.45, color: Colors.grey.shade400),
  );
}

class _TotalsRow extends StatelessWidget {
  const _TotalsRow({required this.label, required this.value, this.bold = false, this.color});

  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: bold ? 15 : 13, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: color)),
          Text(value, style: TextStyle(fontSize: bold ? 15 : 13, fontWeight: bold ? FontWeight.bold : FontWeight.w600, color: color)),
        ],
      ),
    );
  }
}

PromotionOption? _findProductPromo(int productId, List<PromotionOption> eligible) {
  for (final promo in eligible) {
    if (promo.scope == 'product' && promo.productIds.contains(productId)) return promo;
  }
  return null;
}

PromotionOption? _findProductPromoForItem(CartItem item, List<PromotionOption> eligible) {
  return _findProductPromo(item.product.id, eligible);
}

/// Drawer Kasir: Layout tetap sesuai referensi (profil di atas), lebar disamakan dengan owner (280)
class _PosDrawer extends StatelessWidget {
  const _PosDrawer({required this.user});

  final User? user;

  @override
  Widget build(BuildContext context) {
    return Drawer(
      width: 280, // Ukuran lebar pas, identik dengan Drawer Owner di dashboard_shell.dart
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: Avatar & Info Akun Kasir di Bagian Atas
            Container(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: AppTheme.primaryColor,
                    child: Text(
                      (user?.name.isNotEmpty ?? false) ? user!.name[0].toUpperCase() : '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.name ?? '',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          user?.email ?? '',
                          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Daftar Menu Kasir
            ListTile(
              leading: const Icon(Icons.point_of_sale_rounded, color: AppTheme.primaryColor),
              title: const Text('Kasir'),
              onTap: () => Navigator.pop(context),
            ),
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: const Text('Riwayat Transaksi'),
              onTap: () {
                Navigator.pop(context);
                context.push('/order-history');
              },
            ),
            ListTile(
              leading: const Icon(Icons.money_off_rounded),
              title: const Text('Pengeluaran'),
              onTap: () {
                Navigator.pop(context);
                context.push('/expense');
              },
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.print_outlined),
              title: const Text('Pengaturan Printer'),
              subtitle: const Text(
                'Atur printer struk & dapur',
                style: TextStyle(fontSize: 11),
              ),
              onTap: () {
                Navigator.pop(context);
                context.push('/printer-settings');
              },
            ),
          ],
        ),
      ),
    );
  }
}