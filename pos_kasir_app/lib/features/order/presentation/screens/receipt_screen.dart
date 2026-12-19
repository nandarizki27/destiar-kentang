import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/async_state_views.dart';
import '../../../printer_settings/presentation/providers/printer_providers.dart';
import '../providers/checkout_providers.dart';

/// Hilangkan tampilan scrollbar bawaan browser di Web / Desktop
class NoScrollbarBehavior extends ScrollBehavior {
  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    return child;
  }
}

class ReceiptScreen extends ConsumerStatefulWidget {
  const ReceiptScreen({super.key, required this.orderId});

  final int orderId;

  @override
  ConsumerState<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends ConsumerState<ReceiptScreen> {
  @override
  void initState() {
    super.initState();
    // Invalidate agar data order terbaru (nomor antrean & paid_at) selalu dimuat ulang dari server
    Future.microtask(() {
      ref.invalidate(orderDetailProvider(widget.orderId));
    });
  }

  @override
  Widget build(BuildContext context) {
    final orderAsync = ref.watch(orderDetailProvider(widget.orderId));
    final config = ref.watch(printerConfigProvider);
    final printState = ref.watch(printJobProvider);
    final printNotifier = ref.read(printJobProvider.notifier);

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text('Struk Transaksi'),
        centerTitle: true,
        automaticallyImplyLeading: false,
      ),
      body: orderAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(
          message: 'Gagal memuat struk.',
          onRetry: () => ref.invalidate(orderDetailProvider(widget.orderId)),
        ),
        data: (order) {
          final df = DateFormat('dd/MM/yyyy HH:mm');
          // Mengambil waktu pembayaran riil pelanggan (paidAt), fallback ke createdAt jika belum ada
          final paymentTime = order.paidAt ?? order.payment?.paidAt ?? order.createdAt;
          final orderTime = paymentTime != null ? df.format(paymentTime.toLocal()) : '-';

          final isPrinting = printState.status == PrintJobStatus.connecting ||
              printState.status == PrintJobStatus.printing;

          return ScrollConfiguration(
            behavior: NoScrollbarBehavior(),
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: Column(
                                children: [
                                  Text(
                                    order.store?.brandName ?? 'VECTRA POS',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  if (order.store?.branchName.isNotEmpty ?? false) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      order.store!.branchName,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.black87,
                                      ),
                                    ),
                                  ],
                                  if (order.store?.address.isNotEmpty ?? false) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      order.store!.address,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontSize: 11, color: Colors.grey[700], height: 1.2),
                                    ),
                                  ],
                                  if (order.store?.phone.isNotEmpty ?? false) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      'Telp/WA: ${order.store!.phone}',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontSize: 11, color: Colors.grey[700]),
                                    ),
                                  ],
                                ],
                              ),
                            ),

                            const SizedBox(height: 10),
                            _dashedLine(),
                            const SizedBox(height: 8),

                            Container(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFBF8F5),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFFFE0B2)),
                              ),
                              child: Column(
                                children: [
                                  const Text(
                                    'NO. ANTRIAN',
                                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFFE65100)),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${order.queueNumber ?? '-'}',
                                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Color(0xFFE65100)),
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 10),

                            _metaRow('No. Inv', order.orderNumber),
                            _metaRow('Waktu', orderTime),
                            _metaRow('Kasir', order.cashier?.name ?? 'Kasir'),

                            const SizedBox(height: 8),
                            _dashedLine(),
                            const SizedBox(height: 8),

                            for (final item in order.items) ...[
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.productName,
                                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                        ),
                                        Text(
                                          '${item.quantity}x @${CurrencyFormatter.format(item.price)}',
                                          style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    CurrencyFormatter.format(item.subtotal),
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                            ],

                            const SizedBox(height: 2),
                            _dashedLine(),
                            const SizedBox(height: 6),

                            _calcRow('Subtotal', CurrencyFormatter.format(order.subtotal)),
                            if (order.discount > 0) ...[
                              const SizedBox(height: 3),
                              _calcRow(
                                'Diskon${order.promotionName != null ? ' (${order.promotionName})' : ''}',
                                '-${CurrencyFormatter.format(order.discount)}',
                                valueColor: AppTheme.successColor,
                              ),
                            ],
                            const SizedBox(height: 4),
                            _calcRow('TOTAL', CurrencyFormatter.format(order.total), isBold: true, fontSize: 14.5),

                            const SizedBox(height: 6),
                            _dashedLine(),
                            const SizedBox(height: 6),

                            _calcRow('Metode Pembayaran', order.isCash ? 'Tunai' : 'QRIS'),
                            if (order.isCash) ...[
                              const SizedBox(height: 3),
                              _calcRow('Bayar', CurrencyFormatter.format(order.paidAmount ?? 0)),
                              const SizedBox(height: 3),
                              _calcRow('Kembalian', CurrencyFormatter.format(order.changeAmount ?? 0)),
                            ],

                            const SizedBox(height: 10),
                            _dashedLine(),
                            const SizedBox(height: 8),

                            Center(
                              child: Column(
                                children: [
                                  const Text('TERIMA KASIH', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5)),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Simpan struk ini sebagai bukti pembayaran yang sah',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 9.5, color: Colors.grey[600]),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Tombol Aksi Cetak & Transaksi Baru
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!config.hasPrinter1 && !config.hasPrinter2)
                            OutlinedButton.icon(
                              onPressed: () => context.push('/printer-settings'),
                              icon: const Icon(Icons.print_outlined, size: 18),
                              label: const Text('Atur Printer untuk Cetak Struk'),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: Colors.grey.shade400),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            )
                          else
                            ElevatedButton.icon(
                              onPressed: isPrinting
                                  ? null
                                  : () => printNotifier.printAllReceipts(order),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFE65100),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              icon: isPrinting
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Icon(Icons.print_outlined, size: 18),
                              label: Text(
                                isPrinting ? 'Mencetak Struk...' : 'Cetak Struk',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                              ),
                            ),

                          const SizedBox(height: 8),

                          OutlinedButton(
                            onPressed: () {
                              printNotifier.reset();
                              context.go('/pos');
                            },
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: const BorderSide(color: Color(0xFFE65100)),
                              foregroundColor: const Color(0xFFE65100),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            child: const Text('Transaksi Baru', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static Widget _dashedLine() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final boxWidth = constraints.constrainWidth();
        const dashWidth = 5.0;
        const dashHeight = 1.0;
        final dashCount = (boxWidth / (2 * dashWidth)).floor();
        return Flex(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          direction: Axis.horizontal,
          children: List.generate(dashCount, (_) {
            return const SizedBox(
              width: dashWidth,
              height: dashHeight,
              child: DecoratedBox(decoration: BoxDecoration(color: Colors.black26)),
            );
          }),
        );
      },
    );
  }

  static Widget _metaRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: Colors.grey[600])),
          Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  static Widget _calcRow(String label, String value, {bool isBold = false, double fontSize = 12, Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: fontSize, fontWeight: isBold ? FontWeight.bold : FontWeight.normal),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}