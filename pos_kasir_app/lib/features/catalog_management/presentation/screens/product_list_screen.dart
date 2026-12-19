import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/async_state_views.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../domain/entities/managed_product.dart';
import '../providers/category_management_providers.dart';
import '../providers/product_management_providers.dart';
import '../widgets/product_form_dialog.dart';

class ProductListScreen extends ConsumerWidget {
  const ProductListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(productManagementProvider);
    final notifier = ref.read(productManagementProvider.notifier);
    final categoriesState = ref.watch(categoryManagementProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 600;

        // Widget Dropdown Kategori dengan style persis Log Transaksi
        final categoryDropdownWidget = Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(8),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int?>(
              value: state.categoryId,
              isExpanded: true,
              style: const TextStyle(fontSize: 12, color: Colors.black87),
              hint: const Text(
                'Semua Kategori',
                style: TextStyle(fontSize: 12, color: Colors.black87),
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Semua Kategori', overflow: TextOverflow.ellipsis),
                ),
                for (final cat in categoriesState.items)
                  DropdownMenuItem<int?>(
                    value: cat.id,
                    child: Text(cat.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: notifier.setCategoryFilter,
            ),
          ),
        );

        // Widget Pencarian dengan style persis Log Transaksi
        final searchWidget = TextField(
          onChanged: notifier.setSearch,
          decoration: const InputDecoration(
            hintText: 'Cari produk...',
            prefixIcon: Icon(Icons.search, size: 20),
            isDense: true,
            filled: true,
            fillColor: Colors.white,
          ),
        );

        return Padding(
          padding: EdgeInsets.all(isMobile ? 12 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // --- Header (Judul & Tombol Tambah Produk) ---
              if (isMobile) ...[
                const Text(
                  'Produk',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Kelola katalog produk toko Anda.',
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => showProductFormDialog(context),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Tambah Produk'),
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text('Produk', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                          Text('Kelola katalog produk toko Anda.', style: TextStyle(color: Colors.grey)),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => showProductFormDialog(context),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Tambah Produk'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),

              // --- Filter & Pencarian ---
              if (isMobile) ...[
                searchWidget,
                const SizedBox(height: 8),
                categoryDropdownWidget,
              ] else ...[
                Row(
                  children: [
                    Expanded(flex: 2, child: searchWidget),
                    const SizedBox(width: 12),
                    Expanded(child: categoryDropdownWidget),
                  ],
                ),
              ],
              const SizedBox(height: 16),

              // --- Daftar Produk (Body) ---
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: _buildBody(context, ref, state),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, WidgetRef ref, ProductManagementState state) {
    if (state.isLoading && state.items.isEmpty) return const LoadingView();
    if (state.errorMessage != null && state.items.isEmpty) {
      return ErrorView(
        message: state.errorMessage!,
        onRetry: () => ref.read(productManagementProvider.notifier).load(),
      );
    }
    if (state.items.isEmpty) {
      return const EmptyStateView(
        icon: Icons.inventory_2_outlined,
        title: 'Belum ada produk',
        subtitle: "Klik 'Tambah Produk' untuk membuat yang pertama",
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 4),
            itemCount: state.items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) => _ProductRow(product: state.items[index]),
          ),
        ),
        if (state.lastPage > 1)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: state.currentPage > 1
                      ? () => ref.read(productManagementProvider.notifier).load(page: state.currentPage - 1)
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('${state.currentPage} / ${state.lastPage}'),
                IconButton(
                  onPressed: state.currentPage < state.lastPage
                      ? () => ref.read(productManagementProvider.notifier).load(page: state.currentPage + 1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ProductRow extends ConsumerWidget {
  const _ProductRow({required this.product});

  final ManagedProduct product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(8),
        ),
        clipBehavior: Clip.antiAlias,
        child: product.imageUrl != null
            ? Image.network(
                product.imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(Icons.fastfood_outlined),
              )
            : const Icon(Icons.fastfood_outlined, color: Colors.grey),
      ),
      title: Text(
        product.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '${product.categoryName ?? '-'} · ${CurrencyFormatter.format(product.price)} · Stok: ${product.stockQuantity}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      isThreeLine: false,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (product.isLowStock)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.warningColor.withOpacity(0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'Menipis',
                style: TextStyle(
                  fontSize: 10,
                  color: AppTheme.warningColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.edit_outlined, size: 20),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () => showProductFormDialog(context, product: product),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 20, color: AppTheme.errorColor),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () async {
              final confirmed = await showConfirmDialog(
                context,
                title: 'Hapus Produk?',
                message: 'Produk "${product.name}" akan dihapus permanen.',
              );
              if (!confirmed) return;

              final error = await ref.read(productManagementProvider.notifier).delete(product.id);
              if (error != null && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
              }
            },
          ),
        ],
      ),
    );
  }
}