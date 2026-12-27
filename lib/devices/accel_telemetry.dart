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
  bool _isVirtualShakeActive = false;

  UnmodifiableListView<AccelSample> get samples =>
      UnmodifiableListView<AccelSample>(_samples);

  double get latestX => _latestX;
  double get latestY => _latestY;
  double get latestZ => _latestZ;
  double get peakG => _peakG;
  bool get isVirtualShakeActive => _isVirtualShakeActive;

  void recordSample(
    double x,
    double y,
    double z, {
    bool virtualShake = false,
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

    final shakeStateChanged = _isVirtualShakeActive != virtualShake;
    _isVirtualShakeActive = virtualShake;

    if (shakeStateChanged || (ts - _lastNotifyMs) >= notifyThrottleMs) {
      _lastNotifyMs = ts;
      notifyListeners();
    }
  }
}
