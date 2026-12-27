import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:dchs_motion_sensors/dchs_motion_sensors.dart';
import 'package:wiimote_dsu/devices/accel_telemetry.dart';
import 'package:wiimote_dsu/devices/sensor_mapper.dart';
import 'package:wiimote_dsu/models/acc_settings.dart';
import 'package:wiimote_dsu/models/device_settings.dart';
import 'package:wiimote_dsu/models/gyro_settings.dart';
import 'package:wiimote_dsu/models/input_debug_state.dart';
import 'package:wiimote_dsu/server/dsu_device_state.dart';
import 'package:wiimote_dsu/server/events/acc_event.dart';
import 'package:wiimote_dsu/server/events/change_slot_event.dart';
import 'package:wiimote_dsu/server/events/gyro_event.dart';
import 'package:wiimote_dsu/server/events/register_device_event.dart';

class Device {
  static const name = "WiiMoteDSU";

  String get deviceName => name;

  late SendPort serverSendPort;
  var disconnected = false;
  var mac = [0xFA, 0xCE, 0xB0, 0x0C, 0x00, 0x11];
  var model = 0x01;

  GyroscopeEvent? previousGyroEvent;
  late GyroSettings gyroSettings;
  late AccSettings accSettings;
  late DeviceSettings deviceSettings;

  final AccelTelemetry telemetry = AccelTelemetry();
  final InputDebugState? inputDebugState;

  StreamSubscription<AccelerometerEvent>? accSubscription;
  StreamSubscription<GyroscopeEvent>? gyroSubscription;
  bool _started = false;
  bool _paused = false;
  int _appliedSamplingRateHz = 200;
  int _lastSentTimestampUs = 0;

  // Gyroscope specific
  bool adjustToDeviceOrientation = false;
  bool invertGyroX = false;
  bool invertGyroY = false;
  bool invertGyroZ = false;
  double sensitivity = 1.0;

  // Accelerometer specific
  bool accEnabled = true;
  bool adjustToDeviceOrientationAcc = false;
  bool invertAccX = false;
  bool invertAccY = false;
  bool invertAccZ = false;
  double accSensitivity = 1.0;

  double motionX = 0;
  double motionY = 0;
  double motionZ = 0;

  double accX = 0;
  double accY = 0;
  double accZ = 0;

  DeviceOrientation orientation = DeviceOrientation.portraitUp;
  int slot = 0;

  Map<String, String> get keyMap => DsuDeviceState.keyMap;

  Device(
    this.gyroSettings,
    this.accSettings,
    this.deviceSettings,
    this.serverSendPort, {
    this.inputDebugState,
  }) {
    gyroSettings.addListener(onGyroSettingsChanged);
    accSettings.addListener(onAccSettingsChanged);
    deviceSettings.addListener(onDeviceSettingsChanged);
    try {
      initGyroSettings();
      initAccSettings();
      initDeviceSettings();
    } catch (error) {
      print("error initializing device settings: $error");
    }
  }

  RegisterDeviceEvent toRegisterEvent() {
    return RegisterDeviceEvent(
      slot: slot,
      deviceName: deviceName,
      mac: List<int>.from(mac),
      model: model,
    );
  }

  void initGyroSettings() {
    adjustToDeviceOrientation = gyroSettings.adjustToDeviceOrientation;
    invertGyroX = gyroSettings.invertGyroX;
    invertGyroY = gyroSettings.invertGyroY;
    invertGyroZ = gyroSettings.invertGyroZ;
    sensitivity = gyroSettings.sensitivity;
  }

  void initAccSettings() {
    accEnabled = accSettings.enabled;
    adjustToDeviceOrientationAcc = accSettings.adjustToDeviceOrientation;
    invertAccX = accSettings.invertAccX;
    invertAccY = accSettings.invertAccY;
    invertAccZ = accSettings.invertAccZ;
    accSensitivity = accSettings.sensitivity;

    if (_started &&
        !_paused &&
        _appliedSamplingRateHz != accSettings.samplingRateHz) {
      _applySamplingRate();
    }
  }

  void initDeviceSettings() {
    orientation = deviceSettings.orientation;
    final prevSlot = slot;
    slot = deviceSettings.slot;

    if (prevSlot != slot) {
      serverSendPort.send(ChangeSlotEvent(prevSlot, slot));
    }
  }

  void onGyroSettingsChanged() {
    initGyroSettings();
  }

  void onAccSettingsChanged() {
    initAccSettings();
  }

  void onDeviceSettingsChanged() {
    initDeviceSettings();
  }

  void _applySamplingRate() {
    _appliedSamplingRateHz = accSettings.samplingRateHz;
    final intervalUs = 1000000 ~/ _appliedSamplingRateHz;
    // IMPORTANT: Do NOT await these setters; dchs_motion_sensors native handlers
    // omit result.success(...), so awaiting would hang indefinitely.
    motionSensors.accelerometerUpdateInterval = intervalUs;
    motionSensors.gyroscopeUpdateInterval = intervalUs;
  }

  int _nextTimestampUs() {
    final nowUs = DateTime.now().microsecondsSinceEpoch;
    final next = math.max(_lastSentTimestampUs + 1, nowUs);
    _lastSentTimestampUs = next;
    return next;
  }

  void start() {
    _started = true;
    _paused = false;
    _applySamplingRate();

    accSubscription?.cancel();
    accSubscription =
        motionSensors.accelerometer.listen((AccelerometerEvent event) {
      if (!accEnabled || _paused) {
        return;
      }

      final mapped = SensorMapper.mapAccelerometer(
        event.x,
        event.y,
        event.z,
        orientation,
        invertX: invertAccX,
        invertY: invertAccY,
        invertZ: invertAccZ,
        sensitivity: accSensitivity,
      );

      accX = mapped.x;
      accY = mapped.y;
      accZ = mapped.z;

      final ts = _nextTimestampUs();
      serverSendPort.send(AccEvent(slot, accX, accY, accZ, timestampUs: ts));
      telemetry.recordSample(accX, accY, accZ);
      inputDebugState?.recordAccelSample(accX, accY, accZ);
    });

    gyroSubscription?.cancel();
    gyroSubscription = motionSensors.gyroscope.listen((GyroscopeEvent event) {
      if (_paused) {
        return;
      }

      final mapped = SensorMapper.mapGyroscope(
        event.x,
        event.y,
        event.z,
        orientation,
        invertX: invertGyroX,
        invertY: invertGyroY,
        invertZ: invertGyroZ,
        sensitivity: sensitivity,
      );

      motionX = mapped.x;
      motionY = mapped.y;
      motionZ = mapped.z;

      previousGyroEvent = event;

      serverSendPort.send(GyroEvent(slot, motionX, motionY, motionZ));
    });
  }

  /// Pauses sensor subscriptions when app moves to background.
  void pause() {
    _paused = true;
    accSubscription?.cancel();
    accSubscription = null;
    gyroSubscription?.cancel();
    gyroSubscription = null;
  }

  /// Re-subscribes motion sensors when app returns to foreground.
  void resume() {
    if (!_started) {
      return;
    }
    start();
  }

  void dispose() {
    pause();
    gyroSettings.removeListener(onGyroSettingsChanged);
    accSettings.removeListener(onAccSettingsChanged);
    deviceSettings.removeListener(onDeviceSettingsChanged);
    telemetry.dispose();
  }
}
