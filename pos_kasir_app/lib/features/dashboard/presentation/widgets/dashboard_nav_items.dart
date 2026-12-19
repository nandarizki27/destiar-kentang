import 'package:flutter/material.dart';

class DashboardNavItem {
  const DashboardNavItem({
    required this.label,
    required this.path,
    required this.icon,
    this.enabled = true,
  });

  final String label;
  final String path;
  final IconData icon;
  final bool enabled;
}

const List<DashboardNavItem> dashboardNavItems = [
  DashboardNavItem(label: 'Dashboard', path: '/dashboard', icon: Icons.dashboard_outlined),
  DashboardNavItem(label: 'Produk', path: '/dashboard/products', icon: Icons.inventory_2_outlined),
  DashboardNavItem(label: 'Kategori', path: '/dashboard/categories', icon: Icons.sell_outlined),
  DashboardNavItem(label: 'Promosi', path: '/dashboard/promotions', icon: Icons.percent_rounded),
  DashboardNavItem(label: 'Karyawan', path: '/dashboard/employees', icon: Icons.people_outline),
  DashboardNavItem(label: 'Laporan', path: '/dashboard/reports', icon: Icons.bar_chart_rounded),
  DashboardNavItem(label: 'Log Transaksi', path: '/dashboard/transaction-log', icon: Icons.receipt_long_outlined),
];