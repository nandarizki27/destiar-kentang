import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../providers/printer_providers.dart';
import '../../../../core/printing/printer_service.dart';

class PrinterSettingsScreen extends ConsumerStatefulWidget {
  const PrinterSettingsScreen({super.key});

  @override
  ConsumerState<PrinterSettingsScreen> createState() =>
      _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState
    extends ConsumerState<PrinterSettingsScreen> {
  List<PrinterDevice> _devices = [];
  bool _isScanning = false;

  Future<void> _scan() async {
    setState(() {
      _isScanning = true;
      _devices = [];
    });

    final service = ref.read(printer1ServiceProvider);
    final devices = await service.scanDevices();

    setState(() {
      _devices = devices;
      _isScanning = false;
    });

    if (devices.isEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tidak ada perangkat Bluetooth yang terpasang (bonded). '
            'Pair printer dulu di pengaturan Bluetooth sistem.',
          ),
        ),
      );
    }
  }

  Future<void> _handleTestPrint(int printerNumber) async {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Mengirim tes cetak ke Printer $printerNumber...')),
    );

    // Membaca data user yang sedang login dari provider Auth
    final user = ref.read(authNotifierProvider).user;
    final storeName = user?.storeName ?? 'VECTRA POS';
    final branchName = user?.branchName ?? '';

    final ok = await ref.read(printJobProvider.notifier).testPrint(
          printerNumber,
          storeName: storeName,
          branchName: branchName,
        );

    if (!mounted) return;

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tes cetak Printer $printerNumber berhasil!')),
      );
    } else {
      final err = ref.read(printJobProvider).errorMessage;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err ?? 'Gagal melakukan tes cetak.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(printerConfigProvider);
    final configNotifier = ref.read(printerConfigProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan Printer')),
      body: kIsWeb
          ? _buildWebNotice()
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Info ──────────────────────────────────────────────
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Pastikan printer sudah di-pair lewat pengaturan '
                      'Bluetooth di sistem Android sebelum memilih di sini. '
                      'Kertas 58mm, protokol ESC/POS.',
                      style: TextStyle(fontSize: 13, color: Colors.blueGrey),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Tombol Scan ───────────────────────────────────────
                  OutlinedButton.icon(
                    onPressed: _isScanning ? null : _scan,
                    icon: _isScanning
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.bluetooth_searching),
                    label: Text(_isScanning ? 'Mencari...' : 'Cari Perangkat Bluetooth'),
                  ),
                  const SizedBox(height: 20),

                  // ── Printer 1: Struk Pembeli ──────────────────────────
                  _PrinterSlot(
                    label: 'Printer 1 — Struk Pembeli',
                    description: 'Wajib. Mencetak struk untuk pembeli '
                        'setelah setiap transaksi.',
                    icon: Icons.receipt_long_outlined,
                    configuredName: config.printer1Name,
                    configuredAddress: config.printer1Address,
                    devices: _devices,
                    onSelect: (device) =>
                        configNotifier.savePrinter1(device.name, device.address),
                    onClear: configNotifier.clearPrinter1,
                    onTest: config.hasPrinter1
                        ? () => _handleTestPrint(1)
                        : null,
                  ),
                  const SizedBox(height: 16),

                  // ── Printer 2: Dapur (opsional) ───────────────────────
                  _PrinterSlot(
                    label: 'Printer 2 — Dapur (Opsional)',
                    description: 'Opsional. Mencetak tiket berisi daftar item '
                        'untuk bagian dapur/produksi.',
                    icon: Icons.restaurant_outlined,
                    configuredName: config.printer2Name,
                    configuredAddress: config.printer2Address,
                    devices: _devices,
                    onSelect: (device) =>
                        configNotifier.savePrinter2(device.name, device.address),
                    onClear: configNotifier.clearPrinter2,
                    onTest: config.hasPrinter2
                        ? () => _handleTestPrint(2)
                        : null,
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildWebNotice() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bluetooth_disabled, size: 56, color: Colors.grey),
            SizedBox(height: 16),
            Text(
              'Pengaturan Printer tidak tersedia di browser.',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 8),
            Text(
              'Instal aplikasi sebagai APK Android di tablet kasir untuk '
              'menggunakan fitur cetak struk via Bluetooth.',
              style: TextStyle(color: Colors.grey),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _PrinterSlot extends StatelessWidget {
  const _PrinterSlot({
    required this.label,
    required this.description,
    required this.icon,
    required this.configuredName,
    required this.configuredAddress,
    required this.devices,
    required this.onSelect,
    required this.onClear,
    this.onTest,
  });

  final String label;
  final String description;
  final IconData icon;
  final String? configuredName;
  final String? configuredAddress;
  final List<PrinterDevice> devices;
  final void Function(PrinterDevice) onSelect;
  final VoidCallback onClear;
  final VoidCallback? onTest;

  bool get _isConfigured =>
      configuredAddress != null && configuredAddress!.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _isConfigured ? AppTheme.successColor : Colors.grey.shade300,
          width: _isConfigured ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: AppTheme.primaryColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(label,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 14)),
              ),
              if (_isConfigured) ...[
                if (onTest != null)
                  TextButton(onPressed: onTest, child: const Text('Tes')),
                IconButton(
                  icon: const Icon(Icons.close, size: 18, color: Colors.grey),
                  tooltip: 'Hapus konfigurasi',
                  onPressed: onClear,
                ),
              ],
            ],
          ),
          Text(description,
              style: TextStyle(fontSize: 12, color: Colors.grey[600])),
          const SizedBox(height: 10),
          if (_isConfigured)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.successColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle,
                      size: 16, color: AppTheme.successColor),
                  const SizedBox(width: 6),
                  Text(configuredName ?? configuredAddress!,
                      style: const TextStyle(
                          fontSize: 13, color: AppTheme.successColor)),
                ],
              ),
            )
          else if (devices.isEmpty)
            const Text('Scan perangkat dulu lalu pilih printer.',
                style: TextStyle(fontSize: 12, color: Colors.grey))
          else
            Column(
              children: devices
                  .map((d) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.print_outlined),
                        title: Text(d.name),
                        subtitle: Text(d.address,
                            style: const TextStyle(fontSize: 11)),
                        onTap: () => onSelect(d),
                      ))
                  .toList(),
            ),
        ],
      ),
    );
  }
}