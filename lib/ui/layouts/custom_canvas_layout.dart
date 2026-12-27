import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:wiimote_dsu/devices/accel_telemetry.dart';
import 'package:wiimote_dsu/devices/device.dart';
import 'package:wiimote_dsu/input/touch_controller_engine.dart';
import 'package:wiimote_dsu/models/custom_layout.dart';
import 'package:wiimote_dsu/models/device_settings.dart';
import 'package:wiimote_dsu/models/input_debug_state.dart';
import 'package:wiimote_dsu/models/layout_presets_store.dart';
import 'package:wiimote_dsu/server/events/multi_button_event.dart';
import 'package:wiimote_dsu/server/events/server_status_event.dart';
import 'package:wiimote_dsu/ui/layouts/device_layout.dart';
import 'package:wiimote_dsu/ui/theme/wii_controller_theme.dart';
import 'package:wiimote_dsu/ui/widgets/accel_graph.dart';

class CustomCanvasLayout extends StatefulWidget implements DeviceLayout {
  static const String name = "CustomCanvas";
  static const DeviceOrientation preferredOrientation =
      DeviceOrientation.landscapeLeft;

  final VoidCallback? onOpenSettings;

  const CustomCanvasLayout({super.key, this.onOpenSettings});

  @override
  State<CustomCanvasLayout> createState() => _CustomCanvasLayoutState();
}

class _CustomCanvasLayoutState extends State<CustomCanvasLayout> {
  TouchControllerEngine? _engine;
  Size _canvasSize = const Size(840, 390);
  String? _lastPresetId;

  SendPort? _cachedSendPort;
  InputDebugState? _cachedInputDebug;
  int _cachedSlot = 0;

  bool _isEditMode = false;
  bool _editLiveTest = false;
  bool _inspectorExpanded = true;
  bool _showAccelHud = false;
  int _selectedTab = 0; // 0: 버튼, 1: 1-2 튜닝, 2: 프리셋
  String _selectedElementId = '1';

  int? _draggingPointerId;
  Offset _dragOffsetFromCenter = Offset.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cachedSendPort = context.read<SendPort>();
    _cachedInputDebug = Provider.of<InputDebugState?>(context, listen: false);
    _cachedSlot = context.read<DeviceSettings>().slot;
  }

  @override
  void dispose() {
    _releaseAllInputs(notifyUi: false);
    super.dispose();
  }

  void _ensureEngine(ControllerLayoutPreset preset, Size size) {
    if (_engine == null) {
      _engine = TouchControllerEngine(preset: preset, canvasSize: size);
      _lastPresetId = preset.id;
      _canvasSize = size;
      return;
    }

    if (_lastPresetId != preset.id) {
      _lastPresetId = preset.id;
      _releaseAllInputs(notifyUi: false);
    }

    _canvasSize = size;
    final result = _engine!.updateGeometry(preset, size);
    if (result.dsuStateDiff.isNotEmpty) {
      _dispatchDiff(result.dsuStateDiff);
    }
  }

  void _dispatchDiff(Map<String, int> diff) {
    final sendPort = _cachedSendPort;
    if (sendPort == null || diff.isEmpty) return;
    _cachedInputDebug?.updateKeys(diff);
    sendPort.send(MultiButtonEvent(_cachedSlot, Map<String, int>.from(diff)));
  }

  void _triggerHaptics(List<TouchHapticCue> cues, bool enabled) {
    if (!enabled || cues.isEmpty) return;
    for (final cue in cues) {
      switch (cue) {
        case TouchHapticCue.pressOne:
          HapticFeedback.lightImpact();
        case TouchHapticCue.comboOneTwo:
          HapticFeedback.heavyImpact();
        case TouchHapticCue.releaseTwoKeepOne:
          HapticFeedback.selectionClick();
        case TouchHapticCue.releaseOneKeepTwo:
          HapticFeedback.selectionClick();
        case TouchHapticCue.pressTwo:
          HapticFeedback.mediumImpact();
        case TouchHapticCue.pressShake:
          HapticFeedback.heavyImpact();
        case TouchHapticCue.pressOther:
          HapticFeedback.lightImpact();
        case TouchHapticCue.dpadChange:
          HapticFeedback.selectionClick();
      }
    }
  }

  void _applyEngineResult(
    TouchEngineResult result,
    ControllerLayoutPreset preset,
  ) {
    if (result.dsuStateDiff.isNotEmpty) {
      _dispatchDiff(result.dsuStateDiff);
    }
    if (result.shakeTriggered) {
      context.read<Device>().triggerVirtualShake();
    }
    _triggerHaptics(result.hapticCues, preset.oneTwoTuning.hapticsEnabled);
    if (mounted) {
      setState(() {});
    }
  }

  void _releaseAllInputs({bool notifyUi = true}) {
    final engine = _engine;
    if (engine == null) return;
    final result = engine.clearAll();
    if (result.dsuStateDiff.isNotEmpty) {
      _dispatchDiff(result.dsuStateDiff);
    }
    if (notifyUi && mounted) {
      setState(() {});
    }
  }

  void _toggleEditMode(bool next) {
    _releaseAllInputs();
    setState(() {
      _isEditMode = next;
      _editLiveTest = false;
      _inspectorExpanded = true;
      _draggingPointerId = null;
    });
  }

  String? _hitTestElementForEdit(Offset pos, ControllerLayoutPreset preset) {
    for (final elem in preset.elements.reversed) {
      if (!elem.visible) continue;
      final center = elem.centerOn(_canvasSize);
      if (elem.shape == ControlShape.pill) {
        if ((pos.dx - center.dx).abs() <= elem.radius * 1.25 &&
            (pos.dy - center.dy).abs() <= elem.radius * 0.65) {
          return elem.id;
        }
      } else {
        final hitR = elem.shape == ControlShape.dpad
            ? elem.radius
            : math.max(elem.radius, 24.0);
        if ((pos - center).distance <= hitR) {
          return elem.id;
        }
      }
    }
    return null;
  }

  void _handlePointerDown(
    PointerDownEvent event,
    ControllerLayoutPreset preset,
    LayoutPresetsStore store,
  ) {
    if (_isEditMode && !_editLiveTest) {
      final hitId = _hitTestElementForEdit(event.localPosition, preset);
      if (hitId != null) {
        final elem = preset.elementById(hitId)!;
        setState(() {
          _selectedElementId = hitId;
          _draggingPointerId = event.pointer;
          _dragOffsetFromCenter = elem.centerOn(_canvasSize) - event.localPosition;
        });
      }
      return;
    }

    final result = _engine!.onPointerDown(
      event.pointer,
      event.localPosition,
      radiusMajor: event.radiusMajor,
      radiusMinor: event.radiusMinor,
      orientation: event.orientation,
    );
    _applyEngineResult(result, preset);
  }

  void _handlePointerMove(
    PointerMoveEvent event,
    ControllerLayoutPreset preset,
    LayoutPresetsStore store,
  ) {
    if (_isEditMode && !_editLiveTest) {
      if (_draggingPointerId != event.pointer) return;
      final elem = preset.elementById(_selectedElementId);
      if (elem == null || _canvasSize.width <= 0 || _canvasSize.height <= 0) {
        return;
      }
      final nextCenter = event.localPosition + _dragOffsetFromCenter;
      final updated = elem.copyWith(
        x: (nextCenter.dx / _canvasSize.width).clamp(0.04, 0.96),
        y: (nextCenter.dy / _canvasSize.height).clamp(0.04, 0.96),
      );
      store.updateActivePreset(preset.updateElement(updated));
      return;
    }

    final result = _engine!.onPointerMove(
      event.pointer,
      event.localPosition,
      radiusMajor: event.radiusMajor,
      radiusMinor: event.radiusMinor,
      orientation: event.orientation,
    );
    _applyEngineResult(result, preset);
  }

  void _handlePointerUp(
    PointerUpEvent event,
    ControllerLayoutPreset preset,
  ) {
    if (_isEditMode && !_editLiveTest) {
      if (_draggingPointerId == event.pointer) {
        setState(() => _draggingPointerId = null);
      }
      return;
    }

    final result = _engine!.onPointerUp(event.pointer);
    _applyEngineResult(result, preset);
  }

  void _handlePointerCancel(
    PointerCancelEvent event,
    ControllerLayoutPreset preset,
  ) {
    if (_isEditMode && !_editLiveTest) {
      if (_draggingPointerId == event.pointer) {
        setState(() => _draggingPointerId = null);
      }
      return;
    }

    final result = _engine!.onPointerCancel(event.pointer);
    _applyEngineResult(result, preset);
  }

  Future<void> _showSavePresetDialog(LayoutPresetsStore store) async {
    final controller = TextEditingController(
      text: '${store.activePreset.name} 커스텀',
    );
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('새 프리셋 저장'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '프리셋 이름',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('저장'),
          ),
        ],
      ),
    );
    if (result != null && mounted) {
      final created = store.saveAsNewPreset(result);
      _showSnack('저장됨: ${created.name}');
    }
  }

  Future<void> _showRenamePresetDialog(LayoutPresetsStore store) async {
    final controller = TextEditingController(text: store.activePreset.name);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('프리셋 이름 변경'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '새 이름',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('변경'),
          ),
        ],
      ),
    );
    if (result != null && result.trim().isNotEmpty && mounted) {
      store.renamePreset(store.activePresetId, result);
      _showSnack('이름 변경 완료');
    }
  }

  Future<void> _showJsonDialog(LayoutPresetsStore store) async {
    final controller = TextEditingController(
      text: store.exportActivePresetJson(),
    );
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('JSON 내보내기 / 불러오기'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '현재 프리셋 JSON을 복사하거나, 다른 프리셋 JSON을 붙여넣어 불러올 수 있습니다.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 180,
                child: TextField(
                  controller: controller,
                  maxLines: null,
                  expands: true,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: controller.text));
              if (mounted) _showSnack('JSON이 클립보드에 복사되었습니다.');
            },
            child: const Text('복사'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('닫기'),
          ),
          FilledButton(
            onPressed: () {
              try {
                final imported = store.importPresetJson(controller.text);
                Navigator.of(dialogContext).pop();
                if (mounted) _showSnack('불러옴: ${imported.name}');
              } on FormatException catch (e) {
                if (mounted) _showSnack('불러오기 실패: ${e.message}');
              }
            },
            child: const Text('불러오기'),
          ),
        ],
      ),
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<LayoutPresetsStore>();
    final preset = store.activePreset;
    final deviceSettings = context.watch<DeviceSettings>();
    final serverStatus = context.watch<ServerStatusNotifier>();
    final telemetry = context.watch<AccelTelemetry>();
    final wiiTheme = context.wiiControllerTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        _ensureEngine(preset, size);
        final engine = _engine!;
        final showDebug =
            preset.oneTwoTuning.showTouchDebug || (_isEditMode && _editLiveTest);
        final showBridge = showDebug || _isEditMode || engine.isBridgeCurrentlyActive;
        final isLandscape = size.width > size.height;

        return Stack(
          fit: StackFit.expand,
          children: [
            // 1. Unified full-screen multi-touch canvas.
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _handlePointerDown(e, preset, store),
              onPointerMove: (e) => _handlePointerMove(e, preset, store),
              onPointerUp: (e) => _handlePointerUp(e, preset),
              onPointerCancel: (e) => _handlePointerCancel(e, preset),
              child: ListenableBuilder(
                listenable: telemetry,
                builder: (context, _) {
                  return CustomPaint(
                    size: size,
                    painter: _ControllerCanvasPainter(
                      preset: preset,
                      wiiTheme: wiiTheme,
                      accentColor: accent,
                      isDark: isDark,
                      pressedButtons: engine.pressedButtons,
                      visualDpadDirs: engine.visualDpadDirections,
                      pointerSnapshots: engine.pointerSnapshots,
                      showBridgeZone: showBridge,
                      isBridgeActive: engine.isBridgeCurrentlyActive,
                      showTouchDebug: showDebug,
                      isEditMode: _isEditMode,
                      selectedElementId: _isEditMode ? _selectedElementId : null,
                      isVirtualShakeActive: telemetry.isVirtualShakeActive,
                    ),
                  );
                },
              ),
            ),

            // 2. Optional compact live accel graph HUD.
            if (_showAccelHud && !_isEditMode)
              SafeArea(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 46),
                    child: AccelGraphWidget(
                      telemetry: telemetry,
                      compact: true,
                      onClose: () => setState(() => _showAccelHud = false),
                    ),
                  ),
                ),
              ),

            // 3. Top HUD bar (Play Mode vs Edit Mode).
            SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: _isEditMode
                    ? _buildEditTopBar(store, preset, isDark)
                    : _buildPlayTopBar(
                        store,
                        preset,
                        deviceSettings,
                        serverStatus,
                        isDark,
                        accent,
                      ),
              ),
            ),

            // 4. Adaptive floating inspector panel in Edit Mode.
            if (_isEditMode && _inspectorExpanded)
              _buildInspectorOverlay(
                context: context,
                store: store,
                preset: preset,
                size: size,
                isLandscape: isLandscape,
                isDark: isDark,
              ),
          ],
        );
      },
    );
  }

  Widget _buildPlayTopBar(
    LayoutPresetsStore store,
    ControllerLayoutPreset preset,
    DeviceSettings deviceSettings,
    ServerStatusNotifier serverStatus,
    bool isDark,
    Color accent,
  ) {
    final pillBg = isDark ? const Color(0xAA1F1F24) : const Color(0xCCFFFFFF);
    final fg = isDark ? Colors.white : Colors.black87;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(
        children: [
          _HudIconPill(
            backgroundColor: pillBg,
            children: [
              IconButton(
                icon: Icon(Icons.settings, size: 20, color: fg),
                tooltip: 'Settings',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: EdgeInsets.zero,
                onPressed: widget.onOpenSettings,
              ),
              IconButton(
                icon: Icon(Icons.tune, size: 20, color: fg),
                tooltip: '레이아웃 편집',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: EdgeInsets.zero,
                onPressed: () => _toggleEditMode(true),
              ),
              PopupMenuButton<String>(
                tooltip: '프리셋 선택',
                initialValue: preset.id,
                onSelected: (id) {
                  _releaseAllInputs();
                  store.selectPreset(id);
                },
                itemBuilder: (context) => store.presets
                    .map(
                      (p) => PopupMenuItem<String>(
                        value: p.id,
                        child: Row(
                          children: [
                            Icon(
                              p.id == preset.id
                                  ? Icons.check_circle
                                  : Icons.circle_outlined,
                              size: 16,
                              color: p.id == preset.id ? accent : null,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                p.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 112),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            preset.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: fg,
                            ),
                          ),
                        ),
                        Icon(Icons.arrow_drop_down, size: 16, color: fg),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          _HudIconPill(
            backgroundColor: pillBg,
            children: [
              IconButton(
                icon: Icon(
                  Icons.touch_app,
                  size: 19,
                  color: preset.oneTwoTuning.showTouchDebug ? accent : fg,
                ),
                tooltip: '터치 디버그',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: EdgeInsets.zero,
                onPressed: () {
                  store.updateActivePreset(
                    preset.copyWith(
                      oneTwoTuning: preset.oneTwoTuning.copyWith(
                        showTouchDebug: !preset.oneTwoTuning.showTouchDebug,
                      ),
                    ),
                  );
                },
              ),
              IconButton(
                icon: Icon(
                  Icons.show_chart,
                  size: 19,
                  color: _showAccelHud ? accent : fg,
                ),
                tooltip: '가속도 그래프',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: EdgeInsets.zero,
                onPressed: () => setState(() => _showAccelHud = !_showAccelHud),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: serverStatus.isConnected
                            ? const Color(0xFF34C759)
                            : const Color(0xFFF5A623),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'S${deviceSettings.slot}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: fg,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEditTopBar(
    LayoutPresetsStore store,
    ControllerLayoutPreset preset,
    bool isDark,
  ) {
    final pillBg = isDark ? const Color(0xDD1F1F24) : const Color(0xE8FFFFFF);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: pillBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? Colors.white24 : Colors.black12,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.icon(
                onPressed: () => _toggleEditMode(false),
                icon: const Icon(Icons.check, size: 16),
                label: const Text('편집 완료', style: TextStyle(fontSize: 12)),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
              ),
              const SizedBox(width: 6),
              FilterChip(
                selected: _editLiveTest,
                label: const Text('실시간 테스트', style: TextStyle(fontSize: 11.5)),
                avatar: const Icon(Icons.touch_app, size: 14),
                visualDensity: VisualDensity.compact,
                onSelected: (val) {
                  _releaseAllInputs();
                  setState(() {
                    _editLiveTest = val;
                    _draggingPointerId = null;
                  });
                },
              ),
              const SizedBox(width: 6),
              IconButton(
                onPressed: () =>
                    setState(() => _inspectorExpanded = !_inspectorExpanded),
                icon: Icon(
                  _inspectorExpanded
                      ? Icons.visibility_off_outlined
                      : Icons.tune,
                  size: 18,
                ),
                tooltip: _inspectorExpanded ? '패널 숨김' : '패널 표시',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
              ),
              TextButton.icon(
                onPressed: () {
                  _releaseAllInputs();
                  store.resetActivePresetToDefault();
                  _showSnack('프리셋을 기본값으로 초기화했습니다.');
                },
                icon: const Icon(Icons.restore, size: 16),
                label: const Text('초기화', style: TextStyle(fontSize: 11.5)),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInspectorOverlay({
    required BuildContext context,
    required LayoutPresetsStore store,
    required ControllerLayoutPreset preset,
    required Size size,
    required bool isLandscape,
    required bool isDark,
  }) {
    final selected = preset.elementById(_selectedElementId);
    final dockOnLeft = (selected?.x ?? 0.5) >= 0.5;
    final cardColor = isDark ? const Color(0xEC1C1C22) : const Color(0xF2F8F8FA);
    final borderColor = isDark ? Colors.white24 : Colors.black12;

    final panel = Material(
      color: cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor),
      ),
      elevation: 4,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
              ),
              segments: const [
                ButtonSegment(value: 0, label: Text('버튼')),
                ButtonSegment(value: 1, label: Text('1-2 튜닝')),
                ButtonSegment(value: 2, label: Text('프리셋')),
              ],
              selected: {_selectedTab},
              onSelectionChanged: (sel) =>
                  setState(() => _selectedTab = sel.first),
            ),
          ),
          const Divider(height: 8),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: _selectedTab == 0
                  ? _buildButtonTab(store, preset)
                  : _selectedTab == 1
                      ? _buildOneTwoTab(store, preset, size)
                      : _buildPresetTab(store, preset),
            ),
          ),
        ],
      ),
    );

    if (isLandscape) {
      return SafeArea(
        child: Align(
          alignment: dockOnLeft ? Alignment.bottomLeft : Alignment.bottomRight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 52, 8, 8),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 270,
                maxHeight: math.max(120, size.height - 68),
              ),
              child: panel,
            ),
          ),
        ),
      );
    }

    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 52, 8, 8),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.min(460, size.width - 16),
              maxHeight: math.max(120, math.min(300, size.height * 0.42)),
            ),
            child: panel,
          ),
        ),
      ),
    );
  }

  Widget _buildButtonTab(
    LayoutPresetsStore store,
    ControllerLayoutPreset preset,
  ) {
    final selected =
        preset.elementById(_selectedElementId) ?? preset.elements.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          '컨트롤 선택 (드래그로 위치 이동)',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: preset.elements.map((e) {
            final isSel = e.id == selected.id;
            return ChoiceChip(
              label: Text(
                e.visible ? e.label : '${e.label} (숨김)',
                style: const TextStyle(fontSize: 10.5),
              ),
              selected: isSel,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => setState(() => _selectedElementId = e.id),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text('${selected.label} 표시', style: const TextStyle(fontSize: 12)),
          value: selected.visible,
          onChanged: (val) =>
              store.updateActivePreset(preset.updateElement(selected.copyWith(visible: val))),
        ),
        _CompactSliderRow(
          label: '크기',
          valueText: '${selected.radius.round()} dp',
          value: selected.radius.clamp(16.0, 110.0),
          min: 16.0,
          max: 110.0,
          divisions: 94,
          onChanged: (val) =>
              store.updateActivePreset(preset.updateElement(selected.copyWith(radius: val))),
        ),
        _CompactSliderRow(
          label: '투명도',
          valueText: '${(selected.opacity * 100).round()}%',
          value: selected.opacity,
          min: 0.15,
          max: 1.0,
          divisions: 17,
          onChanged: (val) =>
              store.updateActivePreset(preset.updateElement(selected.copyWith(opacity: val))),
        ),
      ],
    );
  }

  Widget _buildOneTwoTab(
    LayoutPresetsStore store,
    ControllerLayoutPreset preset,
    Size canvasSize,
  ) {
    final tuning = preset.oneTwoTuning;
    final spacing = preset.computeOneTwoSpacing(canvasSize).clamp(54.0, 150.0);
    final angle = preset.computeOneTwoAngleDeg(canvasSize).clamp(-75.0, 75.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _CompactSliderRow(
          label: '1-2 간격',
          valueText: '${spacing.round()} dp',
          value: spacing,
          min: 54.0,
          max: 150.0,
          divisions: 96,
          onChanged: (val) {
            store.updateActivePreset(
              preset.withOneTwoSpacingAndAngle(
                canvasSize: canvasSize,
                spacingPx: val,
                angleDeg: angle,
              ),
            );
          },
        ),
        _CompactSliderRow(
          label: '1-2 기울기',
          valueText: '${angle.round()}°',
          value: angle,
          min: -75.0,
          max: 75.0,
          divisions: 150,
          onChanged: (val) {
            store.updateActivePreset(
              preset.withOneTwoSpacingAndAngle(
                canvasSize: canvasSize,
                spacingPx: spacing,
                angleDeg: val,
              ),
            );
          },
        ),
        _CompactSliderRow(
          label: '터치 반경 민감도',
          valueText: '${tuning.touchRadiusSensitivity.toStringAsFixed(2)}x',
          value: tuning.touchRadiusSensitivity,
          min: 0.0,
          max: 2.5,
          divisions: 50,
          onChanged: (val) => store.updateActivePreset(
            preset.copyWith(
              oneTwoTuning: tuning.copyWith(touchRadiusSensitivity: val),
            ),
          ),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('1↔2 양방향 브릿지 존', style: TextStyle(fontSize: 12)),
          value: tuning.bridgeEnabled,
          onChanged: (val) => store.updateActivePreset(
            preset.copyWith(
              oneTwoTuning: tuning.copyWith(bridgeEnabled: val),
            ),
          ),
        ),
        _CompactSliderRow(
          label: '브릿지 폭',
          valueText: '${tuning.bridgeWidthRatio.toStringAsFixed(2)}x',
          value: tuning.bridgeWidthRatio,
          min: 0.4,
          max: 1.4,
          divisions: 20,
          onChanged: (val) => store.updateActivePreset(
            preset.copyWith(
              oneTwoTuning: tuning.copyWith(bridgeWidthRatio: val),
            ),
          ),
        ),
        _CompactSliderRow(
          label: '브릿지 동시입력 구간',
          valueText:
              '${(tuning.bridgeTriggerRatio * 100).round()}%–${((1.0 - tuning.bridgeTriggerRatio) * 100).round()}%',
          value: tuning.bridgeTriggerRatio.clamp(0.20, 0.48),
          min: 0.20,
          max: 0.48,
          divisions: 28,
          onChanged: (val) => store.updateActivePreset(
            preset.copyWith(
              oneTwoTuning: tuning.copyWith(bridgeTriggerRatio: val),
            ),
          ),
        ),
        _CompactSliderRow(
          label: '히스테리시스',
          valueText: '${(tuning.hysteresisRatio * 100).round()}%',
          value: tuning.hysteresisRatio,
          min: 0.0,
          max: 0.20,
          divisions: 20,
          onChanged: (val) => store.updateActivePreset(
            preset.copyWith(
              oneTwoTuning: tuning.copyWith(hysteresisRatio: val),
            ),
          ),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('터치 디버그 원 표시', style: TextStyle(fontSize: 12)),
          value: tuning.showTouchDebug,
          onChanged: (val) => store.updateActivePreset(
            preset.copyWith(
              oneTwoTuning: tuning.copyWith(showTouchDebug: val),
            ),
          ),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('햅틱 피드백', style: TextStyle(fontSize: 12)),
          value: tuning.hapticsEnabled,
          onChanged: (val) => store.updateActivePreset(
            preset.copyWith(
              oneTwoTuning: tuning.copyWith(hapticsEnabled: val),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPresetTab(
    LayoutPresetsStore store,
    ControllerLayoutPreset preset,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        DropdownButtonFormField<String>(
          initialValue: preset.id,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: '활성 프리셋',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: store.presets
              .map(
                (p) => DropdownMenuItem<String>(
                  value: p.id,
                  child: Text(p.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                ),
              )
              .toList(),
          onChanged: (id) {
            if (id != null) {
              _releaseAllInputs();
              store.selectPreset(id);
            }
          },
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            FilledButton.tonalIcon(
              onPressed: () => _showSavePresetDialog(store),
              icon: const Icon(Icons.save_as, size: 15),
              label: const Text('새 이름으로 저장', style: TextStyle(fontSize: 11)),
              style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
            ),
            OutlinedButton.icon(
              onPressed: () => _showJsonDialog(store),
              icon: const Icon(Icons.data_object, size: 15),
              label: const Text('JSON 입출력', style: TextStyle(fontSize: 11)),
              style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
            ),
            if (!preset.isBuiltIn) ...[
              OutlinedButton.icon(
                onPressed: () => _showRenamePresetDialog(store),
                icon: const Icon(Icons.edit, size: 15),
                label: const Text('이름 변경', style: TextStyle(fontSize: 11)),
                style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  store.deletePreset(preset.id);
                  _showSnack('커스텀 프리셋을 삭제했습니다.');
                },
                icon: const Icon(Icons.delete_outline, size: 15),
                label: const Text('삭제', style: TextStyle(fontSize: 11)),
                style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          '화면 방향',
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        SegmentedButton<DeviceOrientation>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            textStyle: const TextStyle(fontSize: 10.5),
          ),
          segments: const [
            ButtonSegment(
              value: DeviceOrientation.landscapeLeft,
              label: Text('가로 좌'),
            ),
            ButtonSegment(
              value: DeviceOrientation.landscapeRight,
              label: Text('가로 우'),
            ),
            ButtonSegment(
              value: DeviceOrientation.portraitUp,
              label: Text('세로'),
            ),
          ],
          selected: {
            preset.orientation == DeviceOrientation.portraitDown
                ? DeviceOrientation.portraitUp
                : preset.orientation,
          },
          onSelectionChanged: (sel) {
            store.updateActivePreset(preset.copyWith(orientation: sel.first));
          },
        ),
        const SizedBox(height: 4),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Sideways 미사용 시 D-Pad 90° 회전',
            style: TextStyle(fontSize: 11.5),
          ),
          value: preset.rotateDpadForSideways,
          onChanged: (val) => store.updateActivePreset(
            preset.copyWith(rotateDpadForSideways: val),
          ),
        ),
      ],
    );
  }
}

class _HudIconPill extends StatelessWidget {
  final Color backgroundColor;
  final List<Widget> children;

  const _HudIconPill({
    required this.backgroundColor,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Theme.of(context).brightness == Brightness.dark
              ? Colors.white12
              : Colors.black12,
        ),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

class _CompactSliderRow extends StatelessWidget {
  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  const _CompactSliderRow({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 11.5)),
            Text(
              valueText,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        SizedBox(
          height: 28,
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _ControllerCanvasPainter extends CustomPainter {
  final ControllerLayoutPreset preset;
  final WiiControllerTheme wiiTheme;
  final Color accentColor;
  final bool isDark;
  final Set<String> pressedButtons;
  final Set<String> visualDpadDirs;
  final List<TouchPointerSnapshot> pointerSnapshots;
  final bool showBridgeZone;
  final bool isBridgeActive;
  final bool showTouchDebug;
  final bool isEditMode;
  final String? selectedElementId;
  final bool isVirtualShakeActive;

  _ControllerCanvasPainter({
    required this.preset,
    required this.wiiTheme,
    required this.accentColor,
    required this.isDark,
    required this.pressedButtons,
    required this.visualDpadDirs,
    required this.pointerSnapshots,
    required this.showBridgeZone,
    required this.isBridgeActive,
    required this.showTouchDebug,
    required this.isEditMode,
    required this.selectedElementId,
    required this.isVirtualShakeActive,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (isEditMode) {
      _paintAlignmentGrid(canvas, size);
    }

    if (showBridgeZone) {
      _paintBridgeZone(canvas, size);
    }

    for (final elem in preset.elements) {
      if (!elem.visible) continue;
      final isSelected = isEditMode && elem.id == selectedElementId;
      switch (elem.shape) {
        case ControlShape.dpad:
          _paintDpad(canvas, size, elem, isSelected);
        case ControlShape.pill:
          _paintPillButton(canvas, size, elem, isSelected);
        case ControlShape.circle:
          _paintCircleButton(canvas, size, elem, isSelected);
      }
    }

    if (showTouchDebug) {
      _paintTouchDebug(canvas);
    }
  }

  void _paintAlignmentGrid(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06)
      ..strokeWidth = 1.0;
    const step = 40.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  void _paintBridgeZone(Canvas canvas, Size size) {
    final one = preset.elementById('1');
    final two = preset.elementById('2');
    if (one == null || !one.visible || two == null || !two.visible) return;
    if (!preset.oneTwoTuning.bridgeEnabled) return;

    final c1 = one.centerOn(size);
    final c2 = two.centerOn(size);
    final diff = c2 - c1;
    final length = diff.distance;
    if (length < 1.0) return;

    final angle = math.atan2(diff.dy, diff.dx);
    final halfW = math.max(one.radius, two.radius) *
        preset.oneTwoTuning.bridgeWidthRatio;

    canvas.save();
    canvas.translate(c1.dx, c1.dy);
    canvas.rotate(angle);

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTRB(-one.radius * 0.4, -halfW, length + two.radius * 0.4, halfW),
      Radius.circular(halfW),
    );

    final fillPaint = Paint()
      ..color = accentColor.withValues(alpha: isBridgeActive ? 0.20 : 0.07)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(rect, fillPaint);

    final strokePaint = Paint()
      ..color = accentColor.withValues(alpha: isBridgeActive ? 0.85 : 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = isBridgeActive ? 1.8 : 1.2;
    _drawDashedPath(canvas, Path()..addRRect(rect), strokePaint, 5, 4);

    // Draw symmetric bidirectional 1+2 bridge boundary lines across the capsule.
    final lowRatio = preset.oneTwoTuning.bridgeTriggerRatio.clamp(0.20, 0.48);
    final txLow = length * lowRatio;
    final txHigh = length * (1.0 - lowRatio);
    final markerPaint = Paint()
      ..color = const Color(0xFFF5A623).withValues(alpha: 0.75)
      ..strokeWidth = 1.2;
    canvas.drawLine(
      Offset(txLow, -halfW + 4),
      Offset(txLow, halfW - 4),
      markerPaint,
    );
    canvas.drawLine(
      Offset(txHigh, -halfW + 4),
      Offset(txHigh, halfW - 4),
      markerPaint,
    );

    canvas.restore();
  }

  void _paintDpad(
    Canvas canvas,
    Size size,
    ControllerElement elem,
    bool isSelected,
  ) {
    final center = elem.centerOn(size);
    final r = elem.radius;
    final alpha = elem.opacity;

    if (isSelected) {
      canvas.drawCircle(
        center,
        r + 7,
        Paint()
          ..color = accentColor.withValues(alpha: 0.8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }

    // Outer disk.
    canvas.drawCircle(
      center,
      r,
      Paint()..color = wiiTheme.dpadBackground.withValues(alpha: alpha),
    );
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = (isDark ? Colors.white24 : Colors.black26).withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    final armThickness = r * 0.52;
    final armLength = r * 0.62;
    final offset = r * 0.44;

    void drawArm(String dir, Offset armCenter, IconData icon) {
      final active = visualDpadDirs.contains(dir);
      final isHorizontal = dir == 'left' || dir == 'right';
      final w = isHorizontal ? armLength : armThickness;
      final h = isHorizontal ? armThickness : armLength;
      final rrect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: armCenter, width: w, height: h),
        Radius.circular(r * 0.14),
      );
      final fill = active ? accentColor.withValues(alpha: 0.28) : wiiTheme.dpadArrowDefault;
      canvas.drawRRect(rrect, Paint()..color = fill.withValues(alpha: alpha));
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = (active ? accentColor : (isDark ? Colors.white24 : Colors.black26))
              .withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = active ? 1.8 : 1.0,
      );

      final iconColor = active
          ? (isDark ? Colors.white : accentColor)
          : wiiTheme.dpadArrowIconDefault;
      final tp = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontSize: r * 0.28,
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            color: iconColor.withValues(alpha: alpha),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, armCenter - Offset(tp.width / 2, tp.height / 2));
    }

    drawArm('up', center + Offset(0, -offset), Icons.arrow_drop_up);
    drawArm('down', center + Offset(0, offset), Icons.arrow_drop_down);
    drawArm('left', center + Offset(-offset, 0), Icons.arrow_left);
    drawArm('right', center + Offset(offset, 0), Icons.arrow_right);

    // Center hub.
    canvas.drawCircle(
      center,
      r * 0.16,
      Paint()
        ..color = (isDark ? Colors.white10 : Colors.black12)
            .withValues(alpha: alpha),
    );
  }

  void _paintCircleButton(
    Canvas canvas,
    Size size,
    ControllerElement elem,
    bool isSelected,
  ) {
    final center = elem.centerOn(size);
    final r = elem.radius;
    final alpha = elem.opacity;
    final isShake = elem.id == 'SHAKE';
    final pressed = pressedButtons.contains(elem.id) ||
        (isShake && isVirtualShakeActive);

    if (isShake && isVirtualShakeActive) {
      canvas.drawCircle(
        center,
        r + 9,
        Paint()
          ..color = const Color(0xFFF5A623).withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0,
      );
    }

    if (isSelected) {
      canvas.drawCircle(
        center,
        r + 6,
        Paint()
          ..color = accentColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
    }

    final baseFill = pressed
        ? (isShake ? const Color(0xFFF5A623) : accentColor)
        : wiiTheme.buttonColor;
    final borderColor = pressed
        ? (isShake ? const Color(0xFFFFD580) : accentColor)
        : (isShake
            ? const Color(0xFFF5A623).withValues(alpha: 0.7)
            : (isDark ? Colors.white30 : Colors.black26));

    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = pressed
            ? baseFill.withValues(alpha: (alpha * 0.42).clamp(0.28, 0.9))
            : baseFill.withValues(alpha: alpha),
    );
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = borderColor.withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = pressed ? 2.4 : 1.3,
    );

    final fg = pressed
        ? (isDark ? Colors.white : Colors.black87)
        : wiiTheme.buttonForeground;

    if (isShake) {
      final icon = Icons.vibration;
      final iconTp = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontSize: r * 0.65,
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            color: fg.withValues(alpha: alpha),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      iconTp.paint(
        canvas,
        center - Offset(iconTp.width / 2, iconTp.height / 2 + r * 0.16),
      );
      final labelTp = TextPainter(
        text: TextSpan(
          text: 'SHAKE',
          style: TextStyle(
            fontSize: math.max(8, r * 0.25),
            fontWeight: FontWeight.bold,
            color: fg.withValues(alpha: alpha),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      labelTp.paint(canvas, center + Offset(-labelTp.width / 2, r * 0.26));
    } else if (elem.id == 'HOME') {
      final icon = Icons.home;
      final iconTp = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontSize: r * 0.95,
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            color: fg.withValues(alpha: alpha),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      iconTp.paint(canvas, center - Offset(iconTp.width / 2, iconTp.height / 2));
    } else {
      final tp = TextPainter(
        text: TextSpan(
          text: elem.label,
          style: TextStyle(
            fontSize: r * (elem.label.length > 2 ? 0.42 : 0.62),
            fontWeight: FontWeight.w700,
            color: fg.withValues(alpha: alpha),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
    }
  }

  void _paintPillButton(
    Canvas canvas,
    Size size,
    ControllerElement elem,
    bool isSelected,
  ) {
    final center = elem.centerOn(size);
    final w = elem.radius * 2.4;
    final h = elem.radius * 1.15;
    final alpha = elem.opacity;
    final pressed = pressedButtons.contains(elem.id);

    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: w, height: h),
      Radius.circular(h / 2),
    );

    if (isSelected) {
      canvas.drawRRect(
        rect.inflate(5),
        Paint()
          ..color = accentColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
    }

    canvas.drawRRect(
      rect,
      Paint()
        ..color = (pressed
                ? accentColor.withValues(alpha: 0.38)
                : wiiTheme.buttonColor)
            .withValues(alpha: alpha),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..color = (pressed
                ? accentColor
                : (isDark ? Colors.white30 : Colors.black26))
            .withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = pressed ? 2.0 : 1.2,
    );

    final tp = TextPainter(
      text: TextSpan(
        text: elem.label,
        style: TextStyle(
          fontSize: math.max(9, h * 0.38),
          fontWeight: FontWeight.w600,
          color: wiiTheme.buttonForeground.withValues(alpha: alpha),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  void _paintTouchDebug(Canvas canvas) {
    final sens = preset.oneTwoTuning.touchRadiusSensitivity;
    for (final p in pointerSnapshots) {
      final rawMajor = p.radiusMajor;
      final rawMinor = p.radiusMinor > 0 ? p.radiusMinor : rawMajor;
      final visMajor = math.max(rawMajor, 10.0);
      final visMinor = math.max(rawMinor, 8.0);
      final expanded = rawMajor * sens;

      canvas.save();
      canvas.translate(p.position.dx, p.position.dy);
      canvas.rotate(p.orientation);
      final ovalRect = Rect.fromCenter(
        center: Offset.zero,
        width: visMinor * 2,
        height: visMajor * 2,
      );
      canvas.drawOval(
        ovalRect,
        Paint()..color = const Color(0xFFF5C04E).withValues(alpha: 0.32),
      );
      canvas.drawOval(
        ovalRect,
        Paint()
          ..color = const Color(0xFFB57618)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      canvas.restore();

      if (expanded > 1.0) {
        final dashed = Path()
          ..addOval(Rect.fromCircle(center: p.position, radius: expanded));
        _drawDashedPath(
          canvas,
          dashed,
          Paint()
            ..color = const Color(0xFFF5A623).withValues(alpha: 0.85)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
          4,
          4,
        );
      }

      canvas.drawCircle(
        p.position,
        3.5,
        Paint()..color = const Color(0xFFB57618),
      );

      final label = 'r=${rawMajor.toStringAsFixed(1)}dp'
          '${p.inBridgeActive ? " [BR]" : ""}'
          '${p.startedOnOne ? " [S1]" : ""}';
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: isDark ? const Color(0xFFF5D77F) : const Color(0xFF7A4B00),
            backgroundColor:
                (isDark ? Colors.black : Colors.white).withValues(alpha: 0.6),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, p.position + Offset(-tp.width / 2, -visMajor - 18));
    }
  }

  void _drawDashedPath(
    Canvas canvas,
    Path path,
    Paint paint,
    double dashLength,
    double gapLength,
  ) {
    for (final metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ControllerCanvasPainter oldDelegate) => true;
}
