import 'package:wiimote_dsu/server/events/acc_event.dart';
import 'package:wiimote_dsu/server/events/gyro_event.dart';

class DsuDeviceState {
  static const Map<String, String> keyMap = {
    "D_UP": "dpad_up",
    "D_RIGHT": "dpad_right",
    "D_DOWN": "dpad_down",
    "D_LEFT": "dpad_left",
    "A": "button_cross",
    "B": "button_square",
    "1": "button_triangle",
    "2": "button_circle",
    "MINUS": "button_share",
    "PLUS": "button_options",
    "HOME": "button_ps",
    "LEFT_ANALOG_X": "left_analog_x",
    "LEFT_ANALOG_Y": "left_analog_y",
    "RIGHT_ANALOG_X": "right_analog_x",
    "RIGHT_ANALOG_Y": "right_analog_y",
    "L": "button_l1",
    "ZL": "button_l2",
    "R": "button_r1",
    "ZR": "button_r2",
    "y": "button_square",
    "x": "button_triangle",
    "a": "button_cross",
    "b": "button_circle",
    "recenter": "touch_button",
  };

  final String deviceName;
  final List<int> mac;
  final int model;
  int slot;
  bool disconnected = false;

  double motionX = 0.0;
  double motionY = 0.0;
  double motionZ = 0.0;

  double accX = 0.0;
  double accY = 0.0;
  double accZ = 0.0;

  int motionTimestampUs = 0;

  final Map<String, int> state = {
    "left_analog_x": 0x00,
    "left_analog_y": 0x00,
    "right_analog_x": 0x00,
    "right_analog_y": 0x00,
    "dpad_up": 0x00,
    "dpad_down": 0x00,
    "dpad_left": 0x00,
    "dpad_right": 0x00,
    "button_cross": 0x00,
    "button_circle": 0x00,
    "button_square": 0x00,
    "button_triangle": 0x00,
    "button_l1": 0x00,
    "button_l2": 0x00,
    "button_l3": 0x00,
    "button_r1": 0x00,
    "button_r2": 0x00,
    "button_r3": 0x00,
    "button_share": 0x00,
    "button_options": 0x00,
    "button_ps": 0x00,
    "motion_y": 0x00,
    "motion_x": 0x00,
    "motion_z": 0x00,
    "orientation_roll": 0x00,
    "orientation_yaw": 0x00,
    "orientation_pitch": 0x00,
    "timestamp": 0x00,
    "battery": 0x05,
    "touch_button": 0x00,
  };

  DsuDeviceState({
    required this.deviceName,
    required this.mac,
    required this.model,
    this.slot = 0,
  });

  void setState(String btnType, int value) {
    final mapped = keyMap[btnType];
    if (mapped == null) return;
    state[mapped] = value;
  }

  void setStates(Map<String, int> btnTypeStates) {
    btnTypeStates.forEach((key, value) {
      final mapped = keyMap[key];
      if (mapped != null) {
        state[mapped] = value;
      }
    });
  }

  void setAcc(AccEvent accEvent) {
    accX = accEvent.x;
    accY = accEvent.y;
    accZ = accEvent.z;
    motionTimestampUs = accEvent.timestampUs;
  }

  void setGyro(GyroEvent gyroEvent) {
    // Do NOT update motionTimestampUs here; Cemuhook DSU expects motion timestamp
    // to advance only when accelerometer data updates.
    motionX = gyroEvent.x;
    motionY = gyroEvent.y;
    motionZ = gyroEvent.z;
  }

  Map<String, int> getReport() => state;
}
