import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class InputDebugState extends ChangeNotifier {
  static const String _kEnabledKey = 'input_debug_popup_enabled';
  static const double spinMagnitudeThresholdG = 2.0;
  static const double spinJerkThresholdG = 1.5;
  static const int _accelNotifyThrottleMs = 60;

  static const List<String> _displayOrder = [
    'D_UP',
    'D_DOWN',
    'D_LEFT',
    'D_RIGHT',
    '1',
    '2',
    'A',
    'B',
    'MINUS',
    'HOME',
    'PLUS',
    'recenter',
    'L',
    'ZL',
    'R',
    'ZR',
    'x',
    'y',
    'a',
    'b',
  ];

  static const Map<String, String> _keyLabels = {
    'D_UP': '↑',
    'D_DOWN': '↓',
    'D_LEFT': '←',
    'D_RIGHT': '→',
    '1': '1',
    '2': '2',
    'A': 'A',
    'B': 'B',
    'MINUS': '-',
    'HOME': 'HOME',
    'PLUS': '+',
    'recenter': 'RECENTER',
    'L': 'L',
    'ZL': 'ZL',
    'R': 'R',
    'ZR': 'ZR',
    'x': 'X',
    'y': 'Y',
    'a': 'a',
    'b': 'b',
  };

  final SharedPreferences preferences;
  final Duration spinHoldDuration;

  bool _enabled;
  final Set<String> _activeKeys = {};

  bool _isSpinning = false;
  String _spinSource = '';
  double _lastAccelMagnitudeG = 0.0;
  double _lastSpinPeakG = 0.0;
  int _spinCount = 0;

  double? _prevX;
  double? _prevY;
  double? _prevZ;
  int _lastAccelNotifyMs = -_accelNotifyThrottleMs;
  Timer? _spinHoldTimer;

  InputDebugState(
    this.preferences,
    this._enabled, {
    this.spinHoldDuration = const Duration(milliseconds: 350),
  });

  factory InputDebugState.getSettings(SharedPreferences preferences) {
    final enabled = preferences.getBool(_kEnabledKey) ?? false;
    return InputDebugState(preferences, enabled);
  }

  bool get enabled => _enabled;
  Set<String> get activeKeys => Set<String>.unmodifiable(_activeKeys);
  bool get isOneTwoCombo =>
      _activeKeys.contains('1') && _activeKeys.contains('2');

  bool get isSpinning => _isSpinning;
  String get spinSource => _spinSource;
  double get lastAccelMagnitudeG => _lastAccelMagnitudeG;
  double get lastSpinPeakG => _lastSpinPeakG;
  int get spinCount => _spinCount;

  List<String> get formattedActiveKeys {
    final result = <String>[];
    for (final key in _displayOrder) {
      if (_activeKeys.contains(key)) {
        result.add(_keyLabels[key] ?? key);
      }
    }
    final extras = _activeKeys
        .where((key) => !_keyLabels.containsKey(key))
        .toList()
      ..sort();
    result.addAll(extras);
    return result;
  }

  static bool _isAnalogAxisKey(String btnType) {
    return btnType.startsWith('LEFT_ANALOG_') ||
        btnType.startsWith('RIGHT_ANALOG_');
  }

  void setEnabled(bool value) {
    if (_enabled == value) return;
    _enabled = value;
    preferences.setBool(_kEnabledKey, value);
    notifyListeners();
  }

  bool _applyKey(String btnType, int value) {
    if (_isAnalogAxisKey(btnType)) return false;
    if (value > 0) {
      return _activeKeys.add(btnType);
    } else {
      return _activeKeys.remove(btnType);
    }
  }

  void updateKey(String btnType, int value) {
    if (_applyKey(btnType, value)) {
      notifyListeners();
    }
  }

  void updateKeys(Map<String, int> states) {
    bool changed = false;
    states.forEach((key, value) {
      if (_applyKey(key, value)) {
        changed = true;
      }
    });
    if (changed) {
      notifyListeners();
    }
  }

  void clearKeys() {
    if (_activeKeys.isEmpty) return;
    _activeKeys.clear();
    notifyListeners();
  }

  void recordAccelSample(
    double x,
    double y,
    double z, {
    bool virtualShake = false,
    int? nowMs,
  }) {
    final mag = math.sqrt(x * x + y * y + z * z);
    final double jerk;
    if (_prevX == null || _prevY == null || _prevZ == null) {
      jerk = 0.0;
    } else {
      final dx = x - _prevX!;
      final dy = y - _prevY!;
      final dz = z - _prevZ!;
      jerk = math.sqrt(dx * dx + dy * dy + dz * dz);
    }

    _prevX = x;
    _prevY = y;
    _prevZ = z;
    _lastAccelMagnitudeG = mag;

    final ts = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final triggered = virtualShake ||
        mag >= spinMagnitudeThresholdG ||
        jerk >= spinJerkThresholdG;

    if (triggered) {
      if (!_isSpinning) {
        _spinCount += 1;
        _lastSpinPeakG = mag;
      } else {
        _lastSpinPeakG = math.max(_lastSpinPeakG, mag);
      }
      _isSpinning = true;
      _spinSource = virtualShake ? 'VIRTUAL' : 'SHAKE';
      _spinHoldTimer?.cancel();
      _spinHoldTimer = Timer(spinHoldDuration, () {
        _isSpinning = false;
        _spinSource = '';
        notifyListeners();
      });
      _lastAccelNotifyMs = ts;
      notifyListeners();
    } else if (_enabled && (ts - _lastAccelNotifyMs) >= _accelNotifyThrottleMs) {
      _lastAccelNotifyMs = ts;
      notifyListeners();
    }
  }

  void clear() {
    _enabled = false;
    _activeKeys.clear();
    _spinHoldTimer?.cancel();
    _spinHoldTimer = null;
    _isSpinning = false;
    _spinSource = '';
    _lastAccelMagnitudeG = 0.0;
    _lastSpinPeakG = 0.0;
    _spinCount = 0;
    _prevX = null;
    _prevY = null;
    _prevZ = null;
    preferences.setBool(_kEnabledKey, false);
    notifyListeners();
  }

  @override
  void dispose() {
    _spinHoldTimer?.cancel();
    _spinHoldTimer = null;
    super.dispose();
  }
}
