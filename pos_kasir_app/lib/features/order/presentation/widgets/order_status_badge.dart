import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      'paid' => (AppTheme.successColor, 'Lunas'),
      'pending' => (AppTheme.warningColor, 'Menunggu'),
      'cancelled' => (AppTheme.errorColor, 'Dibatalkan'),
      'refunded' => (Colors.purple, 'Dikembalikan'),
      _ => (Colors.grey, status),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(6)),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}
