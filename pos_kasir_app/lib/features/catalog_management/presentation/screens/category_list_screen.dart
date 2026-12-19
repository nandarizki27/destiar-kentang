import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/async_state_views.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../domain/entities/managed_category.dart';
import '../providers/category_management_providers.dart';
import '../widgets/category_form_dialog.dart';

class CategoryListScreen extends ConsumerWidget {
  const CategoryListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(categoryManagementProvider);
    final notifier = ref.read(categoryManagementProvider.notifier);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 600;

        return Padding(
          padding: EdgeInsets.all(isMobile ? 12 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // --- Header Responsif ---
              if (isMobile) ...[
                const Text(
                  'Kategori',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Kelola kategori produk toko Anda.',
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => showCategoryFormDialog(context),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Tambah Kategori'),
                ),
              ] else ...[
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Kategori', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                          Text('Kelola kategori produk toko Anda.', style: TextStyle(color: Colors.grey)),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => showCategoryFormDialog(context),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Tambah Kategori'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),

              // --- Pencarian Kategori (Style Log Transaksi) ---
              TextField(
                onChanged: notifier.setSearch,
                decoration: const InputDecoration(
                  hintText: 'Cari kategori...',
                  prefixIcon: Icon(Icons.search, size: 20),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
              const SizedBox(height: 16),

              // --- Kontainer Daftar Kategori ---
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

  Widget _buildBody(BuildContext context, WidgetRef ref, CategoryManagementState state) {
    if (state.isLoading && state.items.isEmpty) return const LoadingView();
    if (state.errorMessage != null && state.items.isEmpty) {
      return ErrorView(
        message: state.errorMessage!,
        onRetry: () => ref.read(categoryManagementProvider.notifier).load(),
      );
    }
    if (state.items.isEmpty) {
      return const EmptyStateView(
        icon: Icons.category_outlined,
        title: 'Belum ada kategori',
        subtitle: "Klik 'Tambah Kategori' untuk membuat yang pertama",
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 4),
            itemCount: state.items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) => _CategoryRow(category: state.items[index]),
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
                      ? () => ref.read(categoryManagementProvider.notifier).load(page: state.currentPage - 1)
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('${state.currentPage} / ${state.lastPage}'),
                IconButton(
                  onPressed: state.currentPage < state.lastPage
                      ? () => ref.read(categoryManagementProvider.notifier).load(page: state.currentPage + 1)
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

class _CategoryRow extends ConsumerWidget {
  const _CategoryRow({required this.category});

  final ManagedCategory category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          // Nama kategori dan info jumlah produk
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  category.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                ),
                const SizedBox(height: 3),
                Text(
                  '${category.productCount} produk',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Status Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: (category.isActive ? AppTheme.successColor : Colors.grey).withOpacity(0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              category.isActive ? 'Aktif' : 'Nonaktif',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: category.isActive ? AppTheme.successColor : Colors.grey,
              ),
            ),
          ),
          const SizedBox(width: 6),

          // Tombol Edit
          IconButton(
            icon: const Icon(Icons.edit_outlined, size: 19),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: () => showCategoryFormDialog(context, category: category),
          ),

          // Tombol Hapus
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 19, color: AppTheme.errorColor),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: () async {
              final confirmed = await showConfirmDialog(
                context,
                title: 'Hapus Kategori?',
                message: 'Kategori "${category.name}" akan dihapus permanen.',
              );
              if (!confirmed) return;

              final error = await ref.read(categoryManagementProvider.notifier).delete(category.id);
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