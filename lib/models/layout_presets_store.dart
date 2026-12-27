import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiimote_dsu/models/custom_layout.dart';

class LayoutPresetsStore extends ChangeNotifier {
  static const String _kPresetsKey = 'custom_layout_presets_v1';
  static const String _kActivePresetIdKey = 'active_layout_preset_id_v1';
  static const String _kSidewaysDpadMigrationKey =
      'sideways_dpad_default_migrated_v2';

  final SharedPreferences preferences;
  List<ControllerLayoutPreset> _presets;
  String _activePresetId;

  LayoutPresetsStore(
    this.preferences,
    this._presets,
    this._activePresetId,
  );

  List<ControllerLayoutPreset> get presets =>
      List<ControllerLayoutPreset>.unmodifiable(_presets);

  String get activePresetId => _activePresetId;

  ControllerLayoutPreset get activePreset {
    for (final p in _presets) {
      if (p.id == _activePresetId) return p;
    }
    return _presets.first;
  }

  factory LayoutPresetsStore.load(SharedPreferences preferences) {
    final defaults = ControllerLayoutPreset.builtInPresets();
    final raw = preferences.getString(_kPresetsKey);
    List<ControllerLayoutPreset> merged =
        List<ControllerLayoutPreset>.from(defaults);
    bool needsPersist = false;

    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final parsed = <ControllerLayoutPreset>[];
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              parsed.add(ControllerLayoutPreset.fromJson(item));
            }
          }
          if (parsed.isNotEmpty) {
            final byId = {for (final p in parsed) p.id: p};
            merged = [
              for (final d in defaults) byId.remove(d.id) ?? d,
              ...byId.values,
            ];
          }
        }
      } catch (_) {
        merged = List<ControllerLayoutPreset>.from(defaults);
      }
    }

    if (preferences.getBool(_kSidewaysDpadMigrationKey) != true) {
      merged = [
        for (final p in merged)
          if (p.id == ControllerLayoutPreset.nsmbwId ||
              p.id == ControllerLayoutPreset.classicSidewaysId)
            p.copyWith(rotateDpadForSideways: true)
          else
            p,
      ];
      preferences.setBool(_kSidewaysDpadMigrationKey, true);
      needsPersist = true;
    }

    final storedActiveId = preferences.getString(_kActivePresetIdKey);
    final activeId = merged.any((p) => p.id == storedActiveId)
        ? storedActiveId!
        : merged.first.id;

    final store = LayoutPresetsStore(preferences, merged, activeId);
    if (needsPersist) {
      store._persist();
    }
    return store;
  }

  void _persist() {
    final encoded = jsonEncode(_presets.map((p) => p.toJson()).toList());
    preferences.setString(_kPresetsKey, encoded);
    preferences.setString(_kActivePresetIdKey, _activePresetId);
  }

  void selectPreset(String id) {
    if (_activePresetId == id) return;
    if (!_presets.any((p) => p.id == id)) return;
    _activePresetId = id;
    _persist();
    notifyListeners();
  }

  void updateActivePreset(ControllerLayoutPreset updated) {
    final index = _presets.indexWhere((p) => p.id == _activePresetId);
    if (index == -1) return;
    _presets[index] = updated.copyWith(id: _activePresetId);
    _persist();
    notifyListeners();
  }

  ControllerLayoutPreset saveAsNewPreset(String name) {
    final trimmed = name.trim();
    final safeName = trimmed.isEmpty ? '${activePreset.name} (복사)' : trimmed;
    final newId = 'custom_${DateTime.now().microsecondsSinceEpoch}';
    final created = activePreset.copyWith(
      id: newId,
      name: safeName,
      isBuiltIn: false,
    );
    _presets = [..._presets, created];
    _activePresetId = newId;
    _persist();
    notifyListeners();
    return created;
  }

  void renamePreset(String id, String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final index = _presets.indexWhere((p) => p.id == id);
    if (index == -1) return;
    _presets[index] = _presets[index].copyWith(name: trimmed);
    _persist();
    notifyListeners();
  }

  void deletePreset(String id) {
    final index = _presets.indexWhere((p) => p.id == id);
    if (index == -1) return;
    if (_presets[index].isBuiltIn) return;
    _presets.removeAt(index);
    if (_presets.isEmpty) {
      _presets = ControllerLayoutPreset.builtInPresets();
    }
    if (_activePresetId == id) {
      _activePresetId = _presets.first.id;
    }
    _persist();
    notifyListeners();
  }

  void resetActivePresetToDefault() {
    final defaults = ControllerLayoutPreset.builtInPresets();
    ControllerLayoutPreset template = defaults.first;
    for (final d in defaults) {
      if (d.id == _activePresetId) {
        template = d;
        break;
      }
    }
    final index = _presets.indexWhere((p) => p.id == _activePresetId);
    if (index == -1) return;
    final current = _presets[index];
    _presets[index] = template.copyWith(
      id: current.id,
      name: current.isBuiltIn ? template.name : current.name,
      isBuiltIn: current.isBuiltIn,
    );
    _persist();
    notifyListeners();
  }

  String exportActivePresetJson() {
    return const JsonEncoder.withIndent('  ').convert(activePreset.toJson());
  }

  ControllerLayoutPreset importPresetJson(String jsonString) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonString);
    } on FormatException catch (e) {
      throw FormatException('JSON 파싱 오류: ${e.message}');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('프리셋 JSON은 객체({...}) 형식이어야 합니다.');
    }
    final parsed = ControllerLayoutPreset.fromJson(decoded);
    if (parsed.elements.isEmpty) {
      throw const FormatException('프리셋에 버튼(elements)이 비어 있습니다.');
    }
    final newId = 'import_${DateTime.now().microsecondsSinceEpoch}';
    final imported = parsed.copyWith(
      id: newId,
      isBuiltIn: false,
    );
    _presets = [..._presets, imported];
    _activePresetId = newId;
    _persist();
    notifyListeners();
    return imported;
  }

  void resetAll() {
    _presets = ControllerLayoutPreset.builtInPresets();
    _activePresetId = _presets.first.id;
    _persist();
    notifyListeners();
  }
}
