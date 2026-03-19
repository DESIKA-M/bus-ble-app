// lib/services/rssi_filter.dart
// RSSI averaging filter — maintains a rolling window of the last N readings
// and computes a smoothed average to reduce noise from BLE RSSI fluctuations.

class RssiFilter {
  final int windowSize;         // Number of samples to average (default: 3)
  final List<int> _readings = [];

  // Threshold above which the bus is considered "nearby" (in dBm).
  // RSSI is negative; -65 dBm is approximately 3–5 metres.
  static const int nearbyThreshold = -65;

  RssiFilter({this.windowSize = 3});

  /// Add a new RSSI [sample] (negative integer, e.g. -72).
  void addSample(int sample) {
    _readings.add(sample);
    // Keep only the most recent [windowSize] readings.
    if (_readings.length > windowSize) {
      _readings.removeAt(0);
    }
  }

  /// Compute the average RSSI across all stored readings.
  /// Returns 0 if no readings have been recorded yet.
  double get average {
    if (_readings.isEmpty) return 0;
    final sum = _readings.fold<int>(0, (acc, v) => acc + v);
    return sum / _readings.length;
  }

  /// Returns true when the averaged RSSI indicates the bus is nearby.
  /// A full window of [windowSize] readings is required before making
  /// a determination to avoid false positives from a single strong ping.
  bool get isNearby {
    if (_readings.length < windowSize) return false;
    return average > nearbyThreshold;
  }

  /// Reset all stored readings (e.g. when scanning restarts).
  void reset() => _readings.clear();

  /// Human-readable summary for debugging.
  @override
  String toString() =>
      'RssiFilter(samples: $_readings, avg: ${average.toStringAsFixed(1)} dBm, nearby: $isNearby)';
}
