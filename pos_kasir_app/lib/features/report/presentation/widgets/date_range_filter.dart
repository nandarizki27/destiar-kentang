import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../providers/report_providers.dart';

class DateRangeFilter extends ConsumerWidget {
  const DateRangeFilter({super.key});

  static final _fmt = DateFormat('dd MMM yyyy');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(reportProvider);
    final notifier = ref.read(reportProvider.notifier);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _PresetChip(
            label: 'Hari Ini',
            selected: state.preset == DatePreset.today,
            onTap: () => notifier.applyPreset(DatePreset.today),
          ),
          const SizedBox(width: 8),
          _PresetChip(
            label: '7 Hari',
            selected: state.preset == DatePreset.last7Days,
            onTap: () => notifier.applyPreset(DatePreset.last7Days),
          ),
          const SizedBox(width: 8),
          _PresetChip(
            label: '30 Hari',
            selected: state.preset == DatePreset.last30Days,
            onTap: () => notifier.applyPreset(DatePreset.last30Days),
          ),
          const SizedBox(width: 8),
          _PresetChip(
            label: state.preset == DatePreset.custom && state.dateFrom != null
                ? '${_fmt.format(state.dateFrom!)} - ${_fmt.format(state.dateTo!)}'
                : 'Custom',
            selected: state.preset == DatePreset.custom,
            icon: Icons.calendar_month_outlined,
            onTap: () async {
              final now = DateTime.now();
              final range = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2024),
                lastDate: now,
                initialDateRange: state.dateFrom != null
                    ? DateTimeRange(start: state.dateFrom!, end: state.dateTo!)
                    : DateTimeRange(
                        start: now.subtract(const Duration(days: 6)),
                        end: now,
                      ),
                builder: (context, child) => Theme(
                  data: Theme.of(context).copyWith(
                    colorScheme: const ColorScheme.light(primary: AppTheme.primaryColor),
                  ),
                  child: child!,
                ),
              );
              if (range != null) {
                notifier.applyCustomRange(range.start, range.end);
              }
            },
          ),
        ],
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({required this.label, required this.selected, required this.onTap, this.icon});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryColor : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? AppTheme.primaryColor : Colors.grey.shade300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: selected ? Colors.white : Colors.grey[600]),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                color: selected ? Colors.white : Colors.grey[700],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
