import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../employee_management/presentation/providers/employee_management_providers.dart';
import '../providers/report_providers.dart';

class CashierDropdownFilter extends ConsumerWidget {
  const CashierDropdownFilter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final employeeState = ref.watch(employeeManagementProvider);
    // Ambil selectedCashierId langsung dari reportProvider agar selalu sinkron
    final reportState = ref.watch(reportProvider);
    final selectedCashierId = reportState.selectedCashierId;

    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int?>(
          value: selectedCashierId,
          icon: const Icon(Icons.keyboard_arrow_down, size: 18),
          style: const TextStyle(fontSize: 13, color: Colors.black87),
          hint: const Row(
            children: [
              Icon(Icons.person_outline, size: 16, color: Colors.grey),
              SizedBox(width: 6),
              Text('Semua Kasir', style: TextStyle(fontSize: 13)),
            ],
          ),
          items: [
            const DropdownMenuItem<int?>(
              value: null,
              child: Row(
                children: [
                  Icon(Icons.people_outline, size: 16, color: Colors.grey),
                  SizedBox(width: 8),
                  Text('Semua Kasir'),
                ],
              ),
            ),
            for (final emp in employeeState.items)
              DropdownMenuItem<int?>(
                value: emp.id,
                child: Row(
                  children: [
                    const Icon(Icons.person_outline, size: 16, color: Colors.grey),
                    SizedBox(width: 8),
                    Text(
                      emp.branchName != null && emp.branchName!.isNotEmpty
                          ? '${emp.name} (${emp.branchName})'
                          : emp.name,
                    ),
                  ],
                ),
              ),
          ],
          onChanged: (val) {
            // Panggil filterByCashier langsung di ReportNotifier
            ref.read(reportProvider.notifier).filterByCashier(val);
          },
        ),
      ),
    );
  }
}