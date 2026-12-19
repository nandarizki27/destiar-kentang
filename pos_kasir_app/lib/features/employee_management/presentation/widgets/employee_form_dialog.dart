import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/entities/managed_employee.dart';
import '../../domain/repositories/employee_management_repository.dart';
import '../providers/employee_management_providers.dart';

Future<void> showEmployeeFormDialog(BuildContext context, {ManagedEmployee? employee}) {
  return showDialog(
    context: context,
    builder: (context) => _EmployeeFormDialog(employee: employee),
  );
}

class _EmployeeFormDialog extends ConsumerStatefulWidget {
  const _EmployeeFormDialog({this.employee});

  final ManagedEmployee? employee;

  @override
  ConsumerState<_EmployeeFormDialog> createState() => _EmployeeFormDialogState();
}

class _EmployeeFormDialogState extends ConsumerState<_EmployeeFormDialog> {
  late final _nameController = TextEditingController(text: widget.employee?.name ?? '');
  late final _emailController = TextEditingController(text: widget.employee?.email ?? '');
  late final _branchController = TextEditingController(text: widget.employee?.branchName ?? '');
  late final _phoneController = TextEditingController(text: widget.employee?.phone ?? '');
  late final _addressController = TextEditingController(text: widget.employee?.address ?? '');
  final _passwordController = TextEditingController();

  bool _isActive = true;
  bool _isLoading = false;
  Map<String, String> _fieldErrors = {};

  bool get _isEdit => widget.employee != null;

  @override
  void initState() {
    super.initState();
    _isActive = widget.employee?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _branchController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _isLoading = true;
      _fieldErrors = {};
    });

    final notifier = ref.read(employeeManagementProvider.notifier);
    Map<String, String>? errors;

    if (_isEdit) {
      errors = await notifier.update(
        widget.employee!.id,
        EmployeeUpdateInput(
          name: _nameController.text.trim(),
          email: _emailController.text.trim(),
          branchName: _branchController.text.trim().isEmpty ? null : _branchController.text.trim(),
          phone: _phoneController.text.trim().isEmpty ? null : _phoneController.text.trim(),
          address: _addressController.text.trim().isEmpty ? null : _addressController.text.trim(),
          password: _passwordController.text.isEmpty ? null : _passwordController.text,
          isActive: _isActive,
        ),
      );
    } else {
      errors = await notifier.create(
        EmployeeCreateInput(
          name: _nameController.text.trim(),
          email: _emailController.text.trim(),
          branchName: _branchController.text.trim().isEmpty ? null : _branchController.text.trim(),
          phone: _phoneController.text.trim().isEmpty ? null : _phoneController.text.trim(),
          address: _addressController.text.trim().isEmpty ? null : _addressController.text.trim(),
          password: _passwordController.text,
        ),
      );
    }

    if (!mounted) return;

    if (errors == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _isLoading = false;
        _fieldErrors = errors!;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? 'Edit Karyawan' : 'Tambah Karyawan'),
      content: SizedBox(
        width: 440,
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
              if (!_isEdit) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.blue.withOpacity(0.08), borderRadius: BorderRadius.circular(8)),
                  child: const Text(
                    'Akun kasir akan mewakili outlet/cabang ini pada struk transaksi.',
                    style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'Nama Kasir *',
                  hintText: 'Contoh: Kasir Tembalang',
                  errorText: _fieldErrors['name'],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _branchController,
                decoration: InputDecoration(
                  labelText: 'Nama Cabang / Outlet',
                  hintText: 'Contoh: VECTRA Cabang Tembalang',
                  errorText: _fieldErrors['branch_name'],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'No. HP / WA Toko',
                  hintText: 'Contoh: 081234567890',
                  errorText: _fieldErrors['phone'],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _addressController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Alamat Cabang',
                  hintText: 'Contoh: Jl. Syuhada Raya Timur, Pedurungan',
                  errorText: _fieldErrors['address'],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Email *',
                  errorText: _fieldErrors['email'],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: _isEdit ? 'Password Baru (opsional)' : 'Password *',
                  errorText: _fieldErrors['password'],
                ),
              ),
              if (_isEdit) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Akun Aktif', style: TextStyle(fontSize: 14)),
                  value: _isActive,
                  activeColor: AppTheme.primaryColor,
                  onChanged: (value) => setState(() => _isActive = value),
                ),
              ],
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