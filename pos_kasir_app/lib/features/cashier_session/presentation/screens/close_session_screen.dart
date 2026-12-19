import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/printing/esc_pos_formatter.dart';
import '../../../../core/printing/printer_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../printer_settings/presentation/providers/printer_providers.dart';
import '../../domain/entities/cashier_session.dart';
import '../providers/cashier_session_providers.dart';

class CloseSessionScreen extends ConsumerStatefulWidget {
  const CloseSessionScreen({super.key});

  @override
  ConsumerState<CloseSessionScreen> createState() => _CloseSessionScreenState();
}

class _CloseSessionScreenState extends ConsumerState<CloseSessionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _balanceController = TextEditingController();
  final _noteController = TextEditingController();

  CashierSessionSummary? _summary;
  bool _summaryLoading = true;
  String? _summaryError;
  bool _showExpenseDetails = false;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  @override
  void dispose() {
    _balanceController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  /// Mengambil nilai integer murni dari input teks Kas Fisik Aktual (selalu >= 0)
  int get _actualCashBalance {
    final digitsOnly = _balanceController.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.isEmpty) return 0;
    return int.tryParse(digitsOnly) ?? 0;
  }

  /// Jika Kas Seharusnya >= 0, otomatis isi sesuai Kas Seharusnya.
  /// Jika Kas Seharusnya < 0 (minus), otomatis isi 0 karena uang fisik di laci minimal Rp 0.
  int _getClampedExpectedBalance(int expectedBalance) {
    return expectedBalance < 0 ? 0 : expectedBalance;
  }

  /// Menghitung selisih kas:
  /// - Jika Kas Seharusnya >= 0 (normal): actual - expected
  /// - Jika Kas Seharusnya < 0 (defisit/talangan): actual + expected
  int get _cashDifference {
    final expected = _summary?.expectedBalance ?? 0;
    final actual = _actualCashBalance;
    return expected < 0 ? (actual + expected) : (actual - expected);
  }

  String _formatNumberOnly(int value) {
    return CurrencyFormatter.format(value).replaceAll('Rp', '').trim();
  }

  Future<void> _loadSummary() async {
    setState(() {
      _summaryLoading = true;
      _summaryError = null;
    });
    try {
      final notifier = ref.read(cashierSessionProvider.notifier);
      final summary = await notifier.fetchSessionSummary();
      if (mounted) {
        setState(() {
          _summary = summary;
          _summaryLoading = false;
          if (summary != null) {
            final initialPhysicalCash = _getClampedExpectedBalance(summary.expectedBalance);
            _balanceController.text = _formatNumberOnly(initialPhysicalCash);
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _summaryLoading = false;
          _summaryError = 'Gagal memuat ringkasan sesi.';
        });
      }
    }
  }

  void _resetToExpectedBalance() {
    if (_summary == null) return;
    setState(() {
      final targetBalance = _getClampedExpectedBalance(_summary!.expectedBalance);
      _balanceController.text = _formatNumberOnly(targetBalance);
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    if (_summary == null) return;

    final closingBalance = _actualCashBalance;
    final note = _noteController.text.trim();
    final currentSession = ref.read(cashierSessionProvider).session;

    _showResultDialog(
      summary: _summary!,
      session: currentSession,
      closingBalance: closingBalance,
      note: note,
    );
  }

  Future<void> _printClosingReport({
    required CashierSessionSummary summary,
    required CashierSession? session,
    required int closingBalance,
    required int difference,
    required String note,
    required String cashierName,
    required String openedTimeStr,
    required String closedTimeStr,
  }) async {
    final config = ref.read(printerConfigProvider);
    if (!config.hasPrinter1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Printer 1 (Struk) belum dikonfigurasi.')),
      );
      return;
    }

    final user = ref.read(authNotifierProvider).user;
    final storeName = user?.storeName ?? 'VECTRA POS';
    final branchName = user?.branchName ?? '';

    final bytes = EscPosFormatter.closeSessionReceipt(
      storeName: storeName,
      branchName: branchName,
      cashierName: cashierName,
      openedAt: openedTimeStr,
      closedAt: closedTimeStr,
      openingBalance: summary.openingBalance,
      cashSales: summary.cashSales,
      qrisSales: summary.qrisSales,
      totalExpenses: summary.totalExpenses,
      expectedBalance: summary.expectedBalance,
      actualBalance: closingBalance,
      difference: difference,
      note: note.isNotEmpty ? note : null,
    );

    final service = ref.read(printer1ServiceProvider);
    if (!service.isConnected || service.connectedDevice?.address != config.printer1Address) {
      final connected = await service.connect(
        PrinterDevice(name: config.printer1Name ?? 'Printer 1', address: config.printer1Address!),
      );
      if (!connected) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Gagal menghubungkan printer.')),
          );
        }
        return;
      }
    }

    final res = await service.printBytes(bytes);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.success ? 'Laporan berhasil dicetak!' : 'Gagal mencetak laporan.')),
      );
    }
  }

  void _showResultDialog({
    required CashierSessionSummary summary,
    required CashierSession? session,
    required int closingBalance,
    required String note,
  }) {
    final user = ref.read(authNotifierProvider).user;
    final cashierName = user?.name ?? 'Kasir';
    final df = DateFormat('dd MMM yyyy, HH:mm');

    final openedTimeStr = session?.openedAt != null ? '${df.format(session!.openedAt!.toLocal())} WIB' : '-';
    final closedTimeStr = '${df.format(DateTime.now())} WIB';

    final expected = summary.expectedBalance;
    final isDeficit = expected < 0;
    final diff = _cashDifference;

    String diffLabel = 'Pas (Rp 0)';
    Color diffColor = const Color(0xFF2E7D32);
    if (diff > 0) {
      diffLabel = 'Lebih (+${CurrencyFormatter.format(diff)})';
      diffColor = const Color(0xFF1565C0);
    } else if (diff < 0) {
      diffLabel = isDeficit
          ? 'Talangan (-${CurrencyFormatter.format(diff.abs())})'
          : 'Kurang (-${CurrencyFormatter.format(diff.abs())})';
      diffColor = AppTheme.errorColor;
    }

    bool isClosing = false;

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Dialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Konfirmasi Tutup Sesi',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close_rounded, size: 22, color: Colors.grey.shade600),
                          tooltip: 'Batal',
                          onPressed: isClosing ? null : () => Navigator.pop(dialogCtx),
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.grey.shade100,
                            padding: const EdgeInsets.all(6),
                            minimumSize: const Size(32, 32),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(height: 1),
                    const SizedBox(height: 16),

                    _dialogSectionTitle('Informasi Sesi & Waktu'),
                    const SizedBox(height: 8),
                    _dialogRow('Kasir', cashierName),
                    _dialogRow('Buka', openedTimeStr),
                    _dialogRow('Tutup', closedTimeStr),
                    const SizedBox(height: 14),
                    Divider(height: 1, color: Colors.grey.shade200),
                    const SizedBox(height: 14),

                    _dialogSectionTitle('Rincian Arus Kas Laci (Tunai)'),
                    const SizedBox(height: 8),
                    _dialogRow('Modal Awal', CurrencyFormatter.format(summary.openingBalance)),
                    _dialogRow('Pendapatan Tunai', '+ ${CurrencyFormatter.format(summary.cashSales)}'),
                    _dialogRow(
                      'Pengeluaran Kas',
                      '- ${CurrencyFormatter.format(summary.totalExpenses)}',
                      valueColor: const Color(0xFFC62828),
                    ),
                    const SizedBox(height: 14),
                    Divider(height: 1, color: Colors.grey.shade200),
                    const SizedBox(height: 14),

                    _dialogSectionTitle('Rekonsiliasi Kas Fisik'),
                    const SizedBox(height: 8),
                    _dialogRow(
                      'Kas Seharusnya (Sistem)',
                      CurrencyFormatter.format(expected),
                      valueColor: isDeficit ? const Color(0xFFC62828) : null,
                    ),
                    _dialogRow('Kas Fisik Aktual (Laci)', CurrencyFormatter.format(closingBalance), isBold: true),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: diffColor.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: diffColor.withOpacity(0.25)),
                      ),
                      child: _dialogRow(
                        isDeficit && diff < 0 ? 'Status Defisit Kas' : 'Selisih Kas',
                        diffLabel,
                        valueColor: diffColor,
                        isBold: true,
                      ),
                    ),

                    const SizedBox(height: 14),
                    Divider(height: 1, color: Colors.grey.shade200),
                    const SizedBox(height: 14),

                    _dialogSectionTitle('Informasi Non-Tunai & Omzet'),
                    const SizedBox(height: 8),
                    _dialogRow('Pendapatan QRIS (Rekening)', CurrencyFormatter.format(summary.qrisSales)),
                    _dialogRow(
                      'Total Pendapatan (Tunai + QRIS)',
                      CurrencyFormatter.format(summary.totalSales),
                      isBold: true,
                      valueColor: const Color(0xFFE65100),
                    ),

                    if (note.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _dialogSectionTitle('Catatan Kasir'),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFBF8F5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFFCC80)),
                        ),
                        child: Text(
                          note,
                          style: const TextStyle(fontSize: 13, color: Colors.black87),
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),

                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: isClosing
                                ? null
                                : () => _printClosingReport(
                                      summary: summary,
                                      session: session,
                                      closingBalance: closingBalance,
                                      difference: diff,
                                      note: note,
                                      cashierName: cashierName,
                                      openedTimeStr: openedTimeStr,
                                      closedTimeStr: closedTimeStr,
                                    ),
                            icon: const Icon(Icons.print_outlined, size: 18),
                            label: const Text('Cetak Struk', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.grey.shade800,
                              side: BorderSide(color: Colors.grey.shade300),
                              backgroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: isClosing
                                ? null
                                : () async {
                                    setDialogState(() => isClosing = true);

                                    final success = await ref.read(cashierSessionProvider.notifier).close(
                                          closingBalance: closingBalance,
                                          note: note,
                                        );

                                    if (!mounted) return;

                                    if (success) {
                                      Navigator.pop(dialogCtx);
                                      context.go('/pos');
                                    } else {
                                      setDialogState(() => isClosing = false);
                                      final err = ref.read(cashierSessionProvider).errorMessage;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(err ?? 'Gagal menutup sesi kasir.')),
                                      );
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFD32F2F),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: isClosing
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Text(
                                    'Simpan & Tutup',
                                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dialogSectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.bold,
        color: Colors.grey.shade800,
        letterSpacing: 0.2,
      ),
    );
  }

  Widget _dialogRow(String label, String value, {Color? valueColor, bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
              color: valueColor ?? Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(cashierSessionProvider);
    final isLoading = state.status == CashierSessionStatus.loading;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: const Text(
          'Tutup Sesi Kasir',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        surfaceTintColor: Colors.transparent,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: Colors.grey.shade200, height: 1),
        ),
      ),
      body: SafeArea(
        child: _summaryLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFFE65100)),
              )
            : _summaryError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.error_outline_rounded, size: 48, color: Colors.red.shade400),
                          const SizedBox(height: 12),
                          Text(
                            _summaryError!,
                            style: const TextStyle(color: AppTheme.errorColor, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: _loadSummary,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Coba Lagi'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFE65100),
                              side: const BorderSide(color: Color(0xFFE65100)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final isMobile = constraints.maxWidth < 680;

                      // Menyembunyikan scrollbar di semua perangkat & memastikan 1 kolom terpusat yang proporsional
                      return ScrollConfiguration(
                        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                        child: SingleChildScrollView(
                          padding: EdgeInsets.symmetric(
                            horizontal: isMobile ? 16 : 24,
                            vertical: isMobile ? 14 : 16,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 900),
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    _buildSummaryCard(isMobile: isMobile),
                                    const SizedBox(height: 12),
                                    _buildReconciliationCard(isMobile: isMobile, isLoading: isLoading),
                                    const SizedBox(height: 12),
                                    _buildNoteInput(isLoading),
                                    const SizedBox(height: 14),
                                    if (state.errorMessage != null) ...[
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: AppTheme.errorColor.withOpacity(0.08),
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: AppTheme.errorColor.withOpacity(0.3)),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.error_outline, color: AppTheme.errorColor, size: 20),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                state.errorMessage!,
                                                style: const TextStyle(color: AppTheme.errorColor, fontSize: 13),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                    ],
                                    SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton.icon(
                                        onPressed: isLoading ? null : _submit,
                                        icon: isLoading
                                            ? const SizedBox.shrink()
                                            : const Icon(Icons.lock_outline_rounded, size: 19, color: Colors.white),
                                        label: isLoading
                                            ? const SizedBox(
                                                height: 20,
                                                width: 20,
                                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                              )
                                            : const Text(
                                                'Tutup Sesi Kasir',
                                                style: TextStyle(
                                                  fontSize: 15,
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  letterSpacing: 0.3,
                                                ),
                                              ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFFD32F2F),
                                          foregroundColor: Colors.white,
                                          elevation: 0,
                                          padding: const EdgeInsets.symmetric(vertical: 15),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
                    },
                  ),
      ),
    );
  }

  Widget _buildSummaryCard({required bool isMobile}) {
    if (_summary == null) return const SizedBox.shrink();

    final hasExpenses = _summary!.expenses.isNotEmpty;

    // Urutan: 1. Modal Awal, 2. Pendapatan Tunai, 3. Pendapatan QRIS, 4. Pengeluaran Kas
    final cards = [
      _buildStatCard(
        icon: Icons.account_balance_wallet_outlined,
        iconBg: const Color(0xFFE8F5E9),
        iconColor: const Color(0xFF2E7D32),
        title: 'Modal Awal',
        value: CurrencyFormatter.format(_summary!.openingBalance),
        valueColor: const Color(0xFF1B5E20),
        subtitle: 'Saldo awal laci kasir',
      ),
      _buildStatCard(
        icon: Icons.payments_outlined,
        iconBg: const Color(0xFFE3F2FD),
        iconColor: const Color(0xFF1976D2),
        title: 'Pendapatan Tunai',
        value: CurrencyFormatter.format(_summary!.cashSales),
        valueColor: const Color(0xFF1565C0),
        subtitle: 'Uang tunai masuk laci',
      ),
      _buildStatCard(
        icon: Icons.qr_code_2_rounded,
        iconBg: const Color(0xFFF3E5F5),
        iconColor: const Color(0xFF6A1B9A),
        title: 'Pendapatan QRIS',
        value: CurrencyFormatter.format(_summary!.qrisSales),
        valueColor: const Color(0xFF4A148C),
        subtitle: 'Non-tunai (Masuk rekening)',
      ),
      _buildStatCard(
        icon: Icons.remove_circle_outline,
        iconBg: const Color(0xFFFFF3E0),
        iconColor: const Color(0xFFE65100),
        title: 'Pengeluaran Kas',
        value: CurrencyFormatter.format(_summary!.totalExpenses),
        valueColor: const Color(0xFFD84315),
        subtitle: hasExpenses
            ? (_showExpenseDetails
                ? 'Sembunyikan (${_summary!.expenses.length} item)'
                : 'Lihat rincian (${_summary!.expenses.length} item)')
            : 'Tidak ada pengeluaran',
        isHighlighted: _showExpenseDetails && hasExpenses,
        onTap: hasExpenses ? () => setState(() => _showExpenseDetails = !_showExpenseDetails) : null,
      ),
    ];

    return Container(
      padding: EdgeInsets.all(isMobile ? 14 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header dengan Total Omzet di pinggir kanan
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Ringkasan Transaksi Sesi',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.black87),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0xFFFFCC80)),
                ),
                child: Text(
                  'Total Omzet: ${CurrencyFormatter.format(_summary!.totalSales)}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFE65100),
                  ),
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1),
          ),
          if (isMobile)
            Column(
              children: [
                Row(
                  children: [
                    Expanded(child: cards[0]),
                    const SizedBox(width: 10),
                    Expanded(child: cards[1]),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: cards[2]),
                    const SizedBox(width: 10),
                    Expanded(child: cards[3]),
                  ],
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(child: cards[0]),
                const SizedBox(width: 10),
                Expanded(child: cards[1]),
                const SizedBox(width: 10),
                Expanded(child: cards[2]),
                const SizedBox(width: 10),
                Expanded(child: cards[3]),
              ],
            ),
          if (_showExpenseDetails && hasExpenses) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBFB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFCDD2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Rincian Pengeluaran Laci Kasir:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFC62828)),
                  ),
                  const SizedBox(height: 6),
                  for (final exp in _summary!.expenses)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          const Icon(Icons.circle, size: 6, color: Color(0xFFE53935)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              exp.description,
                              style: const TextStyle(fontSize: 13, color: Colors.black87),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '- ${CurrencyFormatter.format(exp.amount)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFD32F2F),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String value,
    required Color valueColor,
    required String subtitle,
    bool isHighlighted = false,
    VoidCallback? onTap,
  }) {
    return Material(
      color: isHighlighted ? const Color(0xFFFFF8F6) : const Color(0xFFFAFAFA),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isHighlighted ? const Color(0xFFFFAB91) : Colors.grey.shade200,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(icon, size: 15, color: iconColor),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (onTap != null)
                    Icon(
                      _showExpenseDetails ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: const Color(0xFFE65100),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: valueColor),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: onTap != null ? const Color(0xFFE65100) : Colors.grey.shade500,
                  fontWeight: onTap != null ? FontWeight.w600 : FontWeight.normal,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Kartu terpadu: menampilkan Kas Seharusnya, Input Kas Fisik Aktual, dan Selisih Real-time
  Widget _buildReconciliationCard({required bool isMobile, required bool isLoading}) {
    final expected = _summary?.expectedBalance ?? 0;
    final isDeficit = expected < 0;
    final targetPhysical = _getClampedExpectedBalance(expected);
    final actual = _actualCashBalance;
    final diff = _cashDifference;

    Color statusColor = const Color(0xFF2E7D32);
    Color statusBgColor = const Color(0xFFE8F5E9);
    IconData statusIcon = Icons.check_circle_outline_rounded;
    String statusTitle = 'Kas Sesuai (Pas)';
    String statusValue = 'Rp 0';
    String? statusSubtitle;

    if (diff > 0) {
      statusColor = const Color(0xFF1565C0);
      statusBgColor = const Color(0xFFE3F2FD);
      statusIcon = Icons.trending_up_rounded;
      statusTitle = 'Selisih Lebih (+)';
      statusValue = '+ ${CurrencyFormatter.format(diff)}';
    } else if (diff < 0) {
      statusColor = const Color(0xFFC62828);
      statusBgColor = const Color(0xFFFFEBEE);
      statusIcon = Icons.warning_amber_rounded;
      statusTitle = isDeficit ? 'Defisit Kas / Dana Talangan (-)' : 'Selisih Kurang (-)';
      statusValue = '- ${CurrencyFormatter.format(diff.abs())}';
      if (isDeficit) {
        statusSubtitle = 'Pengeluaran melebihi uang laci. Perlu diganti (reimburse) oleh owner.';
      }
    }

    return Container(
      padding: EdgeInsets.all(isMobile ? 14 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Rekonsiliasi Kas Laci (Tunai)',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.black87),
          ),
          const SizedBox(height: 2),
          Text(
            'Hitung uang tunai fisik di dalam laci kasir dan sesuaikan jika terdapat perbedaan.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 12),

          // Baris 1: Kas Seharusnya menurut sistem
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FA),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Kas Seharusnya (Sistem)',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black87),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Modal Awal + Pendapatan Tunai - Pengeluaran Kas',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  CurrencyFormatter.format(expected),
                  style: TextStyle(
                    fontSize: isMobile ? 17 : 19,
                    fontWeight: FontWeight.bold,
                    color: isDeficit ? const Color(0xFFC62828) : const Color(0xFF2E7D32),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Baris 2: Input Kas Fisik Aktual
          TextFormField(
            controller: _balanceController,
            enabled: !isLoading,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              _ThousandsSeparatorInputFormatter(),
            ],
            onChanged: (_) => setState(() {}),
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return 'Masukkan jumlah kas fisik aktual di laci';
              }
              return null;
            },
            style: TextStyle(
              fontSize: isMobile ? 18 : 20,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
            decoration: InputDecoration(
              labelText: 'Kas Fisik Aktual (Uang Tunai di Laci)',
              labelStyle: TextStyle(
                color: Colors.grey.shade800,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
              prefixText: 'Rp ',
              prefixStyle: TextStyle(
                fontSize: isMobile ? 18 : 20,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
              suffixIcon: actual != targetPhysical
                  ? Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: TextButton.icon(
                        onPressed: _resetToExpectedBalance,
                        icon: const Icon(Icons.restart_alt_rounded, size: 18),
                        label: Text(
                          isDeficit ? 'Reset (Rp 0)' : 'Samakan',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFE65100),
                        ),
                      ),
                    )
                  : Icon(Icons.edit_outlined, color: Colors.grey.shade500, size: 19),
              filled: true,
              fillColor: const Color(0xFFFBF8F5),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFFFCC80)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFFFCC80), width: 1.2),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE65100), width: 1.8),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Baris 3: Indikator Selisih Kas Real-Time
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: statusBgColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: statusColor.withOpacity(0.3)),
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
                          Icon(statusIcon, color: statusColor, size: 19),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              statusTitle,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      statusValue,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
                if (statusSubtitle != null) ...[
                  const SizedBox(height: 3),
                  Padding(
                    padding: const EdgeInsets.only(left: 27),
                    child: Text(
                      statusSubtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: statusColor.withOpacity(0.9),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoteInput(bool isLoading) {
    final expected = _summary?.expectedBalance ?? 0;
    final isDeficit = expected < 0;
    final diff = _cashDifference;

    String labelText = 'Catatan (Opsional)';
    String hintText = 'Misal: Kas sesuai, diserahkan ke shift berikutnya, dll.';

    if (isDeficit && diff < 0) {
      labelText = 'Catatan Dana Talangan (Disarankan)';
      hintText = 'Contoh: Kurang ${CurrencyFormatter.format(diff.abs())} pakai uang kasir untuk beli gas (diganti owner)...';
    } else if (diff != 0) {
      labelText = 'Catatan Selisih Kas (Disarankan)';
      hintText = 'Jelaskan alasan selisih uang tunai di laci...';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            labelText,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Colors.grey.shade800,
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _noteController,
            enabled: !isLoading,
            minLines: 1,
            maxLines: 2,
            style: const TextStyle(fontSize: 13.5, color: Colors.black87),
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
              filled: true,
              fillColor: const Color(0xFFF8F9FA),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE65100), width: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Formatter otomatis untuk memberikan titik pemisah ribuan (contoh: 24.000) saat mengetik
class _ThousandsSeparatorInputFormatter extends TextInputFormatter {
  static final NumberFormat _formatter = NumberFormat.decimalPattern('id');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.isEmpty) {
      return newValue.copyWith(text: '');
    }

    final digitsOnly = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final number = int.tryParse(digitsOnly);
    if (number == null) return oldValue;

    final newString = _formatter.format(number);
    return TextEditingValue(
      text: newString,
      selection: TextSelection.collapsed(offset: newString.length),
    );
  }
}