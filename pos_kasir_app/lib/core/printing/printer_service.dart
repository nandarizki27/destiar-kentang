import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:blue_thermal_printer/blue_thermal_printer.dart';

abstract class PrinterService {
  Future<List<PrinterDevice>> scanDevices();
  Future<bool> connect(PrinterDevice device);
  Future<void> disconnect();
  Future<PrintResult> printBytes(Uint8List bytes);
  bool get isConnected;
  PrinterDevice? get connectedDevice;
}

class PrinterDevice {
  const PrinterDevice({required this.name, required this.address});
  final String name;
  final String address;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PrinterDevice &&
          runtimeType == other.runtimeType &&
          address == other.address;

  @override
  int get hashCode => address.hashCode;
}

class PrintResult {
  const PrintResult.success() : success = true, errorMessage = null;
  const PrintResult.failure(this.errorMessage) : success = false;
  final bool success;
  final String? errorMessage;
}

/// Bluetooth - Android native
class BluetoothPrinterService implements PrinterService {
  final BlueThermalPrinter _bluetooth = BlueThermalPrinter.instance;
  PrinterDevice? _connectedDevice;

  @override
  PrinterDevice? get connectedDevice => _connectedDevice;

  @override
  bool get isConnected => _connectedDevice != null;

  @override
  Future<List<PrinterDevice>> scanDevices() async {
    try {
      final List<BluetoothDevice> devices = await _bluetooth.getBondedDevices();
      return devices
          .map((d) => PrinterDevice(
                name: d.name ?? 'Unknown Device',
                address: d.address ?? '',
              ))
          .toList();
    } catch (e) {
      debugPrint('Error getBondedDevices: $e');
      return [];
    }
  }

  @override
  Future<bool> connect(PrinterDevice device) async {
    try {
      final bool alreadyConnected = await _bluetooth.isConnected ?? false;
      if (alreadyConnected && _connectedDevice?.address == device.address) {
        return true;
      }

      if (alreadyConnected) {
        await _bluetooth.disconnect();
        await Future.delayed(const Duration(milliseconds: 300));
      }

      final btDevice = BluetoothDevice(device.name, device.address);
      await _bluetooth.connect(btDevice);

      // Beri sedikit jeda handshake Bluetooth
      await Future.delayed(const Duration(milliseconds: 400));

      final bool connected = await _bluetooth.isConnected ?? false;
      if (connected) {
        _connectedDevice = device;
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Error connecting printer: $e');
      return false;
    }
  }

  @override
  Future<void> disconnect() async {
    try {
      await _bluetooth.disconnect();
    } catch (e) {
      debugPrint('Error disconnecting printer: $e');
    } finally {
      _connectedDevice = null;
    }
  }

  @override
  Future<PrintResult> printBytes(Uint8List bytes) async {
    try {
      final bool connected = await _bluetooth.isConnected ?? false;
      if (!connected) {
        return const PrintResult.failure('Printer belum terhubung.');
      }
      await _bluetooth.writeBytes(bytes);
      return const PrintResult.success();
    } catch (e) {
      return PrintResult.failure('Gagal mencetak: $e');
    }
  }
}

/// Web fallback
class WebPrinterService implements PrinterService {
  @override PrinterDevice? get connectedDevice => null;
  @override bool get isConnected => false;
  @override Future<List<PrinterDevice>> scanDevices() async => [];
  @override Future<bool> connect(PrinterDevice device) async => false;
  @override Future<void> disconnect() async {}
  @override
  Future<PrintResult> printBytes(Uint8List bytes) async {
    return const PrintResult.failure(
      'Cetak via Bluetooth tidak tersedia di browser. '
      'Gunakan aplikasi Android untuk mencetak struk.',
    );
  }
}

PrinterService createPrinterService() {
  if (kIsWeb) return WebPrinterService();
  return BluetoothPrinterService();
}