import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:wiimote_dsu/models/custom_layout.dart';

class TouchPointerSnapshot {
  final int pointerId;
  final Offset position;
  final double radiusMajor;
  final double radiusMinor;
  final double orientation;
  final bool startedOnOne;
  final bool startedOnTwoOnly;
  final bool isDpadOwner;
  final bool inBridgeActive;

  const TouchPointerSnapshot({
    required this.pointerId,
    required this.position,
    required this.radiusMajor,
    required this.radiusMinor,
    required this.orientation,
    required this.startedOnOne,
    required this.startedOnTwoOnly,
    required this.isDpadOwner,
    required this.inBridgeActive,
  });
}

enum TouchHapticCue {
  pressOne,
  comboOneTwo,
  releaseTwoKeepOne,
  releaseOneKeepTwo,
  pressTwo,
  pressShake,
  pressOther,
  dpadChange,
}

class TouchEngineResult {
  final Set<String> pressedButtons;
  final Set<String> pressedDpadKeys;
  final Set<String> visualDpadDirections;
  final bool shakeTriggered;
  final List<TouchHapticCue> hapticCues;
  final Map<String, int> dsuStateDiff;

  const TouchEngineResult({
    required this.pressedButtons,
    required this.pressedDpadKeys,
    required this.visualDpadDirections,
    required this.shakeTriggered,
    required this.hapticCues,
    required this.dsuStateDiff,
  });

  static const TouchEngineResult empty = TouchEngineResult(
    pressedButtons: {},
    pressedDpadKeys: {},
    visualDpadDirections: {},
    shakeTriggered: false,
    hapticCues: [],
    dsuStateDiff: {},
  );
}

class _ActivePointer {
  final int pointerId;
  Offset position;
  double radiusMajor;
  double radiusMinor;
  double orientation;
  bool isDpadOwner = false;
  bool startedOnOne = false;
  bool startedOnTwoOnly = false;
  bool inBridgeActive = false;
  Set<String> heldButtons = {};
  Set<String> heldVisualDirs = {};

  _ActivePointer({
    required this.pointerId,
    required this.position,
    required this.radiusMajor,
    required this.radiusMinor,
    required this.orientation,
  });
}

class TouchControllerEngine {
  static const double maxClampedTouchRadius = 80.0;

  static const Set<String> _dsuButtonIds = {
    '1',
    '2',
    'A',
    'B',
    'MINUS',
    'HOME',
    'PLUS',
    'recenter',
  };

  static const List<String> _dpadKeys = [
    'D_UP',
    'D_RIGHT',
    'D_DOWN',
    'D_LEFT',
  ];

  static const List<Set<String>> _sectors = [
    {'up'},
    {'up', 'right'},
    {'right'},
    {'right', 'down'},
    {'down'},
    {'down', 'left'},
    {'left'},
    {'left', 'up'},
  ];

  ControllerLayoutPreset _preset;
  Size _canvasSize;

  final Map<int, _ActivePointer> _pointers = {};
  Set<String> _prevButtons = {};
  Set<String> _prevDpadKeys = {};
  Set<String> _prevVisualDpadDirs = {};

  TouchControllerEngine({
    required ControllerLayoutPreset preset,
    required Size canvasSize,
  })  : _preset = preset,
        _canvasSize = canvasSize;

  ControllerLayoutPreset get preset => _preset;
  Size get canvasSize => _canvasSize;

  Set<String> get pressedButtons => Set<String>.unmodifiable(_prevButtons);
  Set<String> get pressedDpadKeys => Set<String>.unmodifiable(_prevDpadKeys);
  Set<String> get visualDpadDirections =>
      Set<String>.unmodifiable(_prevVisualDpadDirs);

  bool get isBridgeCurrentlyActive =>
      _pointers.values.any((p) => p.inBridgeActive);

  List<TouchPointerSnapshot> get pointerSnapshots => _pointers.values
      .map(
        (p) => TouchPointerSnapshot(
          pointerId: p.pointerId,
          position: p.position,
          radiusMajor: p.radiusMajor,
          radiusMinor: p.radiusMinor,
          orientation: p.orientation,
          startedOnOne: p.startedOnOne,
          startedOnTwoOnly: p.startedOnTwoOnly,
          isDpadOwner: p.isDpadOwner,
          inBridgeActive: p.inBridgeActive,
        ),
      )
      .toList(growable: false);

  TouchEngineResult updateGeometry(
    ControllerLayoutPreset preset,
    Size canvasSize,
  ) {
    _preset = preset;
    _canvasSize = canvasSize;
    return _evaluate();
  }

  static double _sanitizeRadius(double raw) {
    if (!raw.isFinite || raw < 0.0) return 0.0;
    return raw.clamp(0.0, maxClampedTouchRadius);
  }

  TouchEngineResult onPointerDown(
    int pointerId,
    Offset position, {
    double radiusMajor = 0.0,
    double radiusMinor = 0.0,
    double orientation = 0.0,
  }) {
    final pointer = _ActivePointer(
      pointerId: pointerId,
      position: position,
      radiusMajor: _sanitizeRadius(radiusMajor),
      radiusMinor: _sanitizeRadius(radiusMinor),
      orientation: orientation.isFinite ? orientation : 0.0,
    );

    final dpad = _preset.elementById('dpad');
    if (dpad != null && dpad.visible) {
      final dpadCenter = dpad.centerOn(_canvasSize);
      if ((position - dpadCenter).distance <= dpad.radius * 1.15) {
        pointer.isDpadOwner = true;
      }
    }

    _pointers[pointerId] = pointer;
    return _evaluate(newlyDownPointerId: pointerId);
  }

  TouchEngineResult onPointerMove(
    int pointerId,
    Offset position, {
    double radiusMajor = 0.0,
    double radiusMinor = 0.0,
    double orientation = 0.0,
  }) {
    final pointer = _pointers[pointerId];
    if (pointer == null) {
      return TouchEngineResult(
        pressedButtons: Set<String>.from(_prevButtons),
        pressedDpadKeys: Set<String>.from(_prevDpadKeys),
        visualDpadDirections: Set<String>.from(_prevVisualDpadDirs),
        shakeTriggered: false,
        hapticCues: const [],
        dsuStateDiff: const {},
      );
    }

    pointer.position = position;
    pointer.radiusMajor = _sanitizeRadius(radiusMajor);
    pointer.radiusMinor = _sanitizeRadius(radiusMinor);
    pointer.orientation = orientation.isFinite ? orientation : 0.0;
    return _evaluate();
  }

  TouchEngineResult onPointerUp(int pointerId) {
    _pointers.remove(pointerId);
    return _evaluate();
  }

  TouchEngineResult onPointerCancel(int pointerId) {
    _pointers.remove(pointerId);
    return _evaluate();
  }

  TouchEngineResult clearAll() {
    _pointers.clear();
    return _evaluate();
  }

  double _hysteresisMultiplier(_ActivePointer pointer, String buttonId) {
    return pointer.heldButtons.contains(buttonId)
        ? (1.0 + _preset.oneTwoTuning.hysteresisRatio)
        : 1.0;
  }

  Set<String> _evaluateDpad(_ActivePointer pointer, ControllerElement dpad) {
    final center = dpad.centerOn(_canvasSize);
    final dx = pointer.position.dx - center.dx;
    final dy = -pointer.position.dy + center.dy; // +dy is up
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist < dpad.radius * 0.25) {
      return const {};
    }
    final angle = math.atan2(dx, dy) % (2.0 * math.pi);
    final degrees = angle * 180.0 / math.pi;
    final sector = ((degrees + 22.5) ~/ 45) % 8;
    return _sectors[sector];
  }

  String _mapDirToDsuKey(String visualDir) {
    if (_preset.rotateDpadForSideways) {
      switch (visualDir) {
        case 'up':
          return 'D_RIGHT';
        case 'right':
          return 'D_DOWN';
        case 'down':
          return 'D_LEFT';
        case 'left':
        default:
          return 'D_UP';
      }
    }
    switch (visualDir) {
      case 'up':
        return 'D_UP';
      case 'right':
        return 'D_RIGHT';
      case 'down':
        return 'D_DOWN';
      case 'left':
      default:
        return 'D_LEFT';
    }
  }

  TouchEngineResult _evaluate({int? newlyDownPointerId}) {
    final tuning = _preset.oneTwoTuning;
    final dpad = _preset.elementById('dpad');
    final one = _preset.elementById('1');
    final two = _preset.elementById('2');
    final hasOneTwoCluster =
        one != null && one.visible && two != null && two.visible;

    final nextButtons = <String>{};
    final nextVisualDirs = <String>{};
    final nextDpadKeys = <String>{};

    for (final pointer in _pointers.values) {
      if (pointer.isDpadOwner) {
        if (dpad != null && dpad.visible) {
          final dirs = _evaluateDpad(pointer, dpad);
          pointer.heldVisualDirs = Set<String>.from(dirs);
          nextVisualDirs.addAll(dirs);
          for (final d in dirs) {
            nextDpadKeys.add(_mapDirToDsuKey(d));
          }
        } else {
          pointer.heldVisualDirs = {};
        }
        pointer.heldButtons = {};
        pointer.inBridgeActive = false;
        continue;
      }

      final pointerButtons = <String>{};
      final rTouch = pointer.radiusMajor * tuning.touchRadiusSensitivity;
      final isNewDown = pointer.pointerId == newlyDownPointerId;

      if (hasOneTwoCluster) {
        final c1 = one.centerOn(_canvasSize);
        final c2 = two.centerOn(_canvasSize);
        final r1 = one.radius;
        final r2 = two.radius;

        bool hit1 = (pointer.position - c1).distance <=
            (r1 + rTouch) * _hysteresisMultiplier(pointer, '1');
        bool hit2 = (pointer.position - c2).distance <=
            (r2 + rTouch) * _hysteresisMultiplier(pointer, '2');

        if (tuning.bridgeEnabled) {
          final diff = c2 - c1;
          final length = diff.distance;
          if (length > 1.0) {
            final u = Offset(diff.dx / length, diff.dy / length);
            final rel = pointer.position - c1;
            final t = (rel.dx * u.dx + rel.dy * u.dy) / length;
            final dPerp = (rel.dx * u.dy - rel.dy * u.dx).abs();
            final wBridge = math.max(r1, r2) *
                tuning.bridgeWidthRatio *
                (pointer.inBridgeActive
                    ? (1.0 + tuning.hysteresisRatio)
                    : 1.0);

            final lowEnter = tuning.bridgeTriggerRatio.clamp(0.20, 0.48);
            final highEnter = 1.0 - lowEnter;
            final hyst = tuning.hysteresisRatio;
            final lowBound = pointer.inBridgeActive
                ? (lowEnter - hyst).clamp(0.08, lowEnter)
                : lowEnter;
            final highBound = pointer.inBridgeActive
                ? (highEnter + hyst).clamp(highEnter, 0.92)
                : highEnter;

            final inCorridor = dPerp <= wBridge &&
                t >= -(r1 / length) - 0.15 &&
                t <= 1.0 + (r2 / length) + 0.15;
            final inBridgeBand =
                dPerp <= wBridge && t >= lowBound && t <= highBound;

            if (isNewDown) {
              if (inBridgeBand || (hit1 && hit2)) {
                hit1 = true;
                hit2 = true;
                pointer.startedOnOne = true;
                pointer.startedOnTwoOnly = false;
                pointer.inBridgeActive = true;
              } else if (hit1 && !hit2) {
                pointer.startedOnOne = true;
                pointer.startedOnTwoOnly = false;
                pointer.inBridgeActive = false;
              } else if (hit2 && !hit1) {
                pointer.startedOnTwoOnly = true;
                pointer.startedOnOne = false;
                pointer.inBridgeActive = false;
              } else {
                pointer.inBridgeActive = false;
              }
            } else if (inBridgeBand) {
              // Symmetric bidirectional bridge: both 1 and 2 are active.
              hit1 = true;
              hit2 = true;
              pointer.inBridgeActive = true;
            } else {
              pointer.inBridgeActive = false;
              // Prevent dead-gap dropouts while sliding continuously across the 1<->2 corridor.
              final wasInCluster = pointer.heldButtons.contains('1') ||
                  pointer.heldButtons.contains('2');
              if (inCorridor && wasInCluster) {
                if (t < lowBound && !hit2) {
                  hit1 = true;
                } else if (t > highBound && !hit1) {
                  hit2 = true;
                }
              }
            }
          } else {
            pointer.inBridgeActive = false;
          }
        } else {
          pointer.inBridgeActive = false;
        }

        if (hit1) pointerButtons.add('1');
        if (hit2) pointerButtons.add('2');
      } else {
        pointer.inBridgeActive = false;
      }

      // Evaluate all remaining visible controls (and standalone 1/2 if other is hidden).
      for (final elem in _preset.elements) {
        if (!elem.visible || elem.id == 'dpad') continue;
        if (hasOneTwoCluster && (elem.id == '1' || elem.id == '2')) continue;

        final center = elem.centerOn(_canvasSize);
        final h = _hysteresisMultiplier(pointer, elem.id);
        bool hit = false;

        if (elem.shape == ControlShape.pill) {
          final halfW = elem.radius * 1.2 * h;
          final halfH = elem.radius * 0.575 * h;
          hit = (pointer.position.dx - center.dx).abs() <= halfW &&
              (pointer.position.dy - center.dy).abs() <= halfH;
        } else {
          // Standard buttons use fixed radius + hysteresis so wide thumb edges
          // on 1+2 don't accidentally press utility buttons.
          hit = (pointer.position - center).distance <= elem.radius * h;
        }

        if (hit) pointerButtons.add(elem.id);
      }

      pointer.heldButtons = pointerButtons;
      nextButtons.addAll(pointerButtons);
    }

    // Compute DSU state diff.
    final diff = <String, int>{};
    for (final btnId in _dsuButtonIds) {
      final was = _prevButtons.contains(btnId);
      final now = nextButtons.contains(btnId);
      if (was != now) {
        diff[btnId] = now ? 0xFF : 0x00;
      }
    }
    for (final dKey in _dpadKeys) {
      final was = _prevDpadKeys.contains(dKey);
      final now = nextDpadKeys.contains(dKey);
      if (was != now) {
        diff[dKey] = now ? 0xFF : 0x00;
      }
    }

    final shakeTriggered =
        nextButtons.contains('SHAKE') && !_prevButtons.contains('SHAKE');

    // Compute differentiated haptic cues.
    final cues = <TouchHapticCue>[];
    final prevHas1 = _prevButtons.contains('1');
    final prevHas2 = _prevButtons.contains('2');
    final nextHas1 = nextButtons.contains('1');
    final nextHas2 = nextButtons.contains('2');

    if (nextHas1 && nextHas2 && !(prevHas1 && prevHas2)) {
      cues.add(TouchHapticCue.comboOneTwo);
    } else if (prevHas1 && prevHas2 && nextHas1 && !nextHas2) {
      cues.add(TouchHapticCue.releaseTwoKeepOne);
    } else if (prevHas1 && prevHas2 && !nextHas1 && nextHas2) {
      cues.add(TouchHapticCue.releaseOneKeepTwo);
    } else if (nextHas1 && !prevHas1) {
      cues.add(TouchHapticCue.pressOne);
    } else if (nextHas2 && !prevHas2) {
      cues.add(TouchHapticCue.pressTwo);
    }

    if (shakeTriggered) {
      cues.add(TouchHapticCue.pressShake);
    }

    final newlyPressedOther = nextButtons.any(
      (id) => id != '1' && id != '2' && id != 'SHAKE' && !_prevButtons.contains(id),
    );
    if (newlyPressedOther) {
      cues.add(TouchHapticCue.pressOther);
    }

    if (!setEquals(nextDpadKeys, _prevDpadKeys) && nextDpadKeys.isNotEmpty) {
      cues.add(TouchHapticCue.dpadChange);
    }

    _prevButtons = nextButtons;
    _prevDpadKeys = nextDpadKeys;
    _prevVisualDpadDirs = nextVisualDirs;

    return TouchEngineResult(
      pressedButtons: Set<String>.unmodifiable(nextButtons),
      pressedDpadKeys: Set<String>.unmodifiable(nextDpadKeys),
      visualDpadDirections: Set<String>.unmodifiable(nextVisualDirs),
      shakeTriggered: shakeTriggered,
      hapticCues: List<TouchHapticCue>.unmodifiable(cues),
      dsuStateDiff: Map<String, int>.unmodifiable(diff),
    );
  }
}
