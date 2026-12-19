import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/async_state_views.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../domain/entities/managed_promotion.dart';
import '../providers/promotion_management_providers.dart';
import '../widgets/promotion_form_dialog.dart';

class PromotionListScreen extends ConsumerWidget {
  const PromotionListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(promotionManagementProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 600;

        return Padding(
          padding: EdgeInsets.all(isMobile ? 12 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // --- Header Responsif ---
              if (isMobile) ...[
                const Text(
                  'Promosi',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Kelola promo diskon untuk transaksi.',
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => showPromotionFormDialog(context),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Tambah Promo'),
                ),
              ] else ...[
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Promosi',
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Kelola promo diskon untuk transaksi.',
                            style: TextStyle(color: Colors.grey, fontSize: 13.5),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => showPromotionFormDialog(context),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Tambah Promo'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),

              // --- Daftar Promosi Container ---
              Expanded(
                child: _buildBody(context, ref, state, isMobile: isMobile),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    PromotionManagementState state, {
    required bool isMobile,
  }) {
    if (state.isLoading && state.items.isEmpty) {
      return _cardContainer(child: const LoadingView());
    }
    if (state.errorMessage != null && state.items.isEmpty) {
      return _cardContainer(
        child: ErrorView(
          message: state.errorMessage!,
          onRetry: () => ref.read(promotionManagementProvider.notifier).load(),
        ),
      );
    }
    if (state.items.isEmpty) {
      return _cardContainer(
        child: const EmptyStateView(
          icon: Icons.local_offer_outlined,
          title: 'Belum ada promo',
          subtitle: "Klik 'Tambah Promo' untuk membuat yang pertama",
        ),
      );
    }

    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: state.items.length,
                separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade200),
                itemBuilder: (context, index) => _PromotionRow(
                  promotion: state.items[index],
                  isMobile: isMobile,
                ),
              ),
            ),
            if (state.lastPage > 1) ...[
              Divider(height: 1, color: Colors.grey.shade200),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      onPressed: state.currentPage > 1
                          ? () => ref
                              .read(promotionManagementProvider.notifier)
                              .load(page: state.currentPage - 1)
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text('${state.currentPage} / ${state.lastPage}'),
                    IconButton(
                      onPressed: state.currentPage < state.lastPage
                          ? () => ref
                              .read(promotionManagementProvider.notifier)
                              .load(page: state.currentPage + 1)
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _cardContainer({required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: child,
    );
  }
}

class _PromotionRow extends ConsumerWidget {
  const _PromotionRow({required this.promotion, required this.isMobile});
  final ManagedPromotion promotion;
  final bool isMobile;
  static final _dateFormat = DateFormat('dd MMM yyyy');

  String _buildDetailsText() {
    final scopeText = promotion.scope == 'order'
        ? 'Seluruh transaksi'
        : '${promotion.productNames.length} produk';
    final dateText =
        '${_dateFormat.format(promotion.startDate)} - ${_dateFormat.format(promotion.endDate)}';

    final extras = <String>[scopeText];
    if (promotion.minPurchase != null && promotion.minPurchase! > 0) {
      extras.add('Min. ${CurrencyFormatter.format(promotion.minPurchase!)}');
    }
    if (promotion.type == 'percentage' &&
        promotion.maxDiscount != null &&
        promotion.maxDiscount! > 0) {
      extras.add('Maks. ${CurrencyFormatter.format(promotion.maxDiscount!)}');
    }
    extras.add(dateText);

    return extras.join(' · ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 14 : 20,
        vertical: isMobile ? 10 : 14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Baris 1: Nama Promo + Badge Diskon di Kiri, Status + Aksi di Ujung Kanan
          Row(
            children: [
              // Bagian Kiri dibungkus Expanded agar mendorong bagian kanan ke tepi ujung kanan
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        promotion.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        promotion.displayValue,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.primaryColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),

              // Bagian Kanan: Status Aktif/Nonaktif + Tombol Edit & Hapus
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (promotion.isCurrentlyActive ? AppTheme.successColor : Colors.grey)
                      .withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  promotion.isCurrentlyActive ? 'Aktif' : 'Nonaktif',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: promotion.isCurrentlyActive ? AppTheme.successColor : Colors.grey,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 19),
                tooltip: 'Edit Promo',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: () => showPromotionFormDialog(context, promotion: promotion),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 19, color: AppTheme.errorColor),
                tooltip: 'Hapus Promo',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: () async {
                  final confirmed = await showConfirmDialog(
                    context,
                    title: 'Hapus Promo?',
                    message: 'Promo "${promotion.name}" akan dihapus permanen.',
                  );
                  if (!confirmed) return;
                  final error = await ref
                      .read(promotionManagementProvider.notifier)
                      .delete(promotion.id);
                  if (error != null && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 4),
          // Baris 2: Subtitle Scope, Min Belanja, Maks Diskon & Tanggal Berlaku Promo
          Text(
            _buildDetailsText(),
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}