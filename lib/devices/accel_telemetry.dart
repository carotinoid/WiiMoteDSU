import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

class AccelSample {
  final int timestampMs;
  final double x;
  final double y;
  final double z;

  const AccelSample(this.timestampMs, this.x, this.y, this.z);

  double get magnitude => math.sqrt(x * x + y * y + z * z);
}

class AccelTelemetry extends ChangeNotifier {
  static const int maxSamples = 120;
  static const int notifyThrottleMs = 33;

  final List<AccelSample> _samples = [];
  int _lastNotifyMs = -notifyThrottleMs;

  double _latestX = 0.0;
  double _latestY = -1.0;
  double _latestZ = 0.0;
  double _peakG = 1.0;

  UnmodifiableListView<AccelSample> get samples =>
      UnmodifiableListView<AccelSample>(_samples);

  double get latestX => _latestX;
  double get latestY => _latestY;
  double get latestZ => _latestZ;
  double get peakG => _peakG;

  void recordSample(
    double x,
    double y,
    double z, {
    int? nowMs,
  }) {
    final ts = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final sample = AccelSample(ts, x, y, z);

    _samples.add(sample);
    if (_samples.length > maxSamples) {
      _samples.removeAt(0);
    }

    _latestX = x;
    _latestY = y;
    _latestZ = z;

    double peak = 0.0;
    for (final s in _samples) {
      final mag = s.magnitude;
      if (mag > peak) peak = mag;
    }
    _peakG = peak;

    if ((ts - _lastNotifyMs) >= notifyThrottleMs) {
      _lastNotifyMs = ts;
      notifyListeners();
    }
  }
}
