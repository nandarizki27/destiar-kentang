import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/async_state_views.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/managed_employee.dart';
import '../providers/employee_management_providers.dart';
import '../widgets/employee_form_dialog.dart';

class EmployeeListScreen extends ConsumerWidget {
  const EmployeeListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(employeeManagementProvider);
    final notifier = ref.read(employeeManagementProvider.notifier);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 600;

        return Padding(
          padding: EdgeInsets.all(isMobile ? 12 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isMobile) ...[
                const Text(
                  'Karyawan',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Kelola akun kasir toko Anda.',
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => showEmployeeFormDialog(context),
                  icon: const Icon(Icons.person_add_outlined, size: 18),
                  label: const Text('Tambah Karyawan'),
                ),
              ] else ...[
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Karyawan', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                          Text('Kelola akun kasir toko Anda.', style: TextStyle(color: Colors.grey)),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => showEmployeeFormDialog(context),
                      icon: const Icon(Icons.person_add_outlined, size: 18),
                      label: const Text('Tambah Karyawan'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),

              TextField(
                onChanged: notifier.setSearch,
                decoration: const InputDecoration(
                  hintText: 'Cari nama, cabang, atau email...',
                  prefixIcon: Icon(Icons.search, size: 20),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
              const SizedBox(height: 16),

              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: _buildBody(context, ref, state),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, WidgetRef ref, EmployeeManagementState state) {
    if (state.isLoading && state.items.isEmpty) return const LoadingView();
    if (state.errorMessage != null && state.items.isEmpty) {
      return ErrorView(
        message: state.errorMessage!,
        onRetry: () => ref.read(employeeManagementProvider.notifier).load(),
      );
    }
    if (state.items.isEmpty) {
      return const EmptyStateView(
        icon: Icons.people_outline,
        title: 'Belum ada karyawan',
        subtitle: "Klik 'Tambah Karyawan' untuk menambahkan kasir baru",
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 4),
            itemCount: state.items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) => _EmployeeRow(employee: state.items[index]),
          ),
        ),
        if (state.lastPage > 1)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: state.currentPage > 1
                      ? () => ref.read(employeeManagementProvider.notifier).load(page: state.currentPage - 1)
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('${state.currentPage} / ${state.lastPage}'),
                IconButton(
                  onPressed: state.currentPage < state.lastPage
                      ? () => ref.read(employeeManagementProvider.notifier).load(page: state.currentPage + 1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _EmployeeRow extends ConsumerWidget {
  const _EmployeeRow({required this.employee});

  final ManagedEmployee employee;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUser = ref.watch(authNotifierProvider).user;
    final isSelf = currentUser?.id == employee.id;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: employee.isActive ? AppTheme.primaryColor.withOpacity(0.1) : Colors.grey.shade200,
            child: Text(
              employee.name.isNotEmpty ? employee.name[0].toUpperCase() : '?',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: employee.isActive ? AppTheme.primaryColor : Colors.grey,
              ),
            ),
          ),
          const SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        employee.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                      ),
                    ),
                    if (isSelf) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: Colors.blue.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'Anda',
                          style: TextStyle(fontSize: 10, color: Colors.blue, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  employee.branchName?.isNotEmpty == true
                      ? '${employee.branchName} • ${employee.email}'
                      : employee.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: (employee.isActive ? AppTheme.successColor : Colors.grey).withOpacity(0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              employee.isActive ? 'Aktif' : 'Nonaktif',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: employee.isActive ? AppTheme.successColor : Colors.grey,
              ),
            ),
          ),
          const SizedBox(width: 4),

          IconButton(
            icon: const Icon(Icons.edit_outlined, size: 19),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: () => showEmployeeFormDialog(context, employee: employee),
          ),

          IconButton(
            icon: Icon(
              Icons.person_off_outlined,
              size: 19,
              color: isSelf ? Colors.grey.shade300 : AppTheme.errorColor,
            ),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            tooltip: isSelf ? 'Tidak bisa nonaktifkan akun sendiri' : 'Nonaktifkan',
            onPressed: isSelf || !employee.isActive
                ? null
                : () async {
                    final confirmed = await showConfirmDialog(
                      context,
                      title: 'Nonaktifkan Karyawan?',
                      message:
                          '"${employee.name}" tidak bisa login setelah dinonaktifkan. Riwayat transaksinya tetap tersimpan.',
                      confirmLabel: 'Nonaktifkan',
                    );
                    if (!confirmed) return;

                    final error = await ref.read(employeeManagementProvider.notifier).deactivate(employee.id);
                    if (error != null && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
                    }
                  },
          ),
        ],
      ),
    );
  }
}