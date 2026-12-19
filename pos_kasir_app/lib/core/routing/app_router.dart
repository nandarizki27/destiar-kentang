import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/providers/auth_providers.dart';
import '../../features/auth/presentation/providers/auth_state.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/cashier_session/presentation/screens/close_session_screen.dart';
import '../../features/cashier_session/presentation/screens/open_session_screen.dart';
import '../../features/catalog_management/presentation/screens/category_list_screen.dart';
import '../../features/catalog_management/presentation/screens/product_list_screen.dart';
import '../../features/dashboard/presentation/screens/dashboard_home_screen.dart';
import '../../features/dashboard/presentation/screens/dashboard_shell.dart';
import '../../features/employee_management/presentation/screens/employee_list_screen.dart';
import '../../features/expense/presentation/screens/expense_screen.dart';
import '../../features/order/presentation/screens/checkout_screen.dart';
import '../../features/order/presentation/screens/order_history_detail_screen.dart';
import '../../features/order/presentation/screens/order_history_screen.dart';
import '../../features/order/presentation/screens/qris_payment_screen.dart';
import '../../features/order/presentation/screens/receipt_screen.dart';
import '../../features/pos/presentation/screens/pos_home_screen.dart';
import '../../features/printer_settings/presentation/screens/printer_settings_screen.dart';
import '../../features/promotion_management/presentation/screens/promotion_list_screen.dart';
import '../../features/report/presentation/screens/report_screen.dart';
import '../../features/transaction_log/presentation/screens/transaction_log_screen.dart';
import '../widgets/access_denied_screen.dart';
import '../widgets/splash_screen.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen<AuthState>(authNotifierProvider, (_, __) => notifyListeners());
  }
}

final Provider<GoRouter> appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authNotifierProvider);
      final currentPath = state.matchedLocation;

      if (authState.status == AuthStatus.initial || authState.status == AuthStatus.loading) {
        return currentPath == '/splash' ? null : '/splash';
      }

      final isLoggedIn = authState.isAuthenticated;
      final isGoingToLogin = currentPath == '/login';
      final isGoingToAccessDenied = currentPath == '/access-denied';

      if (!isLoggedIn && !isGoingToLogin) return '/login';

      if (isLoggedIn) {
        final user = authState.user;
        final isInDashboardArea = currentPath.startsWith('/dashboard');
        final isInPosArea = !isInDashboardArea &&
            currentPath != '/login' &&
            currentPath != '/splash' &&
            currentPath != '/access-denied';

        if (user?.isOwner ?? false) {
          if (isGoingToLogin || currentPath == '/splash' || isGoingToAccessDenied || isInPosArea) {
            return '/dashboard';
          }
          return null;
        }

        if (user?.isCashier ?? false) {
          if (isGoingToLogin || currentPath == '/splash' || isGoingToAccessDenied || isInDashboardArea) {
            return '/pos';
          }
          return null;
        }

        return isGoingToAccessDenied ? null : '/access-denied';
      }

      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (context, state) => const SplashScreen()),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(path: '/access-denied', builder: (context, state) => const AccessDeniedScreen()),

      // --- Area Kasir (role: cashier) ---
      GoRoute(path: '/pos', builder: (context, state) => const PosHomeScreen()),
      GoRoute(path: '/open-session', builder: (context, state) => const OpenSessionScreen()),
      GoRoute(path: '/close-session', builder: (context, state) => const CloseSessionScreen()),
      // Route '/cart' dihapus — keranjang sekarang embedded langsung di POS Home
      // (order panel di layar lebar, CartSummaryBar -> /checkout di layar sempit).
      GoRoute(path: '/checkout', builder: (context, state) => const CheckoutScreen()),
      GoRoute(path: '/order-history', builder: (context, state) => const OrderHistoryScreen()),
      GoRoute(
        path: '/order-history/:orderId',
        builder: (context, state) => OrderHistoryDetailScreen(
          orderId: int.parse(state.pathParameters['orderId']!),
        ),
      ),
      GoRoute(
        path: '/qris-payment/:orderId',
        builder: (context, state) => QrisPaymentScreen(
          orderId: int.parse(state.pathParameters['orderId']!),
        ),
      ),
      GoRoute(
        path: '/receipt/:orderId',
        builder: (context, state) => ReceiptScreen(
          orderId: int.parse(state.pathParameters['orderId']!),
        ),
      ),
      GoRoute(
        path: '/expense',
        builder: (context, state) => const ExpenseScreen(),
      ),
      GoRoute(
        path: '/printer-settings',
        builder: (context, state) => const PrinterSettingsScreen(),
      ),

      // --- Area Dashboard (role: owner) ---
      ShellRoute(
        builder: (context, state, child) => DashboardShell(child: child),
        routes: [
          GoRoute(path: '/dashboard', builder: (context, state) => const DashboardHomeScreen()),
          GoRoute(path: '/dashboard/products', builder: (context, state) => const ProductListScreen()),
          GoRoute(path: '/dashboard/categories', builder: (context, state) => const CategoryListScreen()),
          GoRoute(path: '/dashboard/promotions', builder: (context, state) => const PromotionListScreen()),
          GoRoute(path: '/dashboard/transaction-log', builder: (context, state) => const TransactionLogScreen()),
          GoRoute(path: '/dashboard/employees', builder: (context, state) => const EmployeeListScreen()),
          GoRoute(path: '/dashboard/reports', builder: (context, state) => const ReportScreen()),
        ],
      ),
    ],
  );
});