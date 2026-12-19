import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/routing/app_router.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../printer_settings/presentation/providers/printer_providers.dart';
import '../../domain/entities/order.dart';
import 'checkout_providers.dart';

final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

final StateNotifierProvider<PendingOrderTracker, List<int>> pendingOrderTrackerProvider =
    StateNotifierProvider<PendingOrderTracker, List<int>>((ref) {
  return PendingOrderTracker(ref);
});

class PendingOrderTracker extends StateNotifier<List<int>> {
  PendingOrderTracker(this._ref) : super([]) {
    _startTimer();
  }

  final Ref _ref;
  Timer? _timer;
  bool _isPolling = false;

  void trackOrder(int orderId) {
    if (!state.contains(orderId)) {
      state = [...state, orderId];
    }
  }

  void untrackOrder(int orderId) {
    state = state.where((id) => id != orderId).toList();
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _pollAllOrders());
  }

  Future<void> _pollAllOrders() async {
    if (_isPolling) return;
    _isPolling = true;

    try {
      await _pollLocalPendingOrders();
      await _pollWhatsAppPaidOrders();
    } finally {
      _isPolling = false;
    }
  }

  /// 1. Mengecek order QRIS yang dibuat langsung dari layar POS Kasir
  Future<void> _pollLocalPendingOrders() async {
    if (state.isEmpty) return;

    final repo = _ref.read(orderRepositoryProvider);
    final trackedList = List<int>.from(state);

    for (final orderId in trackedList) {
      try {
        final result = await repo.getPaymentStatus(orderId);

        if (result.orderStatus == 'paid') {
          untrackOrder(orderId);
          final order = await repo.getOrderDetail(orderId);
          _ref.invalidate(orderHistoryProvider);
          _showPaymentSuccessBanner(order);
        } else if (result.orderStatus == 'cancelled') {
          untrackOrder(orderId);
        }
      } catch (_) {}
    }
  }

  /// 2. Mengecek order QRIS yang masuk & lunas dari WhatsApp Bot
  Future<void> _pollWhatsAppPaidOrders() async {
    // Pastikan kasir/user sudah login sebelum memanggil endpoint ber-auth
    final authState = _ref.read(authNotifierProvider);
    if (authState.user == null) return;

    try {
      final remoteDataSource = _ref.read(orderRemoteDataSourceProvider);
      final paidWaOrderIds = await remoteDataSource.getPaidWhatsAppOrderIds();

      if (paidWaOrderIds.isEmpty) return;

      final repo = _ref.read(orderRepositoryProvider);
      for (final orderId in paidWaOrderIds) {
        final order = await repo.getOrderDetail(orderId);
        _ref.invalidate(orderHistoryProvider);
        _showPaymentSuccessBanner(order);
      }
    } catch (_) {}
  }

  void _showPaymentSuccessBanner(OrderEntity order) {
    final messenger = rootScaffoldMessengerKey.currentState;
    if (messenger == null) return;

    final context = messenger.context;
    final mediaQuery = MediaQuery.of(context);
    final screenWidth = mediaQuery.size.width;
    final screenHeight = mediaQuery.size.height;
    final queueText = order.queueNumber != null ? ' • Antrean #${order.queueNumber}' : '';

    // Hitung margin horizontal & vertikal agar pas di Mobile, Tablet, maupun Web Desktop
    final horizontalMargin = screenWidth > 600 ? (screenWidth - 460) / 2 : 14.0;
    final topMargin = mediaQuery.padding.top + 8.0;

    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5), // Menghilang otomatis setelah 5 detik
        padding: EdgeInsets.zero,
        margin: EdgeInsets.only(
          left: horizontalMargin,
          right: horizontalMargin,
          top: topMargin,
          bottom: screenHeight - topMargin - 110,
        ),
        content: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFE65100), // Warna oranye
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.18),
                blurRadius: 16,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Icon Status
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: Colors.white24,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),

              // Detail Notifikasi
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pembayaran Berhasil!',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${order.orderNumber}$queueText',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // Tombol Cetak Struk
              ElevatedButton.icon(
                onPressed: () async {
                  messenger.hideCurrentSnackBar();
                  final printerConfig = _ref.read(printerConfigProvider);
                  final router = _ref.read(appRouterProvider);

                  if (!printerConfig.hasPrinter1) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text('Printer 1 belum diatur. Silakan sambungkan printer terlebih dahulu.'),
                        duration: Duration(seconds: 3),
                      ),
                    );
                    router.push('/printer-settings');
                    return;
                  }

                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('Mencetak struk #${order.orderNumber}...'),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                  await _ref.read(printJobProvider.notifier).printAllReceipts(order);
                },
                icon: const Icon(Icons.print_outlined, size: 15),
                label: const Text(
                  'Cetak',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFFE65100),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}