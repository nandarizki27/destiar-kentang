import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/managed_category.dart';
import '../providers/category_management_providers.dart';

Future<void> showCategoryFormDialog(BuildContext context, {ManagedCategory? category}) {
  return showDialog(
    context: context,
    builder: (context) => _CategoryFormDialog(category: category),
  );
}

class _CategoryFormDialog extends ConsumerStatefulWidget {
  const _CategoryFormDialog({this.category});

  final ManagedCategory? category;

  @override
  ConsumerState<_CategoryFormDialog> createState() => _CategoryFormDialogState();
}

class _CategoryFormDialogState extends ConsumerState<_CategoryFormDialog> {
  late final _nameController = TextEditingController(text: widget.category?.name ?? '');
  bool _isLoading = false;
  String? _errorText;

  bool get _isEdit => widget.category != null;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_nameController.text.trim().isEmpty) {
      setState(() => _errorText = 'Nama kategori wajib diisi.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    final notifier = ref.read(categoryManagementProvider.notifier);
    final error = _isEdit
        ? await notifier.update(widget.category!.id, _nameController.text.trim())
        : await notifier.create(_nameController.text.trim());

    if (!mounted) return;

    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _isLoading = false;
        _errorText = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? 'Edit Kategori' : 'Tambah Kategori'),
      content: TextField(
        controller: _nameController,
        autofocus: true,
        enabled: !_isLoading,
        decoration: InputDecoration(labelText: 'Nama Kategori', errorText: _errorText),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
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
