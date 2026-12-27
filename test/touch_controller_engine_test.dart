import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiimote_dsu/input/touch_controller_engine.dart';
import 'package:wiimote_dsu/models/custom_layout.dart';

void main() {
  const canvasSize = Size(840, 390);

  ControllerLayoutPreset makePreset({OneTwoTuning tuning = const OneTwoTuning()}) {
    return ControllerLayoutPreset.builtInPresets().first.copyWith(
          oneTwoTuning: tuning,
        );
  }

  test('Direct tap on 1 activates only button 1 with pressOne haptic', () {
    final preset = makePreset();
    final engine = TouchControllerEngine(preset: preset, canvasSize: canvasSize);
    final c1 = preset.elementById('1')!.centerOn(canvasSize);

    final res = engine.onPointerDown(1, c1, radiusMajor: 10);
    expect(res.pressedButtons, {'1'});
    expect(res.dsuStateDiff, {'1': 0xFF});
    expect(res.hapticCues, contains(TouchHapticCue.pressOne));

    final up = engine.onPointerUp(1);
    expect(up.pressedButtons, isEmpty);
    expect(up.dsuStateDiff, {'1': 0x00});
  });

  test('Direct tap on 2 activates only button 2 (no Sticky-1)', () {
    final preset = makePreset();
    final engine = TouchControllerEngine(preset: preset, canvasSize: canvasSize);
    final c2 = preset.elementById('2')!.centerOn(canvasSize);

    final down = engine.onPointerDown(1, c2, radiusMajor: 10);
    expect(down.pressedButtons, {'2'});
    expect(down.dsuStateDiff, {'2': 0xFF});
    expect(down.hapticCues, contains(TouchHapticCue.pressTwo));

    // Moving slightly inside 2 toward 1 without hitting 1 should NOT stick 1.
    final c1 = preset.elementById('1')!.centerOn(canvasSize);
    final nudge = Offset.lerp(c2, c1, 0.2)!;
    final moved = engine.onPointerMove(1, nudge, radiusMajor: 10);
    expect(moved.pressedButtons, {'2'});
    expect(moved.pressedButtons.contains('1'), isFalse);
  });

  test('Contact radius expansion on 1 triggers 1+2 combo', () {
    final preset = makePreset(
      tuning: const OneTwoTuning(
        touchRadiusSensitivity: 1.0,
        bridgeEnabled: false,
      ),
    );
    final engine = TouchControllerEngine(preset: preset, canvasSize: canvasSize);
    final c1 = preset.elementById('1')!.centerOn(canvasSize);

    final down = engine.onPointerDown(1, c1, radiusMajor: 14);
    expect(down.pressedButtons, {'1'});

    final expand = engine.onPointerMove(1, c1, radiusMajor: 52);
    expect(expand.pressedButtons, {'1', '2'});
    expect(expand.dsuStateDiff, {'2': 0xFF});
    expect(expand.hapticCues, contains(TouchHapticCue.comboOneTwo));
  });

  test('Sticky-1 bridge fallback works with radiusMajor == 0.0', () {
    final preset = makePreset(
      tuning: const OneTwoTuning(
        touchRadiusSensitivity: 1.0,
        bridgeEnabled: true,
        bridgeTriggerRatio: 0.38,
        hysteresisRatio: 0.08,
      ),
    );
    final engine = TouchControllerEngine(preset: preset, canvasSize: canvasSize);
    final c1 = preset.elementById('1')!.centerOn(canvasSize);
    final c2 = preset.elementById('2')!.centerOn(canvasSize);

    // Start cleanly on button 1.
    final down = engine.onPointerDown(1, c1, radiusMajor: 0.0);
    expect(down.pressedButtons, {'1'});
    expect(down.hapticCues, contains(TouchHapticCue.pressOne));

    // Move past bridgeTriggerRatio (0.38) -> should hold 1 AND activate 2.
    final posCombo = Offset.lerp(c1, c2, 0.45)!;
    final combo = engine.onPointerMove(1, posCombo, radiusMajor: 0.0);
    expect(combo.pressedButtons, {'1', '2'});
    expect(combo.dsuStateDiff, {'2': 0xFF});
    expect(combo.hapticCues, contains(TouchHapticCue.comboOneTwo));
    expect(engine.isBridgeCurrentlyActive, isTrue);

    // Hysteresis band (0.30..0.38): button 2 should STAY active at t=0.33.
    final posBand = Offset.lerp(c1, c2, 0.33)!;
    final band = engine.onPointerMove(1, posBand, radiusMajor: 0.0);
    expect(band.pressedButtons, {'1', '2'});
    expect(band.dsuStateDiff, isEmpty);

    // Retreat below (0.38 - 0.08 = 0.30) -> release 2 while keeping 1!
    final posBack = Offset.lerp(c1, c2, 0.22)!;
    final back = engine.onPointerMove(1, posBack, radiusMajor: 0.0);
    expect(back.pressedButtons, {'1'});
    expect(back.dsuStateDiff, {'2': 0x00});
    expect(back.hapticCues, contains(TouchHapticCue.releaseTwoKeepOne));

    // Release pointer -> both cleared.
    final up = engine.onPointerUp(1);
    expect(up.pressedButtons, isEmpty);
    expect(up.dsuStateDiff, {'1': 0x00});
  });

  test('Bidirectional bridge freely transitions 1 -> 1,2 -> 2 -> 2,1 -> 1', () {
    final preset = makePreset(
      tuning: const OneTwoTuning(
        touchRadiusSensitivity: 1.0,
        bridgeEnabled: true,
        bridgeTriggerRatio: 0.38,
        hysteresisRatio: 0.08,
      ),
    );
    final engine = TouchControllerEngine(preset: preset, canvasSize: canvasSize);
    final c1 = preset.elementById('1')!.centerOn(canvasSize);
    final c2 = preset.elementById('2')!.centerOn(canvasSize);

    // 1
    final s1 = engine.onPointerDown(1, c1, radiusMajor: 0.0);
    expect(s1.pressedButtons, {'1'});

    // 1 -> 1,2
    final s12 = engine.onPointerMove(1, Offset.lerp(c1, c2, 0.50)!, radiusMajor: 0.0);
    expect(s12.pressedButtons, {'1', '2'});
    expect(s12.hapticCues, contains(TouchHapticCue.comboOneTwo));

    // Hysteresis on upper side (0.62..0.70): stays 1,2 at t=0.66
    final sBandHigh = engine.onPointerMove(1, Offset.lerp(c1, c2, 0.66)!, radiusMajor: 0.0);
    expect(sBandHigh.pressedButtons, {'1', '2'});
    expect(sBandHigh.dsuStateDiff, isEmpty);

    // 1,2 -> 2 (beyond 0.62 + 0.08 = 0.70)
    final s2 = engine.onPointerMove(1, Offset.lerp(c1, c2, 0.85)!, radiusMajor: 0.0);
    expect(s2.pressedButtons, {'2'});
    expect(s2.dsuStateDiff, {'1': 0x00});
    expect(s2.hapticCues, contains(TouchHapticCue.releaseOneKeepTwo));

    // 2 -> 2,1 (slide back into 0.38..0.62)
    final s21 = engine.onPointerMove(1, Offset.lerp(c1, c2, 0.55)!, radiusMajor: 0.0);
    expect(s21.pressedButtons, {'1', '2'});
    expect(s21.dsuStateDiff, {'1': 0xFF});
    expect(s21.hapticCues, contains(TouchHapticCue.comboOneTwo));

    // 2,1 -> 1 (slide back below 0.38 - 0.08 = 0.30)
    final sBack1 = engine.onPointerMove(1, Offset.lerp(c1, c2, 0.15)!, radiusMajor: 0.0);
    expect(sBack1.pressedButtons, {'1'});
    expect(sBack1.dsuStateDiff, {'2': 0x00});
    expect(sBack1.hapticCues, contains(TouchHapticCue.releaseTwoKeepOne));

    // Up clears
    final sUp = engine.onPointerUp(1);
    expect(sUp.pressedButtons, isEmpty);
    expect(sUp.dsuStateDiff, {'1': 0x00});
  });

  test('Starting on 2 can smoothly slide 2 -> 2,1 -> 1', () {
    final preset = makePreset();
    final engine = TouchControllerEngine(preset: preset, canvasSize: canvasSize);
    final c1 = preset.elementById('1')!.centerOn(canvasSize);
    final c2 = preset.elementById('2')!.centerOn(canvasSize);

    final down2 = engine.onPointerDown(2, c2, radiusMajor: 0.0);
    expect(down2.pressedButtons, {'2'});

    final mid = engine.onPointerMove(2, Offset.lerp(c1, c2, 0.50)!, radiusMajor: 0.0);
    expect(mid.pressedButtons, {'1', '2'});

    final end1 = engine.onPointerMove(2, c1, radiusMajor: 0.0);
    expect(end1.pressedButtons, {'1'});
  });

  test('Hysteresis prevents chatter on button circle boundary', () {
    final preset = makePreset(
      tuning: const OneTwoTuning(
        bridgeEnabled: false,
        hysteresisRatio: 0.10,
      ),
    );
    final engine = TouchControllerEngine(preset: preset, canvasSize: canvasSize);
    final a = preset.elementById('A')!;
    final cA = a.centerOn(canvasSize);

    // Press inside A.
    final down = engine.onPointerDown(1, cA + Offset(a.radius * 0.9, 0));
    expect(down.pressedButtons, {'A'});

    // Drift slightly outside nominal radius (1.05x) -> stays ON due to 10% hysteresis.
    final band = engine.onPointerMove(1, cA + Offset(a.radius * 1.05, 0));
    expect(band.pressedButtons, {'A'});
    expect(band.dsuStateDiff, isEmpty);

    // Drift beyond 1.10x -> turns OFF cleanly.
    final out = engine.onPointerMove(1, cA + Offset(a.radius * 1.15, 0));
    expect(out.pressedButtons, isEmpty);
    expect(out.dsuStateDiff, {'A': 0x00});
  });

  test('onPointerCancel releases held buttons cleanly', () {
    final preset = makePreset();
    final engine = TouchControllerEngine(preset: preset, canvasSize: canvasSize);
    final c1 = preset.elementById('1')!.centerOn(canvasSize);
    final c2 = preset.elementById('2')!.centerOn(canvasSize);

    engine.onPointerDown(7, c1, radiusMajor: 0.0);
    engine.onPointerMove(7, Offset.lerp(c1, c2, 0.5)!, radiusMajor: 0.0);
    expect(engine.pressedButtons, {'1', '2'});

    final canceled = engine.onPointerCancel(7);
    expect(canceled.pressedButtons, isEmpty);
    expect(canceled.dsuStateDiff, {'1': 0x00, '2': 0x00});
  });

  test('Multi-touch handles sideways D-Pad + 1+2 combo + A button concurrently', () {
    final preset = makePreset();
    expect(preset.rotateDpadForSideways, isTrue);
    expect(preset.elementById('SHAKE'), isNull);

    final engine = TouchControllerEngine(preset: preset, canvasSize: canvasSize);
    final dpad = preset.elementById('dpad')!;
    final dpadRight = dpad.centerOn(canvasSize) + Offset(dpad.radius * 0.6, 0);
    final c1 = preset.elementById('1')!.centerOn(canvasSize);
    final c2 = preset.elementById('2')!.centerOn(canvasSize);
    final cA = preset.elementById('A')!.centerOn(canvasSize);

    // Sideways default: pressing screen right sends physical WiiMote D_DOWN (Mario Right).
    final r1 = engine.onPointerDown(1, dpadRight);
    expect(r1.pressedDpadKeys, {'D_DOWN'});
    expect(r1.visualDpadDirections, {'right'});

    final r2 = engine.onPointerDown(2, c1, radiusMajor: 0);
    expect(r2.pressedButtons, {'1'});
    expect(r2.pressedDpadKeys, {'D_DOWN'});

    final r3 = engine.onPointerMove(2, Offset.lerp(c1, c2, 0.55)!, radiusMajor: 0);
    expect(r3.pressedButtons, {'1', '2'});
    expect(r3.pressedDpadKeys, {'D_DOWN'});

    final r4 = engine.onPointerDown(3, cA);
    expect(r4.pressedButtons, {'1', '2', 'A'});
    expect(r4.dsuStateDiff, {'A': 0xFF});
  });

  test('Sideways default rotates all 4 D-Pad directions 90° and captures pointer', () {
    final preset = makePreset();
    final engine = TouchControllerEngine(preset: preset, canvasSize: canvasSize);
    final dpad = preset.elementById('dpad')!;
    final cDpad = dpad.centerOn(canvasSize);
    final c1 = preset.elementById('1')!.centerOn(canvasSize);

    // Up -> D_RIGHT, Right -> D_DOWN, Down -> D_LEFT, Left -> D_UP
    final up = engine.onPointerDown(1, cDpad + Offset(0, -dpad.radius * 0.65));
    expect(up.pressedDpadKeys, {'D_RIGHT'});
    final right = engine.onPointerMove(1, cDpad + Offset(dpad.radius * 0.65, 0));
    expect(right.pressedDpadKeys, {'D_DOWN'});
    final down = engine.onPointerMove(1, cDpad + Offset(0, dpad.radius * 0.65));
    expect(down.pressedDpadKeys, {'D_LEFT'});
    final left = engine.onPointerMove(1, cDpad + Offset(-dpad.radius * 0.65, 0));
    expect(left.pressedDpadKeys, {'D_UP'});

    // Drag that same pointer all the way over button 1 -> still owned by D-Pad!
    final over1 = engine.onPointerMove(1, c1);
    expect(over1.pressedButtons, isEmpty);
    expect(over1.pressedDpadKeys, isNotEmpty);

    // Up on D-Pad -> clears D-Pad.
    final released = engine.onPointerUp(1);
    expect(released.pressedDpadKeys, isEmpty);
  });
}
