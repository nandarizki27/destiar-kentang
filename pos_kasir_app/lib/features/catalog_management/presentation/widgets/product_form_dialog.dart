import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../catalog_management/presentation/providers/category_management_providers.dart';
import '../../domain/entities/managed_product.dart';
import '../providers/product_management_providers.dart';

Future<void> showProductFormDialog(BuildContext context, {ManagedProduct? product}) {
  return showDialog(
    context: context,
    builder: (context) => _ProductFormDialog(product: product),
  );
}

class _ProductFormDialog extends ConsumerStatefulWidget {
  const _ProductFormDialog({this.product});

  final ManagedProduct? product;

  @override
  ConsumerState<_ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends ConsumerState<_ProductFormDialog> {
  late final _nameController = TextEditingController(text: widget.product?.name ?? '');
  late final _priceController = TextEditingController(text: widget.product?.price.toString() ?? '');
  late final _stockController = TextEditingController(
    text: widget.product?.stockQuantity.toString() ?? '0',
  );
  late final _skuController = TextEditingController(text: widget.product?.sku ?? '');

  int? _categoryId;
  Uint8List? _pickedImageBytes;
  String? _pickedImageName;
  String? _existingImageUrl;
  bool _isLoading = false;
  Map<String, String> _fieldErrors = {};

  bool get _isEdit => widget.product != null;

  @override
  void initState() {
    super.initState();
    _categoryId = widget.product?.categoryId;
    _existingImageUrl = widget.product?.imageUrl;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _stockController.dispose();
    _skuController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null) return;

    final bytes = await picked.readAsBytes();
    setState(() {
      _pickedImageBytes = bytes;
      _pickedImageName = picked.name;
    });
  }

  Future<void> _submit() async {
    setState(() {
      _isLoading = true;
      _fieldErrors = {};
    });

    final notifier = ref.read(productManagementProvider.notifier);
    final newStock = int.tryParse(_stockController.text) ?? 0;

    if (_isEdit) {
      // Mode edit: update data produk dulu, BARU adjust stok terpisah kalau
      // nilainya berubah - backend sengaja memisahkan endpoint ini supaya
      // perubahan stok tercatat di riwayat (stock_movements), bukan diam-diam
      // lewat update produk biasa.
      final input = ManagedProductInput(
        name: _nameController.text.trim(),
        categoryId: _categoryId ?? 0,
        price: int.tryParse(_priceController.text) ?? 0,
        sku: _skuController.text.trim().isEmpty ? null : _skuController.text.trim(),
        imageBytes: _pickedImageBytes,
        imageFileName: _pickedImageName,
      );

      final updateError = await notifier.update(widget.product!.id, input);
      if (!mounted) return;

      if (updateError != null) {
        setState(() {
          _isLoading = false;
          _fieldErrors = updateError;
        });
        return;
      }

      if (newStock != widget.product!.stockQuantity) {
        final stockError = await notifier.adjustStock(widget.product!.id, newStock);
        if (!mounted) return;

        if (stockError != null) {
          // Data produk SUDAH tersimpan di titik ini - cuma stoknya yang
          // gagal diupdate. Dialog tetap ditutup (jangan bikin user kira
          // SEMUA perubahan gagal), tapi kasih tahu lewat snackbar.
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Produk tersimpan, tapi update stok gagal: $stockError')),
          );
          return;
        }
      }

      Navigator.pop(context);
      return;
    }

    // Mode create: stok awal disertakan langsung dalam 1 request (backend
    // mendukung ini via field initial_stock saat produk baru dibuat).
    final input = ManagedProductInput(
      name: _nameController.text.trim(),
      categoryId: _categoryId ?? 0,
      price: int.tryParse(_priceController.text) ?? 0,
      sku: _skuController.text.trim().isEmpty ? null : _skuController.text.trim(),
      imageBytes: _pickedImageBytes,
      imageFileName: _pickedImageName,
      initialStock: newStock,
    );

    final errors = await notifier.create(input);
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
    final categoriesState = ref.watch(categoryManagementProvider);

    return AlertDialog(
      title: Text(_isEdit ? 'Edit Produk' : 'Tambah Produk'),
      content: SizedBox(
        width: 420,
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
                  child: Text(_fieldErrors['_general']!, style: const TextStyle(color: AppTheme.errorColor)),
                ),
                const SizedBox(height: 12),
              ],
              Center(
                child: InkWell(
                  onTap: _pickImage,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    height: 100,
                    width: 100,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade300, style: BorderStyle.solid),
                      color: Colors.grey.shade50,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _pickedImageBytes != null
                    ? Image.memory(_pickedImageBytes!, fit: BoxFit.cover)
                    : _existingImageUrl != null
                        ? Image.network(
                            _existingImageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                Icon(Icons.broken_image_outlined, color: Colors.grey[400], size: 28),
                            loadingBuilder: (context, child, progress) {
                              if (progress == null) return child;
                              return const Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              );
                            },
                          )
                        : Icon(Icons.add_photo_alternate_outlined, color: Colors.grey[400], size: 28),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _nameController,
                decoration: InputDecoration(labelText: 'Nama Produk', errorText: _fieldErrors['name']),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                value: _categoryId,
                decoration: InputDecoration(labelText: 'Kategori', errorText: _fieldErrors['category_id']),
                items: [
                  for (final cat in categoriesState.items) DropdownMenuItem(value: cat.id, child: Text(cat.name)),
                ],
                onChanged: (value) => setState(() => _categoryId = value),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _priceController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(labelText: 'Harga Jual', errorText: _fieldErrors['price']),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _stockController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: 'Stok',
                        errorText: _fieldErrors['quantity'],
                        helperText: _isEdit ? 'Ubah nilai untuk koreksi stok' : null,
                        helperMaxLines: 2,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _skuController,
                decoration: InputDecoration(labelText: 'SKU (opsional)', errorText: _fieldErrors['sku']),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _isLoading ? null : () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          onPressed: _isLoading ? null : _submit,
          child: _isLoading
              ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(_isEdit ? 'Simpan' : 'Tambah'),
        ),
      ],
    );
  }
}
