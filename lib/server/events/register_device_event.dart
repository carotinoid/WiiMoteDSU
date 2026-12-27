class RegisterDeviceEvent {
  final int slot;
  final String deviceName;
  final List<int> mac;
  final int model;

  const RegisterDeviceEvent({
    required this.slot,
    required this.deviceName,
    required this.mac,
    required this.model,
  });
}
