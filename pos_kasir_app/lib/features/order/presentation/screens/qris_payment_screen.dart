import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/async_state_views.dart';
import '../providers/checkout_providers.dart';
import '../providers/pending_order_tracker.dart';

/// Hilangkan tampilan scrollbar bawaan browser di Web / Desktop
class NoScrollbarBehavior extends ScrollBehavior {
  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    return child;
  }
}

class QrisPaymentScreen extends ConsumerStatefulWidget {
  const QrisPaymentScreen({super.key, required this.orderId});

  final int orderId;

  @override
  ConsumerState<QrisPaymentScreen> createState() => _QrisPaymentScreenState();
}

class _QrisPaymentScreenState extends ConsumerState<QrisPaymentScreen> {
  Timer? _pollingTimer;
  String _currentStatus = 'pending';
  bool _isChecking = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(pendingOrderTrackerProvider.notifier).untrackOrder(widget.orderId);
    });

    // Polling interval 3 detik
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (_) => _checkStatus());
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkStatus() async {
    if (_isChecking) return;
    _isChecking = true;

    try {
      final repository = ref.read(orderRepositoryProvider);
      final result = await repository.getPaymentStatus(widget.orderId);

      if (!mounted) return;
      setState(() => _currentStatus = result.orderStatus);

      if (result.orderStatus == 'paid') {
        _pollingTimer?.cancel();
        if (mounted) context.pushReplacement('/receipt/${widget.orderId}');
      } else if (result.orderStatus == 'cancelled') {
        _pollingTimer?.cancel();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Pembayaran dibatalkan/kedaluwarsa.')),
          );
          context.go('/pos');
        }
      }
    } catch (_) {
      // Abaikan kegagalan jaringan sementara
    } finally {
      _isChecking = false;
    }
  }

  void _handleReturnToHome() {
    ref.read(pendingOrderTrackerProvider.notifier).trackOrder(widget.orderId);
    context.go('/pos');
  }

  @override
  Widget build(BuildContext context) {
    final orderAsync = ref.watch(orderDetailProvider(widget.orderId));

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text('Pembayaran QRIS'),
        centerTitle: true,
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: orderAsync.when(
          loading: () => const LoadingView(),
          error: (error, _) => ErrorView(
            message: 'Gagal memuat data pembayaran.',
            onRetry: () => ref.invalidate(orderDetailProvider(widget.orderId)),
          ),
          data: (order) {
            final qrString = order.payment?.qrString;

            return ScrollConfiguration(
              behavior: NoScrollbarBehavior(),
              child: Center(
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          order.orderNumber,
                          style: TextStyle(color: Colors.grey[600], fontSize: 13.5),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          CurrencyFormatter.format(order.total),
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFE65100),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.grey.shade200),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.04),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: qrString != null
                              ? QrImageView(
                                  data: qrString,
                                  size: 240,
                                  backgroundColor: Colors.white,
                                  errorStateBuilder: (context, error) => const SizedBox(
                                    width: 240,
                                    height: 240,
                                    child: Center(child: Text('Gagal membuat QR code')),
                                  ),
                                )
                              : const SizedBox(
                                  width: 240,
                                  height: 240,
                                  child: Center(child: Text('QR code tidak tersedia')),
                                ),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFFE65100),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              _currentStatus == 'pending'
                                  ? 'Menunggu pembayaran customer...'
                                  : 'Memproses...',
                              style: TextStyle(
                                color: Colors.grey[700],
                                fontWeight: FontWeight.w500,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Status akan berubah otomatis setelah customer selesai bayar.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey[500], fontSize: 12),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _handleReturnToHome,
                            icon: const Icon(Icons.home_outlined, size: 20),
                            label: const Text(
                              'Kembali ke Beranda (Tersimpan)',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFE65100),
                              backgroundColor: const Color(0xFFFFF3E0),
                              side: const BorderSide(color: Color(0xFFFFCC80), width: 1.2),
                              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Transaksi tetap tersimpan di latar belakang dan dapat diakses di menu Riwayat.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey[400], fontSize: 11),
                        ),
                      ],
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
}