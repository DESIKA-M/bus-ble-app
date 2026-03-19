// lib/services/ble_service.dart
import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'rssi_filter.dart';

typedef OnBusMatchedCallback = void Function(String busRoute, double avgRssi);
typedef OnStatusCallback = void Function(String status);

class BleService {
  final Map<String, RssiFilter> _rssiFilters = {};
  StreamSubscription? _scanSubscription;
  bool _isScanning = false;

  OnBusMatchedCallback? onBusMatched;
  OnStatusCallback? onStatus;

  bool get isScanning => _isScanning;

  Future<void> startScan(String targetInput) async {
    if (_isScanning) await stopScan();

    _rssiFilters.clear();
    _isScanning = true;
    onStatus?.call('Scanning for "$targetInput"...');

    await FlutterBluePlus.startScan(
      timeout: const Duration(minutes: 10),
      continuousUpdates: true,
      androidScanMode: AndroidScanMode.lowLatency,
    );

    // Use onScanResults (works for all flutter_blue_plus versions)
    _scanSubscription = FlutterBluePlus.onScanResults.listen(
      (results) {
        for (final result in results) {
          _handleScanResult(result, targetInput.toUpperCase().trim());
        }
      },
      onError: (e) => onStatus?.call('BLE error: $e'),
    );
  }

  Future<void> stopScan() async {
    await _scanSubscription?.cancel();
    _scanSubscription = null;
    await FlutterBluePlus.stopScan();
    _isScanning = false;
    _rssiFilters.clear();
    onStatus?.call('Scan stopped.');
  }

  void _handleScanResult(ScanResult result, String target) {
    final advData = result.advertisementData;

    // ── Try manufacturer data first ────────────────────────────────────────
    String? busRoute;

    if (advData.manufacturerData.isNotEmpty) {
      final rawBytes = advData.manufacturerData.values.first;
      busRoute = _parseBusRoute(rawBytes);
      onStatus?.call(
        'Device: ${result.device.remoteId.str.substring(0, 8)}… '
        'MFR bytes: $rawBytes → route: "$busRoute" RSSI:${result.rssi}',
      );
    }

    // ── Fallback: try reading device name ─────────────────────────────────
    // Useful for testing with nRF Connect or if manufacturer data fails
    if (busRoute == null || busRoute.isEmpty) {
      final name = advData.advName.toUpperCase().trim();
      if (name.isNotEmpty) {
        busRoute = name
            .replaceAll('BUS_', '')
            .replaceAll('BUSBEACON_', '')
            .trim();
        if (busRoute.isNotEmpty) {
          onStatus?.call('Found via name: "$busRoute" RSSI:${result.rssi}');
        }
      }
    }

    if (busRoute == null || busRoute.isEmpty) return;

    // ── Match check ────────────────────────────────────────────────────────
    if (!_isMatch(busRoute, target)) return;

    // ── RSSI filter ────────────────────────────────────────────────────────
    final deviceId = result.device.remoteId.str;
    _rssiFilters.putIfAbsent(deviceId, () => RssiFilter(windowSize: 3));
    _rssiFilters[deviceId]!.addSample(result.rssi);

    final filter = _rssiFilters[deviceId]!;
    onStatus?.call(
      '✓ MATCH "$busRoute" | avg RSSI: ${filter.average.toStringAsFixed(1)} dBm '
      '| nearby: ${filter.isNearby}',
    );

    if (filter.isNearby) {
      onBusMatched?.call(busRoute, filter.average);
    }
  }

  String? _parseBusRoute(List<int> bytes) {
    // Need at least 3 bytes: 2 Company ID + 1 route char
    if (bytes.length < 3) return null;

    // Skip first 2 bytes (Company ID = 0xFF 0xFF)
    final routeBytes = bytes.sublist(2);
    if (routeBytes.isEmpty) return null;

    // Validate printable ASCII (0x20–0x7E)
    for (final b in routeBytes) {
      if (b < 0x20 || b > 0x7E) return null;
    }

    return String.fromCharCodes(routeBytes).trim().toUpperCase();
  }

  bool _isMatch(String busRoute, String target) {
    return busRoute == target || busRoute.contains(target);
  }

  Future<void> dispose() async {
    await stopScan();
  }
}