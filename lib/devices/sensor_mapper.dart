import 'dart:math' as math;

import 'package:flutter/services.dart';

class SensorMapper {
  SensorMapper._();

  static const double gravityMetersPerSecSq = 9.80665;

  static double mps2ToG(double value) => value / gravityMetersPerSecSq;

  static double radToDeg(double radians) => radians * 180.0 / math.pi;

  static ({double x, double y, double z}) _mapOrientationAxes(
    double rawX,
    double rawY,
    double rawZ,
    DeviceOrientation orientation,
  ) {
    switch (orientation) {
      case DeviceOrientation.portraitUp:
        return (x: rawX, y: rawZ, z: rawY);
      case DeviceOrientation.portraitDown:
        return (x: -rawX, y: rawZ, z: -rawY);
      case DeviceOrientation.landscapeLeft:
        return (x: -rawY, y: rawZ, z: rawX);
      case DeviceOrientation.landscapeRight:
        return (x: rawY, y: rawZ, z: -rawX);
    }
  }

  static ({double x, double y, double z}) mapAccelerometer(
    double rawX,
    double rawY,
    double rawZ,
    DeviceOrientation orientation, {
    required bool invertX,
    required bool invertY,
    required bool invertZ,
    required double sensitivity,
  }) {
    final mapped = _mapOrientationAxes(rawX, rawY, rawZ, orientation);
    return (
      x: mps2ToG(mapped.x) * (invertX ? -1.0 : 1.0) * sensitivity,
      y: mps2ToG(mapped.y) * (invertY ? -1.0 : 1.0) * sensitivity,
      z: mps2ToG(mapped.z) * (invertZ ? -1.0 : 1.0) * sensitivity,
    );
  }

  static ({double x, double y, double z}) mapGyroscope(
    double rawX,
    double rawY,
    double rawZ,
    DeviceOrientation orientation, {
    required bool invertX,
    required bool invertY,
    required bool invertZ,
    required double sensitivity,
  }) {
    final mapped = _mapOrientationAxes(rawX, rawY, rawZ, orientation);
    return (
      x: radToDeg(mapped.x) * (invertX ? -1.0 : 1.0) * sensitivity,
      y: radToDeg(mapped.y) * (invertY ? -1.0 : 1.0) * sensitivity,
      z: radToDeg(mapped.z) * (invertZ ? -1.0 : 1.0) * sensitivity,
    );
  }
}
