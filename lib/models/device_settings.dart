import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiimote_dsu/ui/layouts/custom_canvas_layout.dart';
import 'package:wiimote_dsu/ui/layouts/only_dpad_layout.dart';
import 'package:wiimote_dsu/ui/layouts/wii_classic_layout.dart';
import 'package:wiimote_dsu/ui/layouts/wii_mote_layout.dart';

class DeviceSettings extends ChangeNotifier {
  static const List<String> available = [
    CustomCanvasLayout.name,
    WiiMoteLayout.name,
    OnlyDpadLayout.name,
    WiiClassicLayout.name,
  ];

  SharedPreferences preferences;
  String deviceName;
  DeviceOrientation orientation;
  int slot;

  DeviceSettings(
    this.preferences,
    this.deviceName,
    this.orientation, {
    this.slot = 0,
  });

  void setDeviceByName(String deviceName) {
    if (DeviceSettings.available.contains(deviceName)) {
      this.deviceName = deviceName;
    } else {
      this.deviceName = CustomCanvasLayout.name;
    }
    preferences.setString("current_device", this.deviceName);
    notifyListeners();
  }

  void setDeviceOrientation(DeviceOrientation orientation) {
    if (DeviceOrientation.values.contains(orientation)) {
      this.orientation = orientation;
    } else {
      this.orientation = DeviceOrientation.landscapeLeft;
    }
    preferences.setString(
      "device_orientation",
      this.orientation.toString().split(".")[1],
    );
    notifyListeners();
  }

  void setSlot(int slot) {
    this.slot = slot;
    preferences.setInt("device_slot", slot);
    notifyListeners();
  }

  Widget getButtonLayout({VoidCallback? onOpenSettings}) {
    switch (deviceName) {
      case CustomCanvasLayout.name:
        return CustomCanvasLayout(onOpenSettings: onOpenSettings);
      case WiiMoteLayout.name:
        return WiiMoteLayout();
      case OnlyDpadLayout.name:
        return OnlyDpadLayout();
      case WiiClassicLayout.name:
        return WiiClassicLayout();
      default:
        return CustomCanvasLayout(onOpenSettings: onOpenSettings);
    }
  }

  List<DeviceOrientation> getPreferredOrientations({
    DeviceOrientation? customCanvasOrientation,
  }) {
    switch (deviceName) {
      case CustomCanvasLayout.name:
        return [
          customCanvasOrientation ?? CustomCanvasLayout.preferredOrientation,
        ];
      case WiiMoteLayout.name:
        return [WiiMoteLayout.preferredOrientation];
      case OnlyDpadLayout.name:
        return [OnlyDpadLayout.preferredOrientation];
      case WiiClassicLayout.name:
        return [WiiClassicLayout.preferredOrientation];
      default:
        return [
          customCanvasOrientation ?? CustomCanvasLayout.preferredOrientation,
        ];
    }
  }

  void clear() {
    setDeviceByName(CustomCanvasLayout.name);
    setDeviceOrientation(DeviceOrientation.landscapeLeft);
  }

  factory DeviceSettings.getSettings(SharedPreferences preferences) {
    final String currentDevice =
        preferences.getString("current_device") ?? CustomCanvasLayout.name;

    final String storedOrientation =
        preferences.getString("device_orientation") ?? "landscapeLeft";
    final DeviceOrientation deviceOrientation = DeviceOrientation.values
        .firstWhere(
      (o) => o.toString() == "DeviceOrientation.$storedOrientation",
      orElse: () => DeviceOrientation.landscapeLeft,
    );

    final int slot = preferences.getInt("device_slot") ?? 0;

    if (DeviceSettings.available.contains(currentDevice)) {
      return DeviceSettings(
        preferences,
        currentDevice,
        deviceOrientation,
        slot: slot,
      );
    }
    return DeviceSettings(
      preferences,
      CustomCanvasLayout.name,
      deviceOrientation,
      slot: slot,
    );
  }
}
