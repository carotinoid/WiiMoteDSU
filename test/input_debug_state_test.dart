import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiimote_dsu/models/input_debug_state.dart';

void main() {
  test('InputDebugState enabled flag persists via SharedPreferences', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = InputDebugState.getSettings(prefs);
    addTearDown(state.dispose);

    expect(state.enabled, isFalse);

    state.setEnabled(true);
    expect(state.enabled, isTrue);

    final reloaded = InputDebugState.getSettings(prefs);
    addTearDown(reloaded.dispose);
    expect(reloaded.enabled, isTrue);
  });

  test('updateKey, updateKeys, formattedActiveKeys, isOneTwoCombo, and clearKeys work accurately', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = InputDebugState.getSettings(prefs);
    addTearDown(state.dispose);

    state.updateKeys({
      '2': 0xFF,
      'D_UP': 0xFF,
      '1': 0xFF,
      'LEFT_ANALOG_X': 128,
      'RIGHT_ANALOG_Y': 255,
    });

    expect(state.activeKeys, {'D_UP', '1', '2'});
    expect(state.isOneTwoCombo, isTrue);
    expect(state.formattedActiveKeys, ['↑', '1', '2']);

    state.updateKey('2', 0x00);
    expect(state.isOneTwoCombo, isFalse);
    expect(state.formattedActiveKeys, ['↑', '1']);

    state.updateKey('CUSTOM_BTN', 0xFF);
    expect(state.formattedActiveKeys, ['↑', '1', 'CUSTOM_BTN']);

    state.clearKeys();
    expect(state.activeKeys, isEmpty);
    expect(state.formattedActiveKeys, isEmpty);
  });

  test('Stationary 1g sample does not trigger spin', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = InputDebugState.getSettings(prefs);
    addTearDown(state.dispose);

    state.recordAccelSample(0.0, -1.0, 0.0, nowMs: 0);
    state.recordAccelSample(0.05, -0.98, 0.02, nowMs: 100);
    expect(state.isSpinning, isFalse);
    expect(state.spinCount, 0);
    expect(state.lastAccelMagnitudeG, closeTo(0.98, 0.02));
  });

  test('Physical shake and virtual shake trigger SPIN and auto-clear after hold duration', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = InputDebugState(
      prefs,
      true,
      spinHoldDuration: const Duration(milliseconds: 80),
    );
    addTearDown(state.dispose);

    // Physical shake exceeding magnitude threshold (2.0g).
    state.recordAccelSample(0.0, -1.0, 0.0, nowMs: 0);
    state.recordAccelSample(2.6, 0.5, 0.0, nowMs: 20);
    expect(state.isSpinning, isTrue);
    expect(state.spinSource, 'SHAKE');
    expect(state.spinCount, 1);
    expect(state.lastSpinPeakG, greaterThan(2.5));

    // Wait for hold timer to expire.
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(state.isSpinning, isFalse);
    expect(state.spinSource, '');

    // Virtual shake triggers VIRTUAL source.
    state.recordAccelSample(0.2, -0.8, 0.2, virtualShake: true, nowMs: 200);
    expect(state.isSpinning, isTrue);
    expect(state.spinSource, 'VIRTUAL');
    expect(state.spinCount, 2);

    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(state.isSpinning, isFalse);
  });
}
