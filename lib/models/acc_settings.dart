import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AccSettings extends ChangeNotifier {
  static const List<int> supportedSamplingRates = [100, 200];

  bool enabled = true;
  SharedPreferences preferences;
  bool adjustToDeviceOrientation = false;
  bool invertAccX = true;
  bool invertAccY = true;
  bool invertAccZ = false;
  double sensitivity = 1.0;
  int samplingRateHz = 200;
  double virtualShakeGainG = 3.2;
  bool landscapeAxisAutoSync = true;

  AccSettings(
    this.preferences,
    this.enabled,
    this.adjustToDeviceOrientation,
    this.invertAccX,
    this.invertAccY,
    this.invertAccZ,
    this.sensitivity, {
    this.samplingRateHz = 200,
    this.virtualShakeGainG = 3.2,
    this.landscapeAxisAutoSync = true,
  });

  void setAccEnabled(bool value) {
    enabled = value;
    notifyListeners();
    preferences.setBool('acc_enabled', value);
  }

  void setAdjustToDeviceOrientation(bool value) {
    adjustToDeviceOrientation = value;
    notifyListeners();
    preferences.setBool('adjust_acc_orientation', value);
  }

  void setInvertAccX(bool value) {
    invertAccX = value;
    notifyListeners();
    preferences.setBool('invert_acc_x', value);
  }

  void setInvertAccY(bool value) {
    invertAccY = value;
    notifyListeners();
    preferences.setBool('invert_acc_y', value);
  }

  void setInvertAccZ(bool value) {
    invertAccZ = value;
    notifyListeners();
    preferences.setBool('invert_acc_z', value);
  }

  void setAccSensitivity(double value) {
    sensitivity = value.clamp(0.5, 3.0);
    notifyListeners();
    preferences.setDouble('acc_sensitivity', sensitivity);
  }

  // Kept for backward compatibility with existing callers.
  void setGyroSensitivity(double value) => setAccSensitivity(value);

  void setSamplingRateHz(int hz) {
    samplingRateHz = hz == 100 ? 100 : 200;
    notifyListeners();
    preferences.setInt('acc_sampling_rate_hz', samplingRateHz);
  }

  void setVirtualShakeGainG(double g) {
    virtualShakeGainG = g.clamp(2.0, 5.0);
    notifyListeners();
    preferences.setDouble('virtual_shake_gain_g', virtualShakeGainG);
  }

  void setLandscapeAxisAutoSync(bool value) {
    landscapeAxisAutoSync = value;
    notifyListeners();
    preferences.setBool('landscape_axis_auto_sync', value);
  }

  void clear() {
    enabled = true;
    adjustToDeviceOrientation = false;
    invertAccX = true;
    invertAccY = true;
    invertAccZ = false;
    sensitivity = 1.0;
    samplingRateHz = 200;
    virtualShakeGainG = 3.2;
    landscapeAxisAutoSync = true;
    notifyListeners();
  }

  factory AccSettings.getSettings(SharedPreferences preferences) {
    final storedRate = preferences.getInt('acc_sampling_rate_hz');
    final rate = storedRate == 100 ? 100 : 200;
    return AccSettings(
      preferences,
      preferences.getBool('acc_enabled') ?? true,
      preferences.getBool('adjust_acc_orientation') ?? false,
      preferences.getBool('invert_acc_x') ?? true,
      preferences.getBool('invert_acc_y') ?? true,
      preferences.getBool('invert_acc_z') ?? false,
      (preferences.getDouble('acc_sensitivity') ?? 1.0).clamp(0.5, 3.0),
      samplingRateHz: rate,
      virtualShakeGainG:
          (preferences.getDouble('virtual_shake_gain_g') ?? 3.2).clamp(2.0, 5.0),
      landscapeAxisAutoSync:
          preferences.getBool('landscape_axis_auto_sync') ?? true,
    );
  }

  @override
  String toString() =>
      """adjustToDeviceOrientation: $adjustToDeviceOrientation,
               invertAccX: $invertAccX,
               invertAccY: $invertAccY,
               invertAccZ: $invertAccZ,
               sensitivity: $sensitivity,
               samplingRateHz: $samplingRateHz,
               virtualShakeGainG: $virtualShakeGainG,
               landscapeAxisAutoSync: $landscapeAxisAutoSync""";
}
