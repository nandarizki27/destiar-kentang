import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/entities/expense.dart';
import '../providers/expense_providers.dart';

Future<void> showAddExpenseDialog(BuildContext context, {Expense? expense}) {
  return showDialog(
    context: context,
    builder: (context) => _AddExpenseDialog(expense: expense),
  );
}

class _AddExpenseDialog extends ConsumerStatefulWidget {
  const _AddExpenseDialog({this.expense});

  final Expense? expense;

  @override
  ConsumerState<_AddExpenseDialog> createState() => _AddExpenseDialogState();
}

class _AddExpenseDialogState extends ConsumerState<_AddExpenseDialog> {
  late final TextEditingController _amountController;
  late final TextEditingController _descController;
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.expense != null ? widget.expense!.amount.toString() : '',
    );
    _descController = TextEditingController(
      text: widget.expense?.description ?? '',
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = int.tryParse(_amountController.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Nominal wajib diisi dan harus lebih dari 0.');
      return;
    }
    if (_descController.text.trim().isEmpty) {
      setState(() => _error = 'Keterangan pengeluaran wajib diisi.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    final notifier = ref.read(expenseProvider.notifier);
    final String? error;

    if (widget.expense != null) {
      error = await notifier.update(
        id: widget.expense!.id,
        amount: amount,
        description: _descController.text.trim(),
      );
    } else {
      error = await notifier.create(
        amount: amount,
        description: _descController.text.trim(),
      );
    }

    if (!mounted) return;

    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _isLoading = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.expense != null;

    return AlertDialog(
      title: Text(isEdit ? 'Edit Pengeluaran' : 'Catat Pengeluaran'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.errorColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(_error!, style: const TextStyle(color: AppTheme.errorColor, fontSize: 13)),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Nominal (Rp)',
              prefixText: 'Rp ',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descController,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Keterangan',
              hintText: 'Contoh: Beli plastik, beli minyak goreng',
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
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
              : Text(isEdit ? 'Simpan Perubahan' : 'Simpan'),
        ),
      ],
    );
  }
}