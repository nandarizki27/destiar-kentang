import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../catalog_management/presentation/providers/product_management_providers.dart';
import '../../domain/entities/managed_promotion.dart';
import '../../domain/repositories/promotion_management_repository.dart';
import '../providers/promotion_management_providers.dart';

Future<void> showPromotionFormDialog(BuildContext context, {ManagedPromotion? promotion}) {
  return showDialog(
    context: context,
    barrierDismissible: false,
    builder: (context) => _PromotionFormDialog(promotion: promotion),
  );
}

class _PromotionFormDialog extends ConsumerStatefulWidget {
  const _PromotionFormDialog({this.promotion});
  final ManagedPromotion? promotion;

  @override
  ConsumerState<_PromotionFormDialog> createState() => _PromotionFormDialogState();
}

class _PromotionFormDialogState extends ConsumerState<_PromotionFormDialog> {
  late final _nameController = TextEditingController(text: widget.promotion?.name ?? '');
  late final _valueController = TextEditingController(text: widget.promotion?.value.toString() ?? '');
  late final _minPurchaseController = TextEditingController(text: widget.promotion?.minPurchase?.toString() ?? '');
  late final _maxDiscountController = TextEditingController(text: widget.promotion?.maxDiscount?.toString() ?? '');
  String _scope = 'order';
  String _type = 'percentage';
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now().add(const Duration(days: 7));
  final Set<int> _selectedProductIds = {};
  bool _isLoading = false;
  Map<String, String> _fieldErrors = {};
  bool get _isEdit => widget.promotion != null;
  static final _dateFormat = DateFormat('dd MMM yyyy');

  @override
  void initState() {
    super.initState();
    if (widget.promotion != null) {
      _scope = widget.promotion!.scope;
      _type = widget.promotion!.type;
      _startDate = widget.promotion!.startDate;
      _endDate = widget.promotion!.endDate;
      _selectedProductIds.addAll(widget.promotion!.productIds);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _valueController.dispose();
    _minPurchaseController.dispose();
    _maxDiscountController.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) _endDate = _startDate;
      } else {
        _endDate = picked;
      }
    });
  }

  void _onTypeChanged(String? value) {
    if (value == null) return;
    setState(() {
      _type = value;
      // Kosongkan input Maks. Diskon jika tipe diubah ke Nominal (fixed)
      if (_type == 'fixed') {
        _maxDiscountController.clear();
      }
    });
  }

  Future<void> _submit() async {
    if (_scope == 'product' && _selectedProductIds.isEmpty) {
      setState(() => _fieldErrors = {'product_ids': 'Pilih minimal 1 produk.'});
      return;
    }
    setState(() {
      _isLoading = true;
      _fieldErrors = {};
    });

    final minPurchaseText = _minPurchaseController.text.trim();
    final maxDiscountText = _maxDiscountController.text.trim();

    final input = PromotionInput(
      name: _nameController.text.trim(),
      scope: _scope,
      type: _type,
      value: int.tryParse(_valueController.text.trim()) ?? 0,
      minPurchase: minPurchaseText.isEmpty ? null : int.tryParse(minPurchaseText),
      maxDiscount: (_type == 'percentage' && maxDiscountText.isNotEmpty)
          ? int.tryParse(maxDiscountText)
          : null,
      startDate: _startDate,
      endDate: _endDate,
      productIds: _scope == 'product' ? _selectedProductIds.toList() : const [],
    );

    final notifier = ref.read(promotionManagementProvider.notifier);
    final errors = _isEdit
        ? await notifier.update(widget.promotion!.id, input)
        : await notifier.create(input);

    if (!mounted) return;
    if (errors == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _isLoading = false;
        _fieldErrors = errors;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final productsState = ref.watch(productManagementProvider);
    final mediaQuery = MediaQuery.of(context);
    final screenWidth = mediaQuery.size.width;
    final isMobile = screenWidth < 600;
    final dialogWidth = min(screenWidth - (isMobile ? 32 : 64), 460.0);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 16 : 32,
        vertical: 24,
      ),
      child: Container(
        width: dialogWidth,
        constraints: BoxConstraints(
          maxHeight: mediaQuery.size.height * 0.88,
        ),
        padding: EdgeInsets.all(isMobile ? 18 : 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // --- Header Dialog ---
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _isEdit ? 'Edit Promo' : 'Tambah Promo',
                  style: TextStyle(
                    fontSize: isMobile ? 18 : 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: _isLoading ? null : () => Navigator.pop(context),
                ),
              ],
            ),
            const Divider(height: 20),

            // --- Form Input ---
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_fieldErrors['_general'] != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.errorColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _fieldErrors['_general']!,
                          style: const TextStyle(color: AppTheme.errorColor, fontSize: 13),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Nama Promo
                    TextField(
                      controller: _nameController,
                      decoration: InputDecoration(
                        labelText: 'Nama Promo',
                        isDense: isMobile,
                        errorText: _fieldErrors['name'],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Berlaku Untuk & Tipe Diskon (Responsif: Vertikal di Mobile, Horizontal di Desktop/Tablet)
                    if (isMobile) ...[
                      DropdownButtonFormField<String>(
                        value: _scope,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Berlaku Untuk', isDense: true),
                        items: const [
                          DropdownMenuItem(value: 'order', child: Text('Seluruh Transaksi')),
                          DropdownMenuItem(value: 'product', child: Text('Produk Tertentu')),
                        ],
                        onChanged: (value) => setState(() => _scope = value!),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: _type,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Tipe Diskon', isDense: true),
                        items: const [
                          DropdownMenuItem(value: 'percentage', child: Text('Persen (%)')),
                          DropdownMenuItem(value: 'fixed', child: Text('Nominal (Rp)')),
                        ],
                        onChanged: _onTypeChanged,
                      ),
                    ] else ...[
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _scope,
                              isExpanded: true,
                              decoration: const InputDecoration(labelText: 'Berlaku Untuk'),
                              items: const [
                                DropdownMenuItem(value: 'order', child: Text('Seluruh Transaksi')),
                                DropdownMenuItem(value: 'product', child: Text('Produk Tertentu')),
                              ],
                              onChanged: (value) => setState(() => _scope = value!),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _type,
                              isExpanded: true,
                              decoration: const InputDecoration(labelText: 'Tipe Diskon'),
                              items: const [
                                DropdownMenuItem(value: 'percentage', child: Text('Persen (%)')),
                                DropdownMenuItem(value: 'fixed', child: Text('Nominal (Rp)')),
                              ],
                              onChanged: _onTypeChanged,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),

                    // Nilai Diskon
                    TextField(
                      controller: _valueController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: _type == 'percentage' ? 'Nilai (%)' : 'Nilai (Rp)',
                        isDense: isMobile,
                        errorText: _fieldErrors['value'],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Min. Belanja & Maks. Diskon
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _minPurchaseController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            decoration: InputDecoration(
                              labelText: 'Min. Belanja',
                              isDense: isMobile,
                              hintText: 'Opsional',
                              errorText: _fieldErrors['min_purchase'],
                            ),
                          ),
                        ),
                        if (_type == 'percentage') ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _maxDiscountController,
                              keyboardType: TextInputType.number,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              decoration: InputDecoration(
                                labelText: 'Maks. Diskon',
                                isDense: isMobile,
                                hintText: 'Opsional',
                                errorText: _fieldErrors['max_discount'],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Tanggal Mulai & Selesai
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _pickDate(isStart: true),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                              visualDensity: VisualDensity.compact,
                            ),
                            child: Text(
                              'Mulai: ${_dateFormat.format(_startDate)}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _pickDate(isStart: false),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                              visualDensity: VisualDensity.compact,
                            ),
                            child: Text(
                              'Selesai: ${_dateFormat.format(_endDate)}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                    ),

                    // Pemilihan Produk jika scope == product
                    if (_scope == 'product') ...[
                      const SizedBox(height: 16),
                      Text(
                        'Pilih Produk',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey[700]),
                      ),
                      if (_fieldErrors['product_ids'] != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            _fieldErrors['product_ids']!,
                            style: const TextStyle(color: AppTheme.errorColor, fontSize: 12),
                          ),
                        ),
                      Container(
                        margin: const EdgeInsets.only(top: 6),
                        constraints: const BoxConstraints(maxHeight: 180),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey.shade300),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (final product in productsState.items)
                              CheckboxListTile(
                                dense: true,
                                value: _selectedProductIds.contains(product.id),
                                title: Text(product.name, style: const TextStyle(fontSize: 13)),
                                onChanged: (checked) => setState(() {
                                  if (checked ?? false) {
                                    _selectedProductIds.add(product.id);
                                  } else {
                                    _selectedProductIds.remove(product.id);
                                  }
                                }),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // --- Tombol Aksi ---
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _isLoading ? null : () => Navigator.pop(context),
                  child: const Text('Batal'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _isLoading ? null : _submit,
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.symmetric(
                      horizontal: isMobile ? 18 : 24,
                      vertical: isMobile ? 10 : 14,
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(_isEdit ? 'Simpan' : 'Tambah'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}