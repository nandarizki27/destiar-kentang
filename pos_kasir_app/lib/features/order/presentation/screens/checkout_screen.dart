import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../cart/domain/entities/cart_item.dart';
import '../../../cart/presentation/providers/cart_provider.dart';
import '../../domain/entities/promotion_option.dart';
import '../providers/checkout_providers.dart';

/// Menghilangkan tampilan scrollbar bawaan di Web / Desktop
class NoScrollbarBehavior extends ScrollBehavior {
  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    return child;
  }
}

/// Formatter otomatis pemisah ribuan titik untuk nominal uang
class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return newValue.copyWith(text: '');
    }

    final digitsOnly = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.isEmpty) {
      return newValue.copyWith(text: '');
    }

    final formatted = digitsOnly.replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]}.',
    );

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  String _paymentMethod = 'cash';
  final _paidAmountController = TextEditingController();

  // State untuk melacak secara presisi tombol chip yang sedang dipilih
  String? _selectedQuickOption;

  @override
  void dispose() {
    _paidAmountController.dispose();
    super.dispose();
  }

  PromotionOption? _productPromoForItem(CartItem item, List<PromotionOption> eligible) {
    for (final promo in eligible) {
      if (promo.scope == 'product' && promo.productIds.contains(item.product.id)) {
        return promo;
      }
    }
    return null;
  }

  Future<void> _submit() async {
    final cartItems = ref.read(cartProvider);
    if (cartItems.isEmpty) return;

    final subtotal = ref.read(cartSubtotalProvider);
    final promotions = ref.read(activePromotionsProvider).maybeWhen(
          data: (data) => data,
          orElse: () => const <PromotionOption>[],
        );

    final discount = calculateAutoDiscount(cartItems: cartItems, activePromotions: promotions);
    final totalAfterDiscount = subtotal - discount;
    final eligible = eligiblePromotions(cartItems: cartItems, activePromotions: promotions);

    int? paidAmount;
    if (_paymentMethod == 'cash') {
      final input = _paidAmountController.text.replaceAll('.', '').trim();
      paidAmount = input.isEmpty ? 0 : int.parse(input);

      if (paidAmount < totalAfterDiscount) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Jumlah uang yang dibayar belum mencukupi.')),
        );
        return;
      }
    }

    final promotionId = eligible.isNotEmpty ? eligible.first.id : null;

    await ref.read(checkoutProvider.notifier).checkout(
          items: [for (final item in cartItems) (productId: item.product.id, quantity: item.quantity)],
          paymentMethod: _paymentMethod,
          paidAmount: paidAmount,
          promotionId: promotionId,
        );

    final checkoutState = ref.read(checkoutProvider);
    if (!mounted) return;

    if (checkoutState.status == CheckoutStatus.success) {
      ref.read(cartProvider.notifier).clear();
      final order = checkoutState.order!;
      ref.read(checkoutProvider.notifier).reset();

      if (order.isCash) {
        context.pushReplacement('/receipt/${order.id}');
      } else {
        context.pushReplacement('/qris-payment/${order.id}');
      }
    } else if (checkoutState.status == CheckoutStatus.error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(checkoutState.errorMessage ?? 'Checkout gagal.')),
      );
    }
  }

  void _selectQuickOption({required int value, required String optionKey}) {
    final formatted = value.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]}.',
        );
    setState(() {
      _selectedQuickOption = optionKey;
      _paidAmountController.text = formatted;
      _paidAmountController.selection = TextSelection.collapsed(offset: formatted.length);
    });
  }

  @override
  Widget build(BuildContext context) {
    final subtotal = ref.watch(cartSubtotalProvider);
    final cartItems = ref.watch(cartProvider);
    final promotionsAsync = ref.watch(activePromotionsProvider);
    final promotions = promotionsAsync.maybeWhen(
      data: (data) => data,
      orElse: () => const <PromotionOption>[],
    );

    final discount = calculateAutoDiscount(cartItems: cartItems, activePromotions: promotions);
    final totalAfterDiscount = subtotal - discount;
    final eligible = eligiblePromotions(cartItems: cartItems, activePromotions: promotions);

    final checkoutState = ref.watch(checkoutProvider);
    final isLoading = checkoutState.status == CheckoutStatus.loading;
    final paidInput = int.tryParse(_paidAmountController.text.replaceAll('.', '').trim()) ?? 0;
    final change = _paymentMethod == 'cash' ? (paidInput - totalAfterDiscount) : 0;

    // Daftar pecahan uang tunai
    final nominalOptions = [10000, 20000, 50000, 100000];

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text('Checkout'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: ScrollConfiguration(
          behavior: NoScrollbarBehavior(),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Ringkasan Pesanan (Memanjang Penuh)
                _buildOrderSummaryCard(
                  cartItems: cartItems,
                  subtotal: subtotal,
                  discount: discount,
                  totalAfterDiscount: totalAfterDiscount,
                  eligible: eligible,
                ),
                const SizedBox(height: 16),

                // 2. Pilihan Metode Pembayaran
                _buildPaymentMethodSection(),

                // 3. Jumlah Uang Diterima & Kembalian (Khusus Tunai)
                if (_paymentMethod == 'cash') ...[
                  const SizedBox(height: 16),
                  _buildCashInputSection(
                    nominalOptions: nominalOptions,
                    totalAfterDiscount: totalAfterDiscount,
                    change: change,
                  ),
                ],
                const SizedBox(height: 24),

                // 4. Tombol Aksi Utama
                _buildSubmitButton(isLoading),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOrderSummaryCard({
    required List<CartItem> cartItems,
    required int subtotal,
    required int discount,
    required int totalAfterDiscount,
    required List<PromotionOption> eligible,
  }) {
    return _sectionCard(
      title: 'Ringkasan Pesanan',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in cartItems) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${item.product.name} x${item.quantity}',
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                        ),
                        if (_productPromoForItem(item, eligible) != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.successColor.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '🏷️ ${_productPromoForItem(item, eligible)!.displayValue}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.successColor,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    CurrencyFormatter.format(item.subtotal),
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Subtotal', style: TextStyle(fontSize: 13)),
              Text(CurrencyFormatter.format(subtotal), style: const TextStyle(fontSize: 13)),
            ],
          ),
          if (discount > 0) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Diskon Promo', style: TextStyle(color: AppTheme.successColor, fontSize: 13)),
                Text(
                  '-${CurrencyFormatter.format(discount)}',
                  style: const TextStyle(color: AppTheme.successColor, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ],
            ),
          ],
          const Divider(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total Pembayaran', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              Text(
                CurrencyFormatter.format(totalAfterDiscount),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFFE65100)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentMethodSection() {
    return _sectionCard(
      title: 'Metode Pembayaran',
      child: Row(
        children: [
          Expanded(child: _paymentMethodButton('cash', 'Tunai', Icons.payments_outlined)),
          const SizedBox(width: 12),
          Expanded(child: _paymentMethodButton('qris', 'QRIS', Icons.qr_code_2_rounded)),
        ],
      ),
    );
  }

  Widget _buildCashInputSection({
    required List<int> nominalOptions,
    required int totalAfterDiscount,
    required int change,
  }) {
    return _sectionCard(
      title: 'Jumlah Uang Diterima',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                onPressed: () => _selectQuickOption(
                  value: totalAfterDiscount,
                  optionKey: 'exact',
                ),
                label: const Text(
                  'Uang Pas',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                labelStyle: TextStyle(
                  color: _selectedQuickOption == 'exact'
                      ? Colors.white
                      : const Color(0xFFE65100),
                ),
                backgroundColor: _selectedQuickOption == 'exact'
                    ? const Color(0xFFE65100)
                    : const Color(0xFFFFF3E0),
                side: BorderSide.none,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              for (final amount in nominalOptions)
                ActionChip(
                  onPressed: () => _selectQuickOption(
                    value: amount,
                    optionKey: amount.toString(),
                  ),
                  label: Text(
                    CurrencyFormatter.format(amount),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  labelStyle: TextStyle(
                    color: _selectedQuickOption == amount.toString()
                        ? Colors.white
                        : const Color(0xFFE65100),
                  ),
                  backgroundColor: _selectedQuickOption == amount.toString()
                      ? const Color(0xFFE65100)
                      : const Color(0xFFFFF3E0),
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _paidAmountController,
            keyboardType: TextInputType.number,
            inputFormatters: [
              ThousandsSeparatorInputFormatter(),
            ],
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black87),
            decoration: InputDecoration(
              prefixText: 'Rp ',
              prefixStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black87),
              hintText: '0',
              filled: true,
              fillColor: const Color(0xFFFBF8F5),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFFFCC80)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFFFCC80)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE65100), width: 1.8),
              ),
            ),
            onChanged: (_) {
              setState(() {
                _selectedQuickOption = null;
              });
            },
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FA),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Kembalian',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black87),
                ),
                Text(
                  CurrencyFormatter.format(change < 0 ? 0 : change),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: change < 0 ? AppTheme.errorColor : const Color(0xFF2E7D32),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubmitButton(bool isLoading) {
    return ElevatedButton(
      onPressed: isLoading ? null : _submit,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFFE65100),
        foregroundColor: Colors.white,
        elevation: 1,
        shadowColor: const Color(0xFFE65100).withOpacity(0.3),
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: isLoading
          ? const SizedBox(
              height: 20,
              width: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            )
          : Text(
              _paymentMethod == 'cash' ? 'Bayar Tunai' : 'Buat QRIS',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 0.3),
            ),
    );
  }

  Widget _paymentMethodButton(String value, String label, IconData icon) {
    final selected = _paymentMethod == value;
    return InkWell(
      onTap: () => setState(() => _paymentMethod = value),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFFFF3E0) : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? const Color(0xFFE65100) : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: selected ? const Color(0xFFE65100) : Colors.grey[600]),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: selected ? const Color(0xFFE65100) : Colors.grey[700],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 12.5, color: Colors.grey[700], fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}