import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/providers/auth_providers.dart';
import 'features/order/presentation/providers/pending_order_tracker.dart';

void main() {
  runApp(const ProviderScope(child: PosKasirApp()));
}

class PosKasirApp extends ConsumerStatefulWidget {
  const PosKasirApp({super.key});

  @override
  ConsumerState<PosKasirApp> createState() => _PosKasirAppState();
}

class _PosKasirAppState extends ConsumerState<PosKasirApp> {
  @override
  void initState() {
    super.initState();
    // Cek status sesi login (auto-login)
    Future.microtask(() => ref.read(authNotifierProvider.notifier).checkAuthStatus());
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);

    // Aktifkan listener polling pembayaran QRIS POS & WhatsApp secara global
    ref.watch(pendingOrderTrackerProvider);

    return MaterialApp.router(
      title: 'VECTRA - Point Of Sale',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      routerConfig: router,
    );
  }
}