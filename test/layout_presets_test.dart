import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiimote_dsu/models/custom_layout.dart';
import 'package:wiimote_dsu/models/layout_presets_store.dart';

void main() {
  test('Built-in presets round-trip through JSON serialization', () {
    for (final preset in ControllerLayoutPreset.builtInPresets()) {
      final encoded = jsonEncode(preset.toJson());
      final decoded = ControllerLayoutPreset.fromJson(
        jsonDecode(encoded) as Map<String, dynamic>,
      );
      expect(decoded.id, preset.id);
      expect(decoded.name, preset.name);
      expect(decoded.orientation, preset.orientation);
      expect(decoded.elements.length, preset.elements.length);
      expect(
        decoded.oneTwoTuning.touchRadiusSensitivity,
        preset.oneTwoTuning.touchRadiusSensitivity,
      );
      expect(
        decoded.oneTwoTuning.bridgeTriggerRatio,
        preset.oneTwoTuning.bridgeTriggerRatio,
      );
    }
  });

  test('withOneTwoSpacingAndAngle places 1 and 2 accurately around midpoint', () {
    const canvasSize = Size(840, 390);
    final base = ControllerLayoutPreset.builtInPresets().first;

    final updated = base.withOneTwoSpacingAndAngle(
      canvasSize: canvasSize,
      spacingPx: 100.0,
      angleDeg: -22.0,
    );

    expect(updated.computeOneTwoSpacing(canvasSize), closeTo(100.0, 0.5));
    expect(updated.computeOneTwoAngleDeg(canvasSize), closeTo(-22.0, 0.5));
  });

  test('LayoutPresetsStore persists save, rename, select, import/export, and delete', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = LayoutPresetsStore.load(prefs);

    expect(store.presets.length, 3);
    expect(store.activePresetId, ControllerLayoutPreset.nsmbwId);

    // Save as new custom preset and persist across reload.
    final created = store.saveAsNewPreset('My Mario Layout');
    expect(created.isBuiltIn, isFalse);
    expect(store.activePresetId, created.id);

    store.renamePreset(created.id, 'NSMBW Turbo');
    expect(store.activePreset.name, 'NSMBW Turbo');

    final exportedJson = store.exportActivePresetJson();

    final reloaded = LayoutPresetsStore.load(prefs);
    expect(reloaded.activePresetId, created.id);
    expect(reloaded.activePreset.name, 'NSMBW Turbo');

    // Import JSON creates a new custom preset.
    final imported = reloaded.importPresetJson(exportedJson);
    expect(imported.id, isNot(created.id));
    expect(reloaded.activePresetId, imported.id);

    // Malformed JSON throws FormatException.
    expect(() => reloaded.importPresetJson('{not valid json'), throwsFormatException);

    // Delete custom preset falls back safely.
    reloaded.deletePreset(imported.id);
    expect(reloaded.presets.any((p) => p.id == imported.id), isFalse);
    expect(reloaded.activePreset, isNotNull);
  });

  test('Legacy stored presets strip SHAKE button and migrate sideways presets to rotateDpadForSideways=true', () async {
    final legacyNsmbw = ControllerLayoutPreset.builtInPresets()
        .first
        .copyWith(rotateDpadForSideways: false)
        .toJson();
    (legacyNsmbw['elements'] as List).add({
      'id': 'SHAKE',
      'label': 'SHAKE',
      'shape': 'circle',
      'x': 0.72,
      'y': 0.34,
      'radius': 30,
      'opacity': 0.85,
      'visible': true,
    });

    SharedPreferences.setMockInitialValues({
      'custom_layout_presets_v1': jsonEncode([legacyNsmbw]),
      'active_layout_preset_id_v1': ControllerLayoutPreset.nsmbwId,
    });
    final prefs = await SharedPreferences.getInstance();
    final store = LayoutPresetsStore.load(prefs);

    expect(store.activePreset.rotateDpadForSideways, isTrue);
    expect(store.activePreset.elementById('SHAKE'), isNull);

    // User can still explicitly turn it off afterward and it persists.
    store.updateActivePreset(
      store.activePreset.copyWith(rotateDpadForSideways: false),
    );
    final reloaded = LayoutPresetsStore.load(prefs);
    expect(reloaded.activePreset.rotateDpadForSideways, isFalse);
  });
}
