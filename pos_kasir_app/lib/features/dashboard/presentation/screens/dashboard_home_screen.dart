import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/async_state_views.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/dashboard_overview.dart';
import '../providers/dashboard_providers.dart';
import '../widgets/cashier_bar_chart.dart';

class DashboardHomeScreen extends ConsumerWidget {
  const DashboardHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authNotifierProvider).user;
    final overviewAsync = ref.watch(dashboardOverviewProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 900;

        return RefreshIndicator(
          color: AppTheme.primaryColor,
          onRefresh: () => ref.refresh(dashboardOverviewProvider.future),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(isMobile ? 14 : 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Sapaan
                Text(
                  'Halo, ${user?.name ?? 'Owner'}',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text('Ringkasan bisnis Anda hari ini.', style: TextStyle(color: Colors.grey[600], fontSize: 13)),
                const SizedBox(height: 20),

                overviewAsync.when(
                  loading: () => const Padding(padding: EdgeInsets.only(top: 60), child: LoadingView()),
                  error: (error, _) => Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: ErrorView(
                      message: 'Gagal memuat ringkasan dashboard.',
                      onRetry: () => ref.invalidate(dashboardOverviewProvider),
                    ),
                  ),
                  data: (overview) => _OverviewContent(overview: overview, isMobile: isMobile),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _OverviewContent extends StatelessWidget {
  const _OverviewContent({required this.overview, required this.isMobile});

  final DashboardOverview overview;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _build8MetricCards(),
        const SizedBox(height: 20),
        if (isMobile) ...[
          _buildChartCard(),
          const SizedBox(height: 16),
          _buildStockCard(),
        ] else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 7, child: _buildChartCard()),
              const SizedBox(width: 16),
              Expanded(flex: 3, child: _buildStockCard()),
            ],
          ),
        ],
      ],
    );
  }

  Widget _build8MetricCards() {
    final t = overview.today;

    final cards = [
      _MetricTile(
        icon: Icons.payments_outlined,
        iconBg: const Color(0xFFE8F5E9),
        iconColor: const Color(0xFF2E7D32),
        label: 'Total Penjualan',
        value: CurrencyFormatter.format(t.totalRevenue),
      ),
      _MetricTile(
        icon: Icons.point_of_sale_outlined,
        iconBg: const Color(0xFFFFEBEE),
        iconColor: const Color(0xFFE53935),
        label: 'Pendapatan Tunai',
        value: CurrencyFormatter.format(t.cashRevenue),
      ),
      _MetricTile(
        icon: Icons.qr_code_2_rounded,
        iconBg: const Color(0xFFE1F5FE),
        iconColor: const Color(0xFF0288D1),
        label: 'Pendapatan QRIS',
        value: CurrencyFormatter.format(t.qrisRevenue),
      ),
      _MetricTile(
        icon: Icons.account_balance_wallet_outlined,
        iconBg: const Color(0xFFF3E5F5),
        iconColor: const Color(0xFF8E24AA),
        label: 'Modal Awal',
        value: CurrencyFormatter.format(t.totalOpeningBalance),
      ),
      _MetricTile(
        icon: Icons.wallet_outlined,
        iconBg: const Color(0xFFFFEBEE),
        iconColor: const Color(0xFFE53935),
        label: 'Pengeluaran',
        value: CurrencyFormatter.format(t.totalExpenses),
      ),
      _MetricTile(
        icon: Icons.receipt_long_outlined,
        iconBg: const Color(0xFFE8F5E9),
        iconColor: const Color(0xFF2E7D32),
        label: 'Jumlah Transaksi',
        value: '${t.totalTransactions}',
      ),
      _MetricTile(
        icon: Icons.trending_up_rounded,
        iconBg: const Color(0xFFE1F5FE),
        iconColor: const Color(0xFF0288D1),
        label: 'Laba Bersih',
        value: CurrencyFormatter.format(t.netProfit),
      ),
      _MetricTile(
        icon: Icons.person_outline,
        iconBg: const Color(0xFFEDE7F6),
        iconColor: const Color(0xFF5E35B1),
        label: 'Sesi Kasir Aktif',
        value: '${overview.activeCashierSessions}',
      ),
    ];

    if (isMobile) {
      return GridView.count(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.25,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: cards,
      );
    }

    return Column(
      children: [
        Row(
          children: cards.sublist(0, 4).map((c) => Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: c))).toList(),
        ),
        const SizedBox(height: 12),
        Row(
          children: cards.sublist(4, 8).map((c) => Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: c))).toList(),
        ),
      ],
    );
  }

  Widget _buildChartCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pendapatan, Pengeluaran & Laba Kasir Hari Ini',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),
          CashierBarChart(data: overview.cashierStats),
        ],
      ),
    );
  }

  Widget _buildStockCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Stok Menipis', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          if (overview.lowStockProducts.isEmpty)
            const SizedBox(
              height: 220,
              child: Center(
                child: EmptyStateView(
                  icon: Icons.check_circle_outline,
                  title: 'Semua stok aman',
                  subtitle: 'Tidak ada produk yang stoknya menipis',
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: overview.lowStockProducts.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = overview.lowStockProducts[index];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.warning_amber_rounded, color: AppTheme.warningColor),
                  title: Text(item.productName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  trailing: Text(
                    'Sisa ${item.quantity} (min. ${item.minStockAlert})',
                    style: const TextStyle(color: AppTheme.warningColor, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(height: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}