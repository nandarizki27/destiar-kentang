import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/async_state_views.dart';
import '../../domain/entities/report_entities.dart';
import '../providers/report_providers.dart';
import '../utils/report_export_helper.dart';
import '../widgets/cashier_dropdown_filter.dart';
import '../widgets/date_range_filter.dart';
import '../widgets/sales_trend_chart.dart';

class ReportScreen extends ConsumerWidget {
  const ReportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(reportProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 800;

        return RefreshIndicator(
          color: AppTheme.primaryColor,
          onRefresh: () => ref.read(reportProvider.notifier).refresh(),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(isMobile ? 12 : 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header Atas
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Laporan',
                      style: TextStyle(
                        fontSize: isMobile ? 20 : 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Ringkasan performa penjualan dan kasir.',
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Filter Waktu + Dropdown Kasir + Export Buttons
                if (isMobile) ...[
                  const DateRangeFilter(),
                  const SizedBox(height: 10),
                  const CashierDropdownFilter(),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: state.data == null
                              ? null
                              : () {
                                  ReportExportHelper.exportFullReportPdf(
                                    data: state.data!,
                                    dateRangeTitle: state.preset.name,
                                  );
                                },
                          icon: const Icon(Icons.print_outlined, size: 16),
                          label: const Text('Cetak (PDF)', style: TextStyle(fontSize: 12)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: state.data == null
                              ? null
                              : () {
                                  ReportExportHelper.exportToExcel(
                                    data: state.data!,
                                    dateRangeTitle: state.preset.name,
                                  );
                                },
                          icon: const Icon(Icons.table_chart_outlined, size: 16, color: Color(0xFFE65100)),
                          label: const Text('Ekspor (Excel)', style: TextStyle(fontSize: 12, color: Color(0xFFE65100))),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            visualDensity: VisualDensity.compact,
                            side: const BorderSide(color: Color(0xFFFFCC80)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  Row(
                    children: [
                      const DateRangeFilter(),
                      const SizedBox(width: 12),
                      const CashierDropdownFilter(),
                      const Spacer(),
                      OutlinedButton.icon(
                        onPressed: state.data == null
                            ? null
                            : () {
                                ReportExportHelper.exportFullReportPdf(
                                  data: state.data!,
                                  dateRangeTitle: state.preset.name,
                                );
                              },
                        icon: const Icon(Icons.print_outlined, size: 18),
                        label: const Text('Cetak Laporan (PDF)', style: TextStyle(fontSize: 13)),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          backgroundColor: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: state.data == null
                            ? null
                            : () {
                                ReportExportHelper.exportToExcel(
                                  data: state.data!,
                                  dateRangeTitle: state.preset.name,
                                );
                              },
                        icon: const Icon(Icons.table_chart_outlined, size: 18, color: Color(0xFFE65100)),
                        label: const Text('Ekspor Data (Excel)', style: TextStyle(fontSize: 13, color: Color(0xFFE65100))),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: Color(0xFFFFCC80)),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),

                // Konten Laporan
                if (state.isLoading && state.data == null)
                  const Padding(padding: EdgeInsets.only(top: 60), child: LoadingView())
                else if (state.errorMessage != null && state.data == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: ErrorView(
                      message: state.errorMessage!,
                      onRetry: () => ref.read(reportProvider.notifier).refresh(),
                    ),
                  )
                else if (state.data != null)
                  _ReportContent(data: state.data!, isMobile: isMobile),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ReportContent extends StatelessWidget {
  const _ReportContent({required this.data, required this.isMobile});

  final ReportData data;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildMetricCards(),
        const SizedBox(height: 20),
        if (isMobile) ...[
          _SectionCard(
            title: 'Tren Penjualan',
            child: SalesTrendChart(data: data.trend),
          ),
          const SizedBox(height: 16),
          _TopProductsSection(products: data.topProducts),
        ] else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 6,
                child: _SectionCard(
                  title: 'Tren Penjualan',
                  child: SalesTrendChart(data: data.trend),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 4,
                child: _TopProductsSection(products: data.topProducts),
              ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        _CashierPerformanceTable(
          cashiers: data.byCashier,
          isMobile: isMobile,
        ),
      ],
    );
  }

  Widget _buildMetricCards() {
    final cards = [
      _MetricCard(
        icon: Icons.payments_outlined,
        iconBg: const Color(0xFFE8F5E9),
        iconColor: const Color(0xFF2E7D32),
        value: CurrencyFormatter.format(data.summary.totalRevenue),
        label: 'Total Pendapatan',
      ),
      _MetricCard(
        icon: Icons.wallet_outlined,
        iconBg: const Color(0xFFE3F2FD),
        iconColor: const Color(0xFF1976D2),
        value: CurrencyFormatter.format(data.summary.totalOpeningBalance),
        label: 'Total Modal Awal',
      ),
      _MetricCard(
        icon: Icons.remove_circle_outline,
        iconBg: const Color(0xFFFFEBEE),
        iconColor: const Color(0xFFE53935),
        value: CurrencyFormatter.format(data.summary.totalExpenses),
        label: 'Total Pengeluaran',
        hasIndicator: true,
      ),
      _MetricCard(
        icon: Icons.shopping_cart_outlined,
        iconBg: const Color(0xFFE1F5FE),
        iconColor: const Color(0xFF0288D1),
        value: '${data.summary.totalTransactions} Transaksi',
        label: 'Total Transaksi / ${data.summary.totalItemsSold} Item',
      ),
    ];

    if (isMobile) {
      return Column(
        children: cards.map((c) => Padding(padding: const EdgeInsets.only(bottom: 10), child: c)).toList(),
      );
    }

    return Row(
      children: cards.map((c) => Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: c))).toList(),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.value,
    required this.label,
    this.hasIndicator = false,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String value;
  final String label;
  final bool hasIndicator;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Flexible(
                child: Text(
                  value,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (hasIndicator) ...[
                const SizedBox(width: 4),
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(color: Color(0xFFE53935), shape: BoxShape.circle),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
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
          Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _TopProductsSection extends StatelessWidget {
  const _TopProductsSection({required this.products});

  final List<TopProduct> products;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: 'Produk Terlaris (Toko)',
      child: products.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: EmptyStateView(icon: Icons.inventory_2_outlined, title: 'Belum ada data produk'),
            )
          : Column(
              children: [
                for (final product in products.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF3E0),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Center(
                            child: Text(
                              '${product.rank}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFE65100),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                product.productName,
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text('${product.totalQuantity} item', style: TextStyle(fontSize: 11.5, color: Colors.grey[600])),
                            ],
                          ),
                        ),
                        Text(
                          CurrencyFormatter.format(product.totalRevenue),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _CashierPerformanceTable extends StatefulWidget {
  const _CashierPerformanceTable({required this.cashiers, required this.isMobile});

  final List<CashierPerformance> cashiers;
  final bool isMobile;

  @override
  State<_CashierPerformanceTable> createState() => _CashierPerformanceTableState();
}

class _CashierPerformanceTableState extends State<_CashierPerformanceTable> {
  int _currentPage = 1;
  static const int _pageSize = 5;

  @override
  void didUpdateWidget(covariant _CashierPerformanceTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cashiers != widget.cashiers) {
      setState(() {
        _currentPage = 1;
      });
    }
  }

  void _showDetailSlideOver(BuildContext context, CashierPerformance cashier) {
    if (widget.isMobile) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => DraggableScrollableSheet(
          initialChildSize: 0.88,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          expand: false,
          builder: (ctx, scrollController) => _CashierDetailContent(
            cashier: cashier,
            scrollController: scrollController,
          ),
        ),
      );
    } else {
      showGeneralDialog(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Dismiss',
        barrierColor: Colors.black.withOpacity(0.35),
        transitionDuration: const Duration(milliseconds: 250),
        pageBuilder: (context, anim1, anim2) {
          return Align(
            alignment: Alignment.centerRight,
            child: Material(
              color: Colors.white,
              elevation: 16,
              child: SizedBox(
                width: 450,
                height: double.infinity,
                child: _CashierDetailContent(cashier: cashier),
              ),
            ),
          );
        },
        transitionBuilder: (context, anim1, anim2, child) {
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(1, 0),
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: anim1, curve: Curves.easeOutCubic)),
            child: child,
          );
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalItems = widget.cashiers.length;
    final totalPages = (totalItems / _pageSize).ceil();
    final startIndex = (_currentPage - 1) * _pageSize;
    final endIndex = (startIndex + _pageSize > totalItems) ? totalItems : startIndex + _pageSize;
    final pagedCashiers = totalItems > 0 ? widget.cashiers.sublist(startIndex, endIndex) : <CashierPerformance>[];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: widget.isMobile
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Performa Kasir & Sesi Shift',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      if (totalItems > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Menampilkan ${startIndex + 1}-$endIndex dari $totalItems sesi',
                          style: TextStyle(fontSize: 11.5, color: Colors.grey[600]),
                        ),
                      ],
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Performa Kasir & Sesi Shift',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      if (totalItems > 0)
                        Text(
                          'Menampilkan ${startIndex + 1}-$endIndex dari $totalItems sesi',
                          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                        ),
                    ],
                  ),
          ),
          const Divider(height: 1),
          if (widget.cashiers.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: EmptyStateView(icon: Icons.people_outline, title: 'Belum ada sesi kasir yang ditutup'),
            )
          else if (widget.isMobile) ...[
            for (final c in pagedCashiers) _buildMobileCard(context, c),
          ] else ...[
            _buildTableHeader(),
            const Divider(height: 1),
            for (final c in pagedCashiers) _buildDesktopRow(context, c),
          ],

          if (totalPages > 1) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Halaman $_currentPage dari $totalPages',
                    style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                  ),
                  Row(
                    children: [
                      OutlinedButton(
                        onPressed: _currentPage > 1
                            ? () {
                                setState(() {
                                  _currentPage--;
                                });
                              }
                            : null,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          visualDensity: VisualDensity.compact,
                          minimumSize: Size.zero,
                        ),
                        child: const Text('Sebelumnya', style: TextStyle(fontSize: 12)),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: _currentPage < totalPages
                            ? () {
                                setState(() {
                                  _currentPage++;
                                });
                              }
                            : null,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          visualDensity: VisualDensity.compact,
                          minimumSize: Size.zero,
                        ),
                        child: const Text('Selanjutnya', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTableHeader() {
    const style = TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.black54);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(
        children: const [
          Expanded(flex: 3, child: Text('Kasir', style: style)),
          Expanded(flex: 3, child: Text('Sesi Operasional', style: style)),
          Expanded(flex: 2, child: Text('Modal Awal', style: style)),
          Expanded(flex: 2, child: Text('Penjualan Tunai', style: style)),
          Expanded(flex: 2, child: Text('Penjualan QRIS', style: style)),
          Expanded(flex: 2, child: Text('Total Pendapatan', style: style)),
          Expanded(flex: 2, child: Text('Pengeluaran', style: style)),
          Expanded(flex: 2, child: Text('Laba Bersih', style: style)),
          Expanded(flex: 2, child: Text('Total Transaksi', style: style, textAlign: TextAlign.center)),
          Expanded(flex: 2, child: Text('Aksi', style: style, textAlign: TextAlign.right)),
        ],
      ),
    );
  }

  Widget _buildDesktopRow(BuildContext context, CashierPerformance c) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Row(
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: const Color(0xFFFFEBEE),
                  child: Text(
                    c.cashierName.isNotEmpty ? c.cashierName[0].toUpperCase() : '?',
                    style: const TextStyle(fontSize: 11, color: Color(0xFFE53935), fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        c.cashierName,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (c.branchName != null && c.branchName!.isNotEmpty)
                        Text(
                          c.branchName!,
                          style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              c.shiftName,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.3),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(CurrencyFormatter.format(c.openingBalance), style: const TextStyle(fontSize: 13)),
          ),
          Expanded(
            flex: 2,
            child: Text(
              CurrencyFormatter.format(c.cashSales),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              CurrencyFormatter.format(c.qrisSales),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF1976D2)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              CurrencyFormatter.format(c.totalRevenue),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              CurrencyFormatter.format(c.expenses),
              style: const TextStyle(fontSize: 13, color: Color(0xFFE53935)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              CurrencyFormatter.format(c.netProfit),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF2E7D32)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              '${c.totalTransactions}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: () => _showDetailSlideOver(context, c),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  visualDensity: VisualDensity.compact,
                  minimumSize: Size.zero,
                ),
                child: const Text('Detail', style: TextStyle(fontSize: 12)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileCard(BuildContext context, CashierPerformance c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey.shade100)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: const Color(0xFFFFEBEE),
                      child: Text(
                        c.cashierName.isNotEmpty ? c.cashierName[0].toUpperCase() : '?',
                        style: const TextStyle(fontSize: 12, color: Color(0xFFE53935), fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.cashierName,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (c.branchName != null && c.branchName!.isNotEmpty)
                            Text(
                              c.branchName!,
                              style: TextStyle(fontSize: 11.5, color: Colors.grey[600]),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton(
                onPressed: () => _showDetailSlideOver(context, c),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  visualDensity: VisualDensity.compact,
                  minimumSize: Size.zero,
                ),
                child: const Text('Detail', style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(4)),
            child: Text(
              c.shiftName.replaceAll('\n', ' '),
              style: TextStyle(fontSize: 11, color: Colors.grey[700]),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Pendapatan: ${CurrencyFormatter.format(c.totalRevenue)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              Text('Laba: ${CurrencyFormatter.format(c.netProfit)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF2E7D32))),
            ],
          ),
        ],
      ),
    );
  }
}

class _CashierDetailContent extends StatelessWidget {
  const _CashierDetailContent({required this.cashier, this.scrollController});

  final CashierPerformance cashier;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    // Menghitung Kas Seharusnya (Modal Awal + Penjualan Tunai - Pengeluaran)
    final expectedCash = cashier.openingBalance + cashier.cashSales - cashier.expenses;
    final cashDifference = cashier.finalCashBalance - expectedCash;

    String diffLabel = 'Pas (Rp 0)';
    Color diffColor = const Color(0xFF2E7D32);
    if (cashDifference > 0) {
      diffLabel = 'Lebih (+${CurrencyFormatter.format(cashDifference)})';
      diffColor = const Color(0xFF1565C0);
    } else if (cashDifference < 0) {
      diffLabel = 'Kurang (-${CurrencyFormatter.format(cashDifference.abs())})';
      diffColor = AppTheme.errorColor;
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cashier.branchName != null && cashier.branchName!.isNotEmpty
                            ? 'Detail Kasir: ${cashier.cashierName} (${cashier.branchName})'
                            : 'Detail Kasir: ${cashier.cashierName}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        cashier.shiftName.replaceAll('\n', ' '),
                        style: TextStyle(fontSize: 11.5, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),

            Expanded(
              child: ScrollConfiguration(
                behavior: const _NoThumbScrollBehavior(),
                child: SingleChildScrollView(
                  controller: scrollController,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Ringkasan Rekonsiliasi Kas',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _reconcileBox(
                              'Modal Awal',
                              CurrencyFormatter.format(cashier.openingBalance),
                              const Color(0xFFF8F9FA),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _reconcileBox(
                              'Penjualan Tunai',
                              CurrencyFormatter.format(cashier.cashSales),
                              const Color(0xFFFFF3E0),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _reconcileBox(
                              'Penjualan QRIS',
                              CurrencyFormatter.format(cashier.qrisSales),
                              const Color(0xFFE8F5E9),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _reconcileBox(
                              'Pengeluaran Kas',
                              CurrencyFormatter.format(cashier.expenses),
                              const Color(0xFFFBE9E7),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _reconcileBox(
                              'Kas Seharusnya (Sistem)',
                              CurrencyFormatter.format(expectedCash),
                              const Color(0xFFE8F5E9),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _reconcileBox(
                              'Total Kas Akhir (Fisik Aktual)',
                              CurrencyFormatter.format(cashier.finalCashBalance),
                              const Color(0xFFEDE7F6),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _reconcileBox(
                              'Selisih Kas',
                              diffLabel,
                              const Color(0xFFFFFDE7),
                              textColor: diffColor,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _reconcileBox(
                              'Laba Bersih',
                              CurrencyFormatter.format(cashier.netProfit),
                              const Color(0xFFE8F5E9),
                              textColor: const Color(0xFF2E7D32),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 22),

                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF3E0),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Icon(
                              Icons.receipt_long_outlined,
                              size: 15,
                              color: Color(0xFFE65100),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'Rincian Pengeluaran Kas Kecil',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (cashier.expenseItems.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            'Tidak ada pengeluaran pada sesi ini.',
                            style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                          ),
                        )
                      else
                        for (final exp in cashier.expenseItems)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(exp.title, style: const TextStyle(fontSize: 12.5)),
                                Text(
                                  CurrencyFormatter.format(exp.amount),
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                      const SizedBox(height: 22),

                      const Text(
                        'Produk Terlaris Kasir Ini',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      if (cashier.cashierTopProducts.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            'Belum ada data produk terjual.',
                            style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                          ),
                        )
                      else
                        for (final prod in cashier.cashierTopProducts)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Container(
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF3E0),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Center(
                                    child: Text(
                                      '${prod.rank}',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFFE65100),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        prod.productName,
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        '${prod.totalQuantity} item',
                                        style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  CurrencyFormatter.format(prod.totalRevenue),
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),

                      // ==========================================
                      // TAMBAHAN: Menampilkan Catatan Tutup Sesi
                      // ==========================================
                      if (cashier.note != null && cashier.note!.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        const Text(
                          'Catatan Tutup Sesi Kasir',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: Text(
                            cashier.note!,
                            style: const TextStyle(fontSize: 12.5, color: Colors.black87),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  ReportExportHelper.exportCashierSessionPdf(cashier);
                },
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text(
                  'Unduh PDF',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE65100),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _reconcileBox(String label, String value, Color bgColor, {Color? textColor}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: Colors.grey[700])),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoThumbScrollBehavior extends ScrollBehavior {
  const _NoThumbScrollBehavior();

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    return child;
  }
}