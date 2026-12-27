import 'dart:math' as math;

import 'package:flutter/services.dart';

enum ControlShape { dpad, circle, pill }

class ControllerElement {
  final String id;
  final String label;
  final ControlShape shape;
  final double x; // Normalized 0.04..0.96
  final double y; // Normalized 0.04..0.96
  final double radius; // Logical px (for pill: width=r*2.4, height=r*1.15)
  final double opacity; // 0.15..1.0
  final bool visible;

  const ControllerElement({
    required this.id,
    required this.label,
    required this.shape,
    required this.x,
    required this.y,
    required this.radius,
    this.opacity = 0.85,
    this.visible = true,
  });

  ControllerElement copyWith({
    String? id,
    String? label,
    ControlShape? shape,
    double? x,
    double? y,
    double? radius,
    double? opacity,
    bool? visible,
  }) {
    return ControllerElement(
      id: id ?? this.id,
      label: label ?? this.label,
      shape: shape ?? this.shape,
      x: (x ?? this.x).clamp(0.04, 0.96),
      y: (y ?? this.y).clamp(0.04, 0.96),
      radius: (radius ?? this.radius).clamp(16.0, 120.0),
      opacity: (opacity ?? this.opacity).clamp(0.15, 1.0),
      visible: visible ?? this.visible,
    );
  }

  Offset centerOn(Size canvasSize) => Offset(x * canvasSize.width, y * canvasSize.height);

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'shape': shape.name,
        'x': x,
        'y': y,
        'radius': radius,
        'opacity': opacity,
        'visible': visible,
      };

  factory ControllerElement.fromJson(Map<String, dynamic> json) {
    final shapeName = json['shape'] as String? ?? ControlShape.circle.name;
    final shape = ControlShape.values.firstWhere(
      (s) => s.name == shapeName,
      orElse: () => ControlShape.circle,
    );
    return ControllerElement(
      id: json['id'] as String,
      label: json['label'] as String? ?? json['id'] as String,
      shape: shape,
      x: ((json['x'] as num?)?.toDouble() ?? 0.5).clamp(0.04, 0.96),
      y: ((json['y'] as num?)?.toDouble() ?? 0.5).clamp(0.04, 0.96),
      radius: ((json['radius'] as num?)?.toDouble() ?? 32.0).clamp(16.0, 120.0),
      opacity: ((json['opacity'] as num?)?.toDouble() ?? 0.85).clamp(0.15, 1.0),
      visible: json['visible'] as bool? ?? true,
    );
  }
}

class OneTwoTuning {
  final double touchRadiusSensitivity; // 0.0..2.5
  final bool bridgeEnabled;
  final double bridgeWidthRatio; // 0.4..1.4
  final double bridgeTriggerRatio; // 0.20..0.48 (symmetric bridge: ratio .. 1-ratio)
  final double hysteresisRatio; // 0.0..0.20
  final bool showTouchDebug;
  final bool hapticsEnabled;

  const OneTwoTuning({
    this.touchRadiusSensitivity = 1.0,
    this.bridgeEnabled = true,
    this.bridgeWidthRatio = 0.95,
    this.bridgeTriggerRatio = 0.38,
    this.hysteresisRatio = 0.08,
    this.showTouchDebug = false,
    this.hapticsEnabled = true,
  });

  OneTwoTuning copyWith({
    double? touchRadiusSensitivity,
    bool? bridgeEnabled,
    double? bridgeWidthRatio,
    double? bridgeTriggerRatio,
    double? hysteresisRatio,
    bool? showTouchDebug,
    bool? hapticsEnabled,
  }) {
    return OneTwoTuning(
      touchRadiusSensitivity:
          (touchRadiusSensitivity ?? this.touchRadiusSensitivity).clamp(0.0, 2.5),
      bridgeEnabled: bridgeEnabled ?? this.bridgeEnabled,
      bridgeWidthRatio: (bridgeWidthRatio ?? this.bridgeWidthRatio).clamp(0.4, 1.4),
      bridgeTriggerRatio:
          (bridgeTriggerRatio ?? this.bridgeTriggerRatio).clamp(0.20, 0.48),
      hysteresisRatio: (hysteresisRatio ?? this.hysteresisRatio).clamp(0.0, 0.20),
      showTouchDebug: showTouchDebug ?? this.showTouchDebug,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'touchRadiusSensitivity': touchRadiusSensitivity,
        'bridgeEnabled': bridgeEnabled,
        'bridgeWidthRatio': bridgeWidthRatio,
        'bridgeTriggerRatio': bridgeTriggerRatio,
        'hysteresisRatio': hysteresisRatio,
        'showTouchDebug': showTouchDebug,
        'hapticsEnabled': hapticsEnabled,
      };

  factory OneTwoTuning.fromJson(Map<String, dynamic> json) {
    return OneTwoTuning(
      touchRadiusSensitivity:
          ((json['touchRadiusSensitivity'] as num?)?.toDouble() ?? 1.0)
              .clamp(0.0, 2.5),
      bridgeEnabled: json['bridgeEnabled'] as bool? ?? true,
      bridgeWidthRatio:
          ((json['bridgeWidthRatio'] as num?)?.toDouble() ?? 0.95).clamp(0.4, 1.4),
      bridgeTriggerRatio:
          ((json['bridgeTriggerRatio'] as num?)?.toDouble() ?? 0.38)
              .clamp(0.20, 0.48),
      hysteresisRatio:
          ((json['hysteresisRatio'] as num?)?.toDouble() ?? 0.08).clamp(0.0, 0.20),
      showTouchDebug: json['showTouchDebug'] as bool? ?? false,
      hapticsEnabled: json['hapticsEnabled'] as bool? ?? true,
    );
  }
}

class ControllerLayoutPreset {
  static const String nsmbwId = 'nsmbw_landscape';
  static const String galaxyId = 'galaxy_portrait';
  static const String classicSidewaysId = 'classic_sideways';

  final String id;
  final String name;
  final bool isBuiltIn;
  final DeviceOrientation orientation;
  final bool rotateDpadForSideways;
  final List<ControllerElement> elements;
  final OneTwoTuning oneTwoTuning;

  const ControllerLayoutPreset({
    required this.id,
    required this.name,
    required this.isBuiltIn,
    required this.orientation,
    this.rotateDpadForSideways = false,
    required this.elements,
    this.oneTwoTuning = const OneTwoTuning(),
  });

  ControllerLayoutPreset copyWith({
    String? id,
    String? name,
    bool? isBuiltIn,
    DeviceOrientation? orientation,
    bool? rotateDpadForSideways,
    List<ControllerElement>? elements,
    OneTwoTuning? oneTwoTuning,
  }) {
    return ControllerLayoutPreset(
      id: id ?? this.id,
      name: name ?? this.name,
      isBuiltIn: isBuiltIn ?? this.isBuiltIn,
      orientation: orientation ?? this.orientation,
      rotateDpadForSideways:
          rotateDpadForSideways ?? this.rotateDpadForSideways,
      elements: elements ?? List<ControllerElement>.from(this.elements),
      oneTwoTuning: oneTwoTuning ?? this.oneTwoTuning,
    );
  }

  ControllerElement? elementById(String id) {
    for (final e in elements) {
      if (e.id == id) return e;
    }
    return null;
  }

  ControllerLayoutPreset updateElement(ControllerElement updated) {
    final nextElements = [
      for (final e in elements) e.id == updated.id ? updated : e,
    ];
    return copyWith(elements: nextElements);
  }

  double computeOneTwoSpacing(Size canvasSize) {
    final one = elementById('1');
    final two = elementById('2');
    if (one == null || two == null) return 86.0;
    return (two.centerOn(canvasSize) - one.centerOn(canvasSize)).distance;
  }

  double computeOneTwoAngleDeg(Size canvasSize) {
    final one = elementById('1');
    final two = elementById('2');
    if (one == null || two == null) return -22.0;
    final delta = two.centerOn(canvasSize) - one.centerOn(canvasSize);
    return math.atan2(delta.dy, delta.dx) * 180.0 / math.pi;
  }

  ControllerLayoutPreset withOneTwoSpacingAndAngle({
    required Size canvasSize,
    required double spacingPx,
    required double angleDeg,
  }) {
    final one = elementById('1');
    final two = elementById('2');
    if (one == null || two == null || canvasSize.width <= 0 || canvasSize.height <= 0) {
      return this;
    }

    final c1 = one.centerOn(canvasSize);
    final c2 = two.centerOn(canvasSize);
    final mid = Offset((c1.dx + c2.dx) / 2.0, (c1.dy + c2.dy) / 2.0);
    final rad = angleDeg * math.pi / 180.0;
    final halfVec = Offset(math.cos(rad) * spacingPx / 2.0, math.sin(rad) * spacingPx / 2.0);

    final nextC1 = mid - halfVec;
    final nextC2 = mid + halfVec;

    final updatedOne = one.copyWith(
      x: (nextC1.dx / canvasSize.width).clamp(0.04, 0.96),
      y: (nextC1.dy / canvasSize.height).clamp(0.04, 0.96),
    );
    final updatedTwo = two.copyWith(
      x: (nextC2.dx / canvasSize.width).clamp(0.04, 0.96),
      y: (nextC2.dy / canvasSize.height).clamp(0.04, 0.96),
    );

    return updateElement(updatedOne).updateElement(updatedTwo);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isBuiltIn': isBuiltIn,
        'orientation': orientation.name,
        'rotateDpadForSideways': rotateDpadForSideways,
        'elements': elements.map((e) => e.toJson()).toList(),
        'oneTwoTuning': oneTwoTuning.toJson(),
      };

  factory ControllerLayoutPreset.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final rawElements = json['elements'];
    if (id is! String || name is! String || rawElements is! List) {
      throw const FormatException('Invalid preset JSON: missing id, name, or elements.');
    }

    final orientationName = json['orientation'] as String? ?? 'landscapeLeft';
    final orientation = DeviceOrientation.values.firstWhere(
      (o) => o.name == orientationName,
      orElse: () => DeviceOrientation.landscapeLeft,
    );

    final elements = rawElements
        .map((item) {
          if (item is! Map<String, dynamic>) {
            throw const FormatException('Invalid element entry in preset JSON.');
          }
          return ControllerElement.fromJson(item);
        })
        .toList();

    final rawTuning = json['oneTwoTuning'];
    final tuning = rawTuning is Map<String, dynamic>
        ? OneTwoTuning.fromJson(rawTuning)
        : const OneTwoTuning();

    return ControllerLayoutPreset(
      id: id,
      name: name,
      isBuiltIn: json['isBuiltIn'] as bool? ?? false,
      orientation: orientation,
      rotateDpadForSideways: json['rotateDpadForSideways'] as bool? ?? false,
      elements: elements,
      oneTwoTuning: tuning,
    );
  }

  static List<ControllerLayoutPreset> builtInPresets() => [
        const ControllerLayoutPreset(
          id: nsmbwId,
          name: 'New Super Mario Bros. Wii (가로)',
          isBuiltIn: true,
          orientation: DeviceOrientation.landscapeLeft,
          rotateDpadForSideways: false,
          elements: [
            ControllerElement(
              id: 'dpad',
              label: 'D-Pad',
              shape: ControlShape.dpad,
              x: 0.16,
              y: 0.62,
              radius: 74,
              opacity: 0.85,
            ),
            ControllerElement(
              id: '1',
              label: '1',
              shape: ControlShape.circle,
              x: 0.76,
              y: 0.68,
              radius: 36,
              opacity: 0.90,
            ),
            ControllerElement(
              id: '2',
              label: '2',
              shape: ControlShape.circle,
              x: 0.855,
              y: 0.595,
              radius: 36,
              opacity: 0.90,
            ),
            ControllerElement(
              id: 'SHAKE',
              label: 'SHAKE',
              shape: ControlShape.circle,
              x: 0.72,
              y: 0.34,
              radius: 30,
              opacity: 0.85,
            ),
            ControllerElement(
              id: 'A',
              label: 'A',
              shape: ControlShape.circle,
              x: 0.89,
              y: 0.30,
              radius: 24,
              opacity: 0.75,
            ),
            ControllerElement(
              id: 'B',
              label: 'B',
              shape: ControlShape.circle,
              x: 0.62,
              y: 0.44,
              radius: 22,
              opacity: 0.65,
            ),
            ControllerElement(
              id: 'MINUS',
              label: '-',
              shape: ControlShape.circle,
              x: 0.41,
              y: 0.16,
              radius: 19,
              opacity: 0.70,
            ),
            ControllerElement(
              id: 'HOME',
              label: 'HOME',
              shape: ControlShape.circle,
              x: 0.50,
              y: 0.16,
              radius: 20,
              opacity: 0.70,
            ),
            ControllerElement(
              id: 'PLUS',
              label: '+',
              shape: ControlShape.circle,
              x: 0.59,
              y: 0.16,
              radius: 19,
              opacity: 0.70,
            ),
            ControllerElement(
              id: 'recenter',
              label: 'Recenter',
              shape: ControlShape.pill,
              x: 0.50,
              y: 0.86,
              radius: 22,
              opacity: 0.65,
              visible: false,
            ),
          ],
          oneTwoTuning: OneTwoTuning(),
        ),
        const ControllerLayoutPreset(
          id: galaxyId,
          name: 'Super Mario Galaxy (세로)',
          isBuiltIn: true,
          orientation: DeviceOrientation.portraitUp,
          rotateDpadForSideways: false,
          elements: [
            ControllerElement(
              id: 'dpad',
              label: 'D-Pad',
              shape: ControlShape.dpad,
              x: 0.50,
              y: 0.22,
              radius: 68,
              opacity: 0.88,
            ),
            ControllerElement(
              id: 'recenter',
              label: 'Recenter',
              shape: ControlShape.pill,
              x: 0.50,
              y: 0.38,
              radius: 22,
              opacity: 0.80,
            ),
            ControllerElement(
              id: 'A',
              label: 'A',
              shape: ControlShape.circle,
              x: 0.50,
              y: 0.50,
              radius: 36,
              opacity: 0.90,
            ),
            ControllerElement(
              id: 'B',
              label: 'B',
              shape: ControlShape.circle,
              x: 0.22,
              y: 0.54,
              radius: 32,
              opacity: 0.85,
            ),
            ControllerElement(
              id: 'SHAKE',
              label: 'SHAKE',
              shape: ControlShape.circle,
              x: 0.78,
              y: 0.54,
              radius: 32,
              opacity: 0.85,
            ),
            ControllerElement(
              id: 'MINUS',
              label: '-',
              shape: ControlShape.circle,
              x: 0.30,
              y: 0.68,
              radius: 20,
              opacity: 0.78,
            ),
            ControllerElement(
              id: 'HOME',
              label: 'HOME',
              shape: ControlShape.circle,
              x: 0.50,
              y: 0.68,
              radius: 20,
              opacity: 0.78,
            ),
            ControllerElement(
              id: 'PLUS',
              label: '+',
              shape: ControlShape.circle,
              x: 0.70,
              y: 0.68,
              radius: 20,
              opacity: 0.78,
            ),
            ControllerElement(
              id: '1',
              label: '1',
              shape: ControlShape.circle,
              x: 0.41,
              y: 0.84,
              radius: 30,
              opacity: 0.90,
            ),
            ControllerElement(
              id: '2',
              label: '2',
              shape: ControlShape.circle,
              x: 0.59,
              y: 0.80,
              radius: 30,
              opacity: 0.90,
            ),
          ],
          oneTwoTuning: OneTwoTuning(),
        ),
        const ControllerLayoutPreset(
          id: classicSidewaysId,
          name: 'Sideways WiiMote (심플 가로)',
          isBuiltIn: true,
          orientation: DeviceOrientation.landscapeLeft,
          rotateDpadForSideways: false,
          elements: [
            ControllerElement(
              id: 'dpad',
              label: 'D-Pad',
              shape: ControlShape.dpad,
              x: 0.16,
              y: 0.60,
              radius: 76,
              opacity: 0.90,
            ),
            ControllerElement(
              id: '1',
              label: '1',
              shape: ControlShape.circle,
              x: 0.76,
              y: 0.66,
              radius: 38,
              opacity: 0.92,
            ),
            ControllerElement(
              id: '2',
              label: '2',
              shape: ControlShape.circle,
              x: 0.86,
              y: 0.57,
              radius: 38,
              opacity: 0.92,
            ),
            ControllerElement(
              id: 'SHAKE',
              label: 'SHAKE',
              shape: ControlShape.circle,
              x: 0.74,
              y: 0.30,
              radius: 30,
              opacity: 0.85,
            ),
            ControllerElement(
              id: 'A',
              label: 'A',
              shape: ControlShape.circle,
              x: 0.89,
              y: 0.28,
              radius: 24,
              opacity: 0.75,
              visible: false,
            ),
            ControllerElement(
              id: 'B',
              label: 'B',
              shape: ControlShape.circle,
              x: 0.62,
              y: 0.42,
              radius: 22,
              opacity: 0.65,
              visible: false,
            ),
            ControllerElement(
              id: 'MINUS',
              label: '-',
              shape: ControlShape.circle,
              x: 0.41,
              y: 0.16,
              radius: 19,
              opacity: 0.72,
            ),
            ControllerElement(
              id: 'HOME',
              label: 'HOME',
              shape: ControlShape.circle,
              x: 0.50,
              y: 0.16,
              radius: 20,
              opacity: 0.72,
            ),
            ControllerElement(
              id: 'PLUS',
              label: '+',
              shape: ControlShape.circle,
              x: 0.59,
              y: 0.16,
              radius: 19,
              opacity: 0.72,
            ),
            ControllerElement(
              id: 'recenter',
              label: 'Recenter',
              shape: ControlShape.pill,
              x: 0.50,
              y: 0.86,
              radius: 22,
              opacity: 0.65,
              visible: false,
            ),
          ],
          oneTwoTuning: OneTwoTuning(),
        ),
      ];
}
