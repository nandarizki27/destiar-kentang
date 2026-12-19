import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/async_state_views.dart';
import '../../../order/presentation/providers/checkout_providers.dart';
import '../../../order/presentation/widgets/order_status_badge.dart';
import '../../domain/entities/transaction_log_entry.dart';
import '../providers/transaction_log_providers.dart';

const List<String> _refundReasons = [
  'Produk Cacat',
  'Salah Item',
  'Dibatalkan Pelanggan',
  'Lainnya',
];

class TransactionLogScreen extends ConsumerStatefulWidget {
  const TransactionLogScreen({super.key});

  @override
  ConsumerState<TransactionLogScreen> createState() => _TransactionLogScreenState();
}

class _TransactionLogScreenState extends ConsumerState<TransactionLogScreen> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  DateTimeRange? _dateRange;
  String? _paymentMethod;
  String? _status;
  int? _cashierId;

  TransactionLogEntry? _selectedEntry;

  static final _apiDateFormat = DateFormat('yyyy-MM-dd');

  @override
  void initState() {
    super.initState();
    Future.microtask(() => _fetchInitialData());
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchInitialData() async {
    final todayStr = _apiDateFormat.format(DateTime.now());
    await ref.read(transactionLogProvider.notifier).load(
          page: 1,
          search: null,
          cashierId: null,
          dateFrom: todayStr,
          dateTo: todayStr,
          paymentMethod: null,
          status: null,
        );
  }

  Future<void> _applyFilters({int page = 1}) async {
    final todayStr = _apiDateFormat.format(DateTime.now());
    final from = _dateRange != null ? _apiDateFormat.format(_dateRange!.start) : todayStr;
    final to = _dateRange != null ? _apiDateFormat.format(_dateRange!.end) : todayStr;

    await ref.read(transactionLogProvider.notifier).load(
          page: page,
          search: _searchController.text.trim().isEmpty ? null : _searchController.text.trim(),
          cashierId: _cashierId,
          dateFrom: from,
          dateTo: to,
          paymentMethod: _paymentMethod,
          status: _status,
        );
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () => _applyFilters(page: 1));
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      initialDateRange: _dateRange,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppTheme.primaryColor,
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() => _dateRange = picked);
      _applyFilters(page: 1);
    }
  }

  void _clearDateRange() {
    setState(() => _dateRange = null);
    _applyFilters(page: 1);
  }

  String _formatDateRangeLabel(DateTimeRange? range) {
    if (range == null) {
      return 'Semua Tanggal';
    }

    if (range.start.isAtSameMomentAs(range.end) ||
        (range.start.year == range.end.year &&
            range.start.month == range.end.month &&
            range.start.day == range.end.day)) {
      return DateFormat('d MMM yyyy').format(range.start);
    }

    return '${DateFormat('d MMM').format(range.start)} - ${DateFormat('d MMM yyyy').format(range.end)}';
  }

  void _openDetail(TransactionLogEntry entry, bool isMobile) {
    ref.read(orderDetailProvider(entry.id));

    if (isMobile) {
      showModalBottomSheet(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => DraggableScrollableSheet(
          initialChildSize: 0.85,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          expand: false,
          builder: (context, scrollController) => _DetailPanel(
            entry: entry,
            scrollController: scrollController,
            isSheet: true,
            onClose: () => Navigator.pop(context),
          ),
        ),
      );
    } else {
      setState(() => _selectedEntry = entry);
    }
  }

  Future<void> _confirmAndRefund(TransactionLogEntry entry) async {
    String? selectedReason;
    final noteController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Konfirmasi Refund: ${entry.orderNumber}', style: const TextStyle(fontSize: 16)),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Refund penuh sebesar ${CurrencyFormatter.format(entry.total)}. '
                    '${entry.isCash ? 'Pastikan uang tunai sudah dikembalikan secara fisik ke customer.' : 'Uang akan dikembalikan ke customer lewat Midtrans.'} '
                    'Aksi ini tidak bisa dibatalkan.',
                    style: TextStyle(fontSize: 13, color: Colors.grey[700]),
                  ),
                  const SizedBox(height: 16),
                  const Text('Alasan Refund', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: selectedReason,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      hintText: 'Pilih alasan...',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    items: _refundReasons
                        .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                        .toList(),
                    onChanged: (value) => setDialogState(() => selectedReason = value),
                  ),
                  const SizedBox(height: 16),
                  const Text('Catatan Tambahan (Opsional)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: noteController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'Detail tambahan...',
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: selectedReason == null
                  ? null
                  : () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(backgroundColor: AppTheme.errorColor),
              child: const Text('Ya, Konfirmasi Refund'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    final note = noteController.text.trim();
    final reason = note.isEmpty ? selectedReason : '$selectedReason - $note';

    final errorMessage = await ref.read(transactionLogProvider.notifier).refund(entry.id, reason);

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(errorMessage ?? 'Refund berhasil diproses.')),
    );

    if (errorMessage == null) {
      ref.invalidate(orderDetailProvider(entry.id));

      if (_selectedEntry?.id == entry.id) {
        final refreshedList = ref.read(transactionLogProvider).items;
        TransactionLogEntry? refreshed;
        for (final item in refreshedList) {
          if (item.id == entry.id) {
            refreshed = item;
            break;
          }
        }
        if (refreshed != null) {
          setState(() => _selectedEntry = refreshed);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(transactionLogProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 750;

        return Scaffold(
          backgroundColor: Colors.grey.shade50,
          body: SafeArea(
            child: RefreshIndicator(
              color: AppTheme.primaryColor,
              backgroundColor: Colors.white,
              displacement: 40,
              onRefresh: () => _applyFilters(page: state.currentPage),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.all(isMobile ? 12 : 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Log Transaksi',
                      style: TextStyle(fontSize: isMobile ? 20 : 22, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Lihat dan kelola riwayat transaksi toko Anda.',
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    const SizedBox(height: 14),
                    _buildFilterBar(isMobile),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _buildTableCard(state, isMobile)),
                        if (!isMobile && _selectedEntry != null) ...[
                          const SizedBox(width: 16),
                          SizedBox(
                            width: 380,
                            child: _DetailPanel(
                              entry: _selectedEntry!,
                              isSheet: false,
                              onClose: () => setState(() => _selectedEntry = null),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterBar(bool isMobile) {
    final cashiersAsync = ref.watch(transactionLogCashiersProvider);

    final cashierWidget = cashiersAsync.when(
      loading: () => Container(
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: const Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (_, __) => const SizedBox.shrink(),
      data: (cashiers) => _dropdownFilter<int?>(
        value: _cashierId,
        hintWhenNull: 'Semua Kasir',
        items: {
          null: 'Semua Kasir',
          for (final c in cashiers) c.id: c.name,
        },
        onChanged: (value) {
          setState(() => _cashierId = value);
          _applyFilters(page: 1);
        },
      ),
    );

    final methodWidget = _dropdownFilter<String?>(
      value: _paymentMethod,
      hintWhenNull: 'Semua Metode',
      items: const {null: 'Semua Metode', 'cash': 'Tunai', 'qris': 'QRIS'},
      onChanged: (value) {
        setState(() => _paymentMethod = value);
        _applyFilters(page: 1);
      },
    );

    final statusWidget = _dropdownFilter<String?>(
      value: _status,
      hintWhenNull: 'Semua Status',
      items: const {
        null: 'Semua Status',
        'paid': 'Lunas',
        'pending': 'Menunggu',
        'cancelled': 'Dibatalkan',
        'refunded': 'Dikembalikan',
      },
      onChanged: (value) {
        setState(() => _status = value);
        _applyFilters(page: 1);
      },
    );

    final isCustomDateSelected = _dateRange != null;

    final dateWidget = InkWell(
      onTap: _pickDateRange,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(
            color: isCustomDateSelected ? AppTheme.primaryColor : Colors.grey.shade300,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              Icons.date_range,
              size: 16,
              color: isCustomDateSelected ? AppTheme.primaryColor : Colors.grey.shade600,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _formatDateRangeLabel(_dateRange),
                style: TextStyle(
                  fontSize: 12,
                  color: isCustomDateSelected ? AppTheme.primaryColor : Colors.grey.shade800,
                  fontWeight: isCustomDateSelected ? FontWeight.w600 : FontWeight.normal,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isCustomDateSelected)
              GestureDetector(
                onTap: _clearDateRange,
                child: const Icon(Icons.close, size: 16, color: Colors.grey),
              ),
          ],
        ),
      ),
    );

    if (isMobile) {
      return Column(
        children: [
          TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            decoration: const InputDecoration(
              hintText: 'Cari No. Invoice...',
              prefixIcon: Icon(Icons.search, size: 20),
              isDense: true,
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: cashierWidget),
              const SizedBox(width: 8),
              Expanded(child: methodWidget),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: statusWidget),
              const SizedBox(width: 8),
              Expanded(child: dateWidget),
            ],
          ),
        ],
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 240,
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            decoration: const InputDecoration(
              hintText: 'Cari No. Invoice...',
              prefixIcon: Icon(Icons.search, size: 20),
              isDense: true,
              filled: true,
              fillColor: Colors.white,
            ),
          ),
        ),
        SizedBox(width: 150, child: cashierWidget),
        SizedBox(width: 140, child: methodWidget),
        SizedBox(width: 140, child: statusWidget),
        SizedBox(width: 180, child: dateWidget),
      ],
    );
  }

  Widget _dropdownFilter<T>({
    required T value,
    required String hintWhenNull,
    required Map<T, String> items,
    required ValueChanged<T> onChanged,
  }) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(8),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          style: const TextStyle(fontSize: 12, color: Colors.black87),
          items: items.entries
              .map(
                (e) => DropdownMenuItem<T>(
                  value: e.key,
                  child: Text(
                    e.value,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (v) => onChanged(v as T),
        ),
      ),
    );
  }

  Widget _buildTableCard(TransactionLogState state, bool isMobile) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!isMobile) ...[
            _buildTableHeader(),
            const Divider(height: 1),
          ],
          _buildTableBody(state, isMobile),
          if (state.status == TransactionLogStatus.loaded && state.items.isNotEmpty) ...[
            const Divider(height: 1),
            _buildPagination(state, isMobile),
          ],
        ],
      ),
    );
  }

  Widget _buildTableHeader() {
    const style = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.black54);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: const [
          Expanded(flex: 3, child: Text('NO. INVOICE', style: style)),
          Expanded(flex: 3, child: Text('WAKTU & KASIR', style: style)),
          Expanded(flex: 2, child: Text('TOTAL', style: style, textAlign: TextAlign.right)),
          Expanded(flex: 2, child: Text('METODE', style: style, textAlign: TextAlign.center)),
          Expanded(flex: 2, child: Text('STATUS', style: style, textAlign: TextAlign.center)),
          Expanded(flex: 3, child: Text('AKSI', style: style, textAlign: TextAlign.right)),
        ],
      ),
    );
  }

  Widget _buildTableBody(TransactionLogState state, bool isMobile) {
    switch (state.status) {
      case TransactionLogStatus.initial:
      case TransactionLogStatus.loading:
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: CircularProgressIndicator()),
        );
      case TransactionLogStatus.error:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 36),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(state.errorMessage ?? 'Gagal memuat log transaksi.'),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => _applyFilters(page: 1),
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
          ),
        );
      case TransactionLogStatus.loaded:
        if (state.items.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: Text('Tidak ada transaksi untuk filter ini.')),
          );
        }
        return ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(vertical: isMobile ? 6 : 0),
          itemCount: state.items.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final entry = state.items[index];
            return isMobile
                ? _buildMobileCard(entry, state.isRefunding)
                : _buildDesktopRow(entry, state.isRefunding);
          },
        );
    }
  }

  Widget _buildMobileCard(TransactionLogEntry entry, bool isRefunding) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  entry.orderNumber,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              OrderStatusBadge(status: entry.status),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '${DateFormat('dd MMM yyyy, HH:mm').format(entry.createdAt.toLocal())}${entry.cashierName != null ? ' • ${entry.cashierName}' : ''}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  entry.isCash ? 'Tunai' : 'QRIS',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                CurrencyFormatter.format(entry.total),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: AppTheme.primaryColor,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton(
                    onPressed: () => _openDetail(entry, true),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      visualDensity: VisualDensity.compact,
                      minimumSize: Size.zero,
                    ),
                    child: const Text('Detail', style: TextStyle(fontSize: 12)),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    onPressed: entry.isRefundable && !isRefunding ? () => _confirmAndRefund(entry) : null,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      visualDensity: VisualDensity.compact,
                      minimumSize: Size.zero,
                      foregroundColor: AppTheme.errorColor,
                      side: BorderSide(
                        color: entry.isRefundable ? AppTheme.errorColor : Colors.grey.shade300,
                      ),
                    ),
                    child: const Text('Refund', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopRow(TransactionLogEntry entry, bool isRefunding) {
    final isSelected = _selectedEntry?.id == entry.id;

    return Container(
      color: isSelected ? AppTheme.primaryColor.withOpacity(0.05) : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 3,
            child: Text(entry.orderNumber, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          ),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat('dd MMM yyyy, HH:mm').format(entry.createdAt.toLocal()),
                  style: const TextStyle(fontSize: 12.5),
                ),
                if (entry.cashierName != null)
                  Text(entry.cashierName!, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              CurrencyFormatter.format(entry.total),
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(entry.isCash ? 'Tunai' : 'QRIS', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
          ),
          Expanded(
            flex: 2,
            child: Center(child: OrderStatusBadge(status: entry.status)),
          ),
          Expanded(
            flex: 3,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: () => _openDetail(entry, false),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    minimumSize: Size.zero,
                  ),
                  child: const Text('Detail', style: TextStyle(fontSize: 12.5)),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: entry.isRefundable && !isRefunding ? () => _confirmAndRefund(entry) : null,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    minimumSize: Size.zero,
                    foregroundColor: AppTheme.errorColor,
                    side: BorderSide(color: entry.isRefundable ? AppTheme.errorColor : Colors.grey.shade300),
                  ),
                  child: const Text('Refund', style: TextStyle(fontSize: 12.5)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPagination(TransactionLogState state, bool isMobile) {
    return Container(
      color: Colors.white,
      padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 16, vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton(
            onPressed: state.hasPreviousPage
                ? () => _applyFilters(page: state.currentPage - 1)
                : null,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: state.hasPreviousPage ? Colors.black87 : Colors.grey.shade400,
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.chevron_left, size: 18),
                SizedBox(width: 4),
                Text('Prev', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          Text(
            'Hal ${state.currentPage} / ${state.lastPage}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black87),
          ),
          TextButton(
            onPressed: state.hasNextPage
                ? () => _applyFilters(page: state.currentPage + 1)
                : null,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: state.hasNextPage ? const Color(0xFFE65100) : Colors.grey.shade400,
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Next', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                SizedBox(width: 4),
                Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailPanel extends ConsumerWidget {
  const _DetailPanel({
    required this.entry,
    this.scrollController,
    required this.isSheet,
    required this.onClose,
  });

  final TransactionLogEntry entry;
  final ScrollController? scrollController;
  final bool isSheet;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orderAsync = ref.watch(orderDetailProvider(entry.id));

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: isSheet ? null : Border.all(color: Colors.grey.shade200),
      ),
      padding: const EdgeInsets.all(20),
      child: SingleChildScrollView(
        controller: scrollController,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Detail Transaksi', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: onClose,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(entry.orderNumber, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 2),
            Text(
              DateFormat('dd MMMM yyyy, HH:mm').format(entry.createdAt.toLocal()),
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
            const SizedBox(height: 6),
            OrderStatusBadge(status: entry.status),

            if (entry.isRefunded && (entry.refundReason != null || entry.refundedAt != null)) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.purple.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.purple.shade100),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Info Refund',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.purple.shade700),
                    ),
                    const SizedBox(height: 6),
                    if (entry.refundedAt != null)
                      Text(
                        'Direfund pada ${DateFormat('dd MMM yyyy, HH:mm').format(entry.refundedAt!.toLocal())}',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    if (entry.refundReason != null) ...[
                      const SizedBox(height: 4),
                      Text(entry.refundReason!, style: const TextStyle(fontSize: 12.5)),
                    ],
                  ],
                ),
              ),
            ],

            const Divider(height: 28),
            orderAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 36),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Column(
                    children: [
                      const Text('Gagal memuat rincian item.', style: TextStyle(fontSize: 13)),
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: () => ref.invalidate(orderDetailProvider(entry.id)),
                        child: const Text('Coba Lagi'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (order) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final item in order.items) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text('${item.productName} x${item.quantity}', style: const TextStyle(fontSize: 13.5)),
                          ),
                          Text(CurrencyFormatter.format(item.subtotal), style: const TextStyle(fontSize: 13.5)),
                        ],
                      ),
                    ),
                  ],
                  const Divider(height: 24),
                  _detailRow('Subtotal', CurrencyFormatter.format(order.subtotal)),
                  if (order.discount > 0) ...[
                    const SizedBox(height: 6),
                    _detailRow(
                      'Diskon${order.promotionName != null ? ' (${order.promotionName})' : ''}',
                      '-${CurrencyFormatter.format(order.discount)}',
                      valueColor: AppTheme.successColor,
                    ),
                  ],
                  const Divider(height: 24),
                  _detailRow('Total', CurrencyFormatter.format(order.total), bold: true),
                  const SizedBox(height: 6),
                  _detailRow('Metode Pembayaran', order.isCash ? 'Tunai' : 'QRIS'),
                  if (order.isCash && order.isPaid) ...[
                    const SizedBox(height: 6),
                    _detailRow('Dibayar', CurrencyFormatter.format(order.paidAmount ?? 0)),
                    const SizedBox(height: 6),
                    _detailRow('Kembalian', CurrencyFormatter.format(order.changeAmount ?? 0)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value, {bool bold = false, Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: bold ? 15 : 13, fontWeight: bold ? FontWeight.bold : null)),
        Text(
          value,
          style: TextStyle(
            fontSize: bold ? 15 : 13,
            fontWeight: bold ? FontWeight.bold : FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}