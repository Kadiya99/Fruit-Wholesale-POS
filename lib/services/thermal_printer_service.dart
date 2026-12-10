import 'dart:io';

import 'package:flutter/services.dart';

import '../models/shop_settings.dart';

class PairedBluetoothDevice {
  final String name;
  final String address;

  const PairedBluetoothDevice({
    required this.name,
    required this.address,
  });
}

class ThermalPrinterService {
  static const _btChannel = MethodChannel('com.fruitpos/bluetooth_printer');

  /// Sends raw ESC/POS bytes directly over Local Wi-Fi / LAN TCP socket (default port 9100).
  Future<void> printRawBytes({
    required String ip,
    required int port,
    required List<int> bytes,
    Duration timeout = const Duration(seconds: 6),
  }) async {
    final trimmedIp = ip.trim();
    if (trimmedIp.isEmpty) {
      throw ArgumentError('Printer IP address cannot be empty.');
    }

    Socket? socket;
    try {
      socket = await Socket.connect(trimmedIp, port, timeout: timeout);
      const chunkSize = 4096;
      for (int i = 0; i < bytes.length; i += chunkSize) {
        final end =
            (i + chunkSize < bytes.length) ? i + chunkSize : bytes.length;
        socket.add(bytes.sublist(i, end));
        await socket.flush();
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    } finally {
      await socket?.close();
    }
  }

  /// Queries paired Android Classic Bluetooth devices via native MethodChannel.
  Future<List<PairedBluetoothDevice>> getPairedBluetoothDevices() async {
    final raw = await _btChannel.invokeMethod<List<dynamic>>('getPairedDevices');
    if (raw == null) return const [];
    return raw
        .whereType<Map>()
        .map((m) => PairedBluetoothDevice(
              name: (m['name'] as String?) ?? 'Bluetooth Printer',
              address: (m['address'] as String?) ?? '',
            ))
        .where((d) => d.address.isNotEmpty)
        .toList();
  }

  /// Prints raw ESC/POS bytes over Classic Bluetooth SPP RFCOMM socket.
  Future<void> printBluetoothBytes({
    required String address,
    required List<int> bytes,
  }) async {
    final trimmed = address.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Please select a paired Bluetooth printer first.');
    }
    await _btChannel.invokeMethod<bool>('printBytes', {
      'address': trimmed,
      'bytes': Uint8List.fromList(bytes),
    });
  }

  /// Automatically prints via Wi-Fi TCP Socket or Bluetooth SPP based on user's printer setting.
  Future<void> printUsingSettings({
    required ShopSettings settings,
    required List<int> escPosBytes,
  }) {
    if (settings.printerType == PrinterConnectionType.bluetooth) {
      return printBluetoothBytes(
        address: settings.bluetoothPrinterAddress,
        bytes: escPosBytes,
      );
    }
    return printRawBytes(
      ip: settings.printerIp,
      port: settings.printerPort,
      bytes: escPosBytes,
    );
  }
}
