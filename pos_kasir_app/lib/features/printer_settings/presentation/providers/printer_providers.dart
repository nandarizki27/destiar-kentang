import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/printing/esc_pos_formatter.dart';
import '../../../../core/printing/printer_service.dart';
import '../../../../features/order/domain/entities/order.dart';
import '../../../printer_settings/domain/entities/printer_config.dart';

// ── Provider SharedPreferences ───────────────────────────────────────────

final Provider<Future<SharedPreferences>> sharedPreferencesProvider =
    Provider<Future<SharedPreferences>>((ref) => SharedPreferences.getInstance());

// ── Provider config yang tersimpan ──────────────────────────────────────

class PrinterConfigNotifier extends StateNotifier<PrinterConfig> {
  PrinterConfigNotifier() : super(const PrinterConfig.empty()) {
    _load();
  }

  static const _kPrefix = 'printer_';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = PrinterConfig.fromMap({
      'printer1_name': prefs.getString('${_kPrefix}1_name'),
      'printer1_address': prefs.getString('${_kPrefix}1_address'),
      'printer2_name': prefs.getString('${_kPrefix}2_name'),
      'printer2_address': prefs.getString('${_kPrefix}2_address'),
    });
  }

  Future<void> savePrinter1(String name, String address) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('${_kPrefix}1_name', name);
    await prefs.setString('${_kPrefix}1_address', address);
    state = state.copyWith(printer1Name: name, printer1Address: address);
  }

  Future<void> savePrinter2(String name, String address) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('${_kPrefix}2_name', name);
    await prefs.setString('${_kPrefix}2_address', address);
    state = state.copyWith(printer2Name: name, printer2Address: address);
  }

  Future<void> clearPrinter1() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('${_kPrefix}1_name');
    await prefs.remove('${_kPrefix}1_address');
    state = state.copyWith(clearPrinter1: true);
  }

  Future<void> clearPrinter2() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('${_kPrefix}2_name');
    await prefs.remove('${_kPrefix}2_address');
    state = state.copyWith(clearPrinter2: true);
  }
}

final StateNotifierProvider<PrinterConfigNotifier, PrinterConfig>
    printerConfigProvider =
    StateNotifierProvider<PrinterConfigNotifier, PrinterConfig>(
        (ref) => PrinterConfigNotifier());

// ── Provider PrinterService (singleton per app session) ─────────────────

final Provider<PrinterService> printer1ServiceProvider =
    Provider<PrinterService>((ref) => createPrinterService());

final Provider<PrinterService> printer2ServiceProvider =
    Provider<PrinterService>((ref) => createPrinterService());

// ── PrintJobNotifier — eksekusi cetak + state loading/error ─────────────

enum PrintJobStatus { idle, connecting, printing, done, error }

class PrintJobState {
  const PrintJobState({
    this.status = PrintJobStatus.idle,
    this.errorMessage,
  });

  final PrintJobStatus status;
  final String? errorMessage;

  PrintJobState copyWith({PrintJobStatus? status, String? errorMessage}) =>
      PrintJobState(
        status: status ?? this.status,
        errorMessage: errorMessage,
      );
}

class PrintJobNotifier extends StateNotifier<PrintJobState> {
  PrintJobNotifier(this._ref) : super(const PrintJobState());

  final Ref _ref;

  /// Cetak otomatis struk pembeli dan tiket dapur sekaligus dalam 1 aksi
  Future<void> printAllReceipts(OrderEntity order) async {
    final config = _ref.read(printerConfigProvider);

    if (!config.hasPrinter1) {
      state = state.copyWith(
        status: PrintJobStatus.error,
        errorMessage: 'Printer 1 (Struk Pembeli) belum diatur di Pengaturan Printer.',
      );
      return;
    }

    try {
      // 1. Cetak Struk Pembeli ke Printer 1
      final service1 = _ref.read(printer1ServiceProvider);
      final customerSuccess = await _executePrint(
        service: service1,
        configAddress: config.printer1Address,
        configName: config.printer1Name,
        bytes: EscPosFormatter.customerReceipt(order),
      );

      if (!customerSuccess) {
        return;
      }

      // 2. Cek apakah Printer 2 (Dapur) aktif & terkonfigurasi
      if (config.hasPrinter2) {
        final isSameDevice = config.printer1Address == config.printer2Address;

        if (isSameDevice) {
          await Future.delayed(const Duration(milliseconds: 600));
          await service1.printBytes(
            Uint8List.fromList(EscPosFormatter.kitchenTicket(order)),
          );
        } else {
          final service2 = _ref.read(printer2ServiceProvider);
          await _executePrint(
            service: service2,
            configAddress: config.printer2Address,
            configName: config.printer2Name,
            bytes: EscPosFormatter.kitchenTicket(order),
            ignoreConnectionError: true,
          );
        }
      }

      state = state.copyWith(status: PrintJobStatus.done);
    } catch (e) {
      state = state.copyWith(
        status: PrintJobStatus.error,
        errorMessage: 'Terjadi kesalahan saat mencetak: $e',
      );
    }
  }

  /// Tes cetak printer 1 atau 2 dengan nama mitra dan cabang
  Future<bool> testPrint(
    int printerNumber, {
    String storeName = 'Cimol Stick Kentang',
    String branchName = 'Cabang Utama',
  }) async {
    final config = _ref.read(printerConfigProvider);

    final isPrinter1 = printerNumber == 1;
    final address = isPrinter1 ? config.printer1Address : config.printer2Address;
    final name = isPrinter1 ? config.printer1Name : config.printer2Name;
    final service = isPrinter1
        ? _ref.read(printer1ServiceProvider)
        : _ref.read(printer2ServiceProvider);

    if (address == null) {
      state = state.copyWith(
        status: PrintJobStatus.error,
        errorMessage: 'Printer $printerNumber belum diatur.',
      );
      return false;
    }

    final testBytes = EscPosFormatter.testReceipt(
      printerNumber: printerNumber,
      storeName: storeName,
      branchName: branchName,
    );

    final success = await _executePrint(
      service: service,
      configAddress: address,
      configName: name,
      bytes: testBytes,
    );

    if (success) {
      state = state.copyWith(status: PrintJobStatus.done);
    }
    return success;
  }

  /// Cetak struk pembeli secara manual
  Future<void> printCustomerReceipt(OrderEntity order) async {
    final success = await _executePrint(
      service: _ref.read(printer1ServiceProvider),
      configAddress: _ref.read(printerConfigProvider).printer1Address,
      configName: _ref.read(printerConfigProvider).printer1Name,
      bytes: EscPosFormatter.customerReceipt(order),
    );

    if (success) {
      state = state.copyWith(status: PrintJobStatus.done);
    }
  }

  /// Cetak tiket dapur secara manual
  Future<void> printKitchenTicket(OrderEntity order) async {
    final config = _ref.read(printerConfigProvider);
    if (!config.hasPrinter2) {
      state = state.copyWith(
        status: PrintJobStatus.error,
        errorMessage: 'Printer dapur belum dikonfigurasi. Atur di Pengaturan Printer.',
      );
      return;
    }

    final success = await _executePrint(
      service: _ref.read(printer2ServiceProvider),
      configAddress: config.printer2Address,
      configName: config.printer2Name,
      bytes: EscPosFormatter.kitchenTicket(order),
    );

    if (success) {
      state = state.copyWith(status: PrintJobStatus.done);
    }
  }

  Future<bool> _executePrint({
    required PrinterService service,
    required String? configAddress,
    required String? configName,
    required List<int> bytes,
    bool ignoreConnectionError = false,
  }) async {
    if (configAddress == null) {
      if (!ignoreConnectionError) {
        state = state.copyWith(
          status: PrintJobStatus.error,
          errorMessage: 'Printer belum dikonfigurasi. Atur di Pengaturan Printer.',
        );
      }
      return false;
    }

    // Sambungkan jika belum terhubung atau device berbeda
    if (!service.isConnected || service.connectedDevice?.address != configAddress) {
      state = state.copyWith(status: PrintJobStatus.connecting);
      final connected = await service.connect(
        PrinterDevice(name: configName ?? 'Printer', address: configAddress),
      );

      if (!connected) {
        if (!ignoreConnectionError) {
          state = state.copyWith(
            status: PrintJobStatus.error,
            errorMessage: 'Gagal terhubung ke $configName. Pastikan Bluetooth aktif dan printer menyala.',
          );
        }
        return false;
      }
    }

    state = state.copyWith(status: PrintJobStatus.printing);
    final result = await service.printBytes(
      bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
    );

    if (!result.success) {
      if (!ignoreConnectionError) {
        state = state.copyWith(
          status: PrintJobStatus.error,
          errorMessage: result.errorMessage ?? 'Gagal mengirim data cetak.',
        );
      }
      return false;
    }

    return true;
  }

  void reset() => state = const PrintJobState();
}

final StateNotifierProvider<PrintJobNotifier, PrintJobState> printJobProvider =
    StateNotifierProvider<PrintJobNotifier, PrintJobState>(
        (ref) => PrintJobNotifier(ref));