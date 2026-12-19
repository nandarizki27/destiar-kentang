import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/async_state_views.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../printer_settings/presentation/providers/printer_providers.dart';
import '../../domain/entities/order.dart';
import '../providers/checkout_providers.dart';
import '../widgets/order_status_badge.dart';

class OrderHistoryDetailScreen extends ConsumerStatefulWidget {
  const OrderHistoryDetailScreen({super.key, required this.orderId});

  final int orderId;

  @override
  ConsumerState<OrderHistoryDetailScreen> createState() => _OrderHistoryDetailScreenState();
}

class _OrderHistoryDetailScreenState extends ConsumerState<OrderHistoryDetailScreen> {
  bool _isRefunding = false;

  Future<void> _handleRefresh() async {
    ref.invalidate(orderDetailProvider(widget.orderId));
    await ref.read(orderDetailProvider(widget.orderId).future);
  }

  Future<void> _confirmAndRefund(OrderEntity order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Refund Transaksi'),
        content: Text(
          'Refund penuh sebesar ${CurrencyFormatter.format(order.total)} untuk order '
          '${order.orderNumber}?\n\n'
          '${order.isCash ? 'Pastikan kamu sudah mengembalikan uang tunai secara fisik ke customer sebelum menekan tombol ini.' : 'Uang akan dikembalikan ke customer lewat Midtrans.'} '
          'Aksi ini tidak bisa dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.errorColor),
            child: const Text('Ya, Refund'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isRefunding = true);

    try {
      await ref.read(orderRepositoryProvider).refund(widget.orderId);
      ref.invalidate(orderDetailProvider(widget.orderId));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Refund berhasil diproses.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _isRefunding = false);
    }
  }

  Future<void> _handleCancelOrder(OrderEntity order) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Batalkan Pesanan?',
      message: 'Pesanan ${order.orderNumber} akan dibatalkan permanen.',
      confirmLabel: 'Ya, Batalkan',
    );
    if (!confirmed) return;

    try {
      await ref.read(orderRepositoryProvider).cancelOrder(order.id);
      ref.invalidate(orderDetailProvider(widget.orderId));
      ref.invalidate(orderHistoryProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pesanan berhasil dibatalkan.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membatalkan pesanan: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final orderAsync = ref.watch(orderDetailProvider(widget.orderId));
    final isOwner = ref.watch(authNotifierProvider).user?.isOwner ?? false;
    final config = ref.watch(printerConfigProvider);

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text('Detail Transaksi'),
        centerTitle: true,
      ),
      body: orderAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => RefreshIndicator(
          color: AppTheme.primaryColor,
          onRefresh: _handleRefresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.7,
              child: ErrorView(
                message: 'Gagal memuat detail transaksi.',
                onRetry: () => ref.invalidate(orderDetailProvider(widget.orderId)),
              ),
            ),
          ),
        ),
        data: (order) {
          final queueText = (order.isPaid && order.queueNumber != null)
              ? '#${order.queueNumber}'
              : '#-';

          // Waktu bayar jika paid, atau waktu pembuatan jika pending/batal
          final displayDate = (order.isPaid ? order.paidAt : null) ?? order.createdAt;

          return RefreshIndicator(
            color: AppTheme.primaryColor,
            onRefresh: _handleRefresh,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Kartu Header Transaksi
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Baris 1: Invoice & Status Badge
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                order.orderNumber,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            OrderStatusBadge(status: order.status),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Baris 2: Tanggal & Antrean Badge
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              displayDate != null
                                  ? DateFormat('dd MMMM yyyy, HH:mm').format(displayDate.toLocal())
                                  : '-',
                              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF3E0),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'Antrean $queueText',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFE65100),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Kartu Rincian Item & Pembayaran
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final item in order.items) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text('${item.productName} x${item.quantity}', style: const TextStyle(fontSize: 14)),
                              ),
                              Text(CurrencyFormatter.format(item.subtotal), style: const TextStyle(fontSize: 14)),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                        const Divider(height: 24),
                        _row('Subtotal', CurrencyFormatter.format(order.subtotal)),
                        if (order.discount > 0) ...[
                          const SizedBox(height: 6),
                          _row(
                            'Diskon${order.promotionName != null ? ' (${order.promotionName})' : ''}',
                            '-${CurrencyFormatter.format(order.discount)}',
                            valueColor: AppTheme.successColor,
                          ),
                        ],
                        const Divider(height: 24),
                        _row('Total', CurrencyFormatter.format(order.total), bold: true),
                        const SizedBox(height: 6),
                        _row('Metode Bayar', order.isCash ? 'Tunai' : 'QRIS'),
                        if (order.isCash && order.isPaid) ...[
                          const SizedBox(height: 6),
                          _row('Dibayar', CurrencyFormatter.format(order.paidAmount ?? 0)),
                          const SizedBox(height: 6),
                          _row('Kembalian', CurrencyFormatter.format(order.changeAmount ?? 0)),
                        ],
                      ],
                    ),
                  ),

                  // Aksi untuk Pesanan Pending
                  if (order.status == 'pending') ...[
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: () => context.push('/qris-payment/${order.id}'),
                      icon: const Icon(Icons.qr_code),
                      label: const Text('Buka Layar Pembayaran QRIS'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue.shade700,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => _handleCancelOrder(order),
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('Batalkan Pesanan Ini'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ],

                  // Aksi untuk Pesanan Paid (Cetak Struk)
                  if (order.isPaid) ...[
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: () async {
                        if (!config.hasPrinter1) {
                          context.push('/printer-settings');
                          return;
                        }
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Mencetak struk #${order.orderNumber}...')),
                        );
                        await ref.read(printJobProvider.notifier).printAllReceipts(order);
                      },
                      icon: const Icon(Icons.print_outlined),
                      label: const Text('Cetak Struk Transaksi'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ],

                  // Tombol Refund untuk Owner
                  if (isOwner && order.isPaid) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _isRefunding ? null : () => _confirmAndRefund(order),
                      icon: _isRefunding
                          ? const SizedBox(
                              height: 16,
                              width: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.replay_circle_filled_outlined),
                      label: Text(_isRefunding ? 'Memproses Refund...' : 'Refund Transaksi Ini'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.errorColor,
                        side: const BorderSide(color: AppTheme.errorColor),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false, Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: bold ? 16 : 14, fontWeight: bold ? FontWeight.bold : null)),
        Text(
          value,
          style: TextStyle(
            fontSize: bold ? 16 : 14,
            fontWeight: bold ? FontWeight.bold : FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}