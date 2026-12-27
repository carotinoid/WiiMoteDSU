import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wiimote_dsu/devices/accel_telemetry.dart';
import 'package:wiimote_dsu/models/acc_settings.dart';
import 'package:wiimote_dsu/models/app_theme_settings.dart';
import 'package:wiimote_dsu/models/device_settings.dart';
import 'package:wiimote_dsu/models/gyro_settings.dart';
import 'package:wiimote_dsu/models/input_debug_state.dart';
import 'package:wiimote_dsu/models/layout_presets_store.dart';
import 'package:wiimote_dsu/server/events/server_lifecycle_event.dart';
import 'package:wiimote_dsu/server/events/server_status_event.dart';
import 'package:wiimote_dsu/ui/screens/tutorial_screen.dart';
import 'package:wiimote_dsu/ui/widgets/accel_graph.dart';
import 'package:wiimote_dsu/utils/network_interfaces.dart';

final _repoIssuesUri = Uri.parse(
  'https://github.com/marcowindt/WiiMoteDSU/issues',
);

class SettingsScreen extends StatefulWidget {
  @override
  _SettingsScreen createState() => _SettingsScreen();
}

class _SettingsScreen extends State<SettingsScreen> {
  late final TextEditingController controller;
  late Future<List<LocalNetworkAddress>> _addressesFuture;

  @override
  void initState() {
    super.initState();
    controller = TextEditingController(text: '26760');
    _addressesFuture = NetworkAddressHelper.getLocalAddresses();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _refreshAddresses() {
    setState(() {
      _addressesFuture = NetworkAddressHelper.getLocalAddresses();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Consumer5<GyroSettings, AccSettings, DeviceSettings,
          ServerStatusNotifier, AccelTelemetry>(
        builder: (
          BuildContext context,
          GyroSettings gyroSettings,
          AccSettings accSettings,
          DeviceSettings deviceSettings,
          ServerStatusNotifier serverStatus,
          AccelTelemetry telemetry,
          Widget? child,
        ) {
          final presetsStore = context.read<LayoutPresetsStore>();

          return ListView(
            children: [
              const _SectionHeader(title: 'Motion & Shake (흔들기 안정화)'),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                child: AccelGraphWidget(
                  telemetry: telemetry,
                ),
              ),
              ListTile(
                title: const Text('Sensor Sampling Rate'),
                subtitle: const Text('200Hz recommended to capture fast shake peaks'),
                trailing: DropdownButton<int>(
                  value: accSettings.samplingRateHz,
                  onChanged: (int? hz) {
                    if (hz != null) accSettings.setSamplingRateHz(hz);
                  },
                  items: AccSettings.supportedSamplingRates.map((hz) {
                    final ms = 1000 ~/ hz;
                    return DropdownMenuItem<int>(
                      value: hz,
                      child: Text('$hz Hz (${ms}ms)'),
                    );
                  }).toList(),
                ),
              ),
              ListTile(
                title: Text(
                  'Accelerometer Sensitivity (Gain): ${accSettings.sensitivity.toStringAsFixed(2)}x',
                ),
                subtitle: Slider(
                  value: accSettings.sensitivity.clamp(0.5, 3.0),
                  min: 0.5,
                  max: 3.0,
                  divisions: 50,
                  label: '${accSettings.sensitivity.toStringAsFixed(2)}x',
                  onChanged: accSettings.setAccSensitivity,
                ),
              ),
              SwitchListTile(
                title: const Text('Auto-sync Axis with Layout Orientation'),
                subtitle: const Text(
                  'Automatically align motion axes when switching landscape/portrait presets',
                ),
                value: accSettings.landscapeAxisAutoSync,
                onChanged: accSettings.setLandscapeAxisAutoSync,
              ),
              const Divider(),
              const _SectionHeader(title: 'Debug (디버그)'),
              Consumer<InputDebugState>(
                builder: (context, inputDebugState, _) => SwitchListTile(
                  secondary: const Icon(Icons.bug_report_outlined),
                  title: const Text('입력 디버그 팝업 (Input & Spin Debug)'),
                  subtitle: const Text(
                    '현재 입력 중인 모든 키와 스핀(흔들기) 감지를 화면 하단 팝업으로 실시간 표시합니다',
                  ),
                  value: inputDebugState.enabled,
                  onChanged: inputDebugState.setEnabled,
                ),
              ),
              const Divider(),
              const _SectionHeader(title: 'Network (Wi-Fi / USB 테더링)'),
              ListTile(
                leading: Icon(
                  serverStatus.isConnected ? Icons.link : Icons.link_off,
                  color: serverStatus.isConnected
                      ? const Color(0xFF34C759)
                      : const Color(0xFFF5A623),
                ),
                title: Text(
                  serverStatus.isConnected
                      ? 'DSU Client Connected (${serverStatus.connectedClients.length})'
                      : 'Waiting for DSU client...',
                ),
                subtitle: serverStatus.isConnected
                    ? Text(serverStatus.connectedClients.join(', '))
                    : const Text(
                        'Configure Dolphin Alternate Input Sources with an IP below',
                      ),
                trailing: TextButton.icon(
                  onPressed: () {
                    context.read<SendPort>().send(
                          const ServerLifecycleEvent(
                            ServerLifecycleAction.rebind,
                          ),
                        );
                    _refreshAddresses();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('DSU 서버 소켓을 재연결했습니다.'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('재연결'),
                ),
              ),
              FutureBuilder<List<LocalNetworkAddress>>(
                future: _addressesFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const ListTile(
                      title: Text('Scanning network interfaces...'),
                      trailing: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    );
                  }
                  final addresses = snapshot.data ?? const [];
                  if (addresses.isEmpty) {
                    return ListTile(
                      title: const Text('No IPv4 address found'),
                      subtitle: const Text('Connect to Wi-Fi or enable USB tethering'),
                      trailing: IconButton(
                        icon: const Icon(Icons.refresh),
                        onPressed: _refreshAddresses,
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final entry in addresses)
                        ListTile(
                          leading: Icon(
                            entry.kindLabel == 'USB Tethering'
                                ? Icons.usb
                                : (entry.kindLabel == 'Wi-Fi'
                                    ? Icons.wifi
                                    : Icons.lan),
                          ),
                          title: Text(entry.address),
                          subtitle: Text(
                            '${entry.kindLabel} • ${entry.interfaceName}',
                          ),
                          trailing: const Icon(Icons.copy, size: 18),
                          onTap: () async {
                            await Clipboard.setData(
                              ClipboardData(text: entry.address),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Copied ${entry.address}'),
                                  duration: const Duration(seconds: 1),
                                ),
                              );
                            }
                          },
                        ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: TextButton.icon(
                            onPressed: _refreshAddresses,
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text('Refresh IPs'),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              ListTile(
                title: const Text('Port'),
                trailing: Text(controller.text),
              ),
              const Divider(),
              const _SectionHeader(title: 'General & Sensor Details'),
              ListTile(
                title: const Text('Dark controller theme'),
                subtitle: const Text(
                  'Use a dark color scheme inspired by classic game controllers. App follows device light/dark when off.',
                ),
                leading: const Icon(Icons.palette_outlined),
                trailing: Consumer<AppThemeSettings>(
                  builder: (context, themeSettings, _) => Switch(
                    value: themeSettings.useBlackWiiTheme,
                    onChanged: themeSettings.setUseBlackWiiTheme,
                  ),
                ),
              ),
              ListTile(
                title: const Text('Show tutorial again'),
                leading: const Icon(Icons.school_outlined),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => TutorialScreen(
                        onComplete: (context) => Navigator.of(context).pop(),
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                title: const Text('Feedback'),
                subtitle: const Text('Report a bug or suggest an improvement'),
                leading: const Icon(Icons.feedback_outlined),
                onTap: () async {
                  if (await canLaunchUrl(_repoIssuesUri)) {
                    await launchUrl(
                      _repoIssuesUri,
                      mode: LaunchMode.externalApplication,
                    );
                  }
                },
              ),
              ListTile(
                title: const Text("Device"),
                trailing: DropdownButton<String>(
                  hint: const Text("Select device"),
                  value: deviceSettings.deviceName,
                  onChanged: (String? name) {
                    if (name != null) deviceSettings.setDeviceByName(name);
                  },
                  items: DeviceSettings.available.map((String deviceName) {
                    return DropdownMenuItem<String>(
                      value: deviceName,
                      child: Text(deviceName),
                    );
                  }).toList(),
                ),
              ),
              ListTile(
                title: const Text('Slot'),
                trailing: DropdownButton<int>(
                  hint: const Text("Select slot"),
                  value: deviceSettings.slot,
                  onChanged: (int? slot) {
                    if (slot != null) deviceSettings.setSlot(slot);
                  },
                  items: [0, 1, 2, 3].map((slot) {
                    return DropdownMenuItem<int>(
                      value: slot,
                      child: Text("$slot"),
                    );
                  }).toList(),
                ),
              ),
              ListTile(
                title: const Text('Device Orientation'),
                trailing: DropdownButton<DeviceOrientation>(
                  hint: const Text("Select orientation"),
                  value: deviceSettings.orientation,
                  onChanged: (DeviceOrientation? orientation) {
                    if (orientation != null) {
                      deviceSettings.setDeviceOrientation(orientation);
                    }
                  },
                  items: DeviceOrientation.values.map((orientation) {
                    return DropdownMenuItem<DeviceOrientation>(
                      value: orientation,
                      child: Text(orientation.toString().split(".")[1]),
                    );
                  }).toList(),
                ),
              ),
              ListTile(
                title: const Text('Acc Enabled'),
                trailing: Checkbox(
                  value: accSettings.enabled,
                  onChanged: (bool? value) =>
                      accSettings.setAccEnabled(value ?? true),
                ),
              ),
              ListTile(
                title: const Text('Invert Acc X'),
                trailing: Checkbox(
                  value: accSettings.invertAccX,
                  onChanged: (bool? value) =>
                      accSettings.setInvertAccX(value ?? false),
                ),
              ),
              ListTile(
                title: const Text('Invert Acc Y'),
                trailing: Checkbox(
                  value: accSettings.invertAccY,
                  onChanged: (bool? value) =>
                      accSettings.setInvertAccY(value ?? false),
                ),
              ),
              ListTile(
                title: const Text('Invert Acc Z'),
                trailing: Checkbox(
                  value: accSettings.invertAccZ,
                  onChanged: (bool? value) =>
                      accSettings.setInvertAccZ(value ?? false),
                ),
              ),
              ListTile(
                title: const Text('Invert Gyro X'),
                trailing: Checkbox(
                  value: gyroSettings.invertGyroX,
                  onChanged: (bool? value) =>
                      gyroSettings.setInvertGyroX(value ?? false),
                ),
              ),
              ListTile(
                title: const Text('Invert Gyro Y'),
                trailing: Checkbox(
                  value: gyroSettings.invertGyroY,
                  onChanged: (bool? value) =>
                      gyroSettings.setInvertGyroY(value ?? false),
                ),
              ),
              ListTile(
                title: const Text('Invert Gyro Z'),
                trailing: Checkbox(
                  value: gyroSettings.invertGyroZ,
                  onChanged: (bool? value) =>
                      gyroSettings.setInvertGyroZ(value ?? false),
                ),
              ),
              ListTile(
                title: const Text('Gyroscope Sensitivity'),
                subtitle: Slider(
                  value: gyroSettings.sensitivity,
                  min: 0,
                  max: 2,
                  divisions: 200,
                  label: gyroSettings.sensitivity.toStringAsFixed(2),
                  onChanged: (double value) {
                    gyroSettings.setGyroSensitivity(value);
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 10.0,
                  horizontal: 10.0,
                ),
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18.0),
                    ),
                    padding: const EdgeInsets.symmetric(
                      vertical: 15.0,
                      horizontal: 10.0,
                    ),
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  ),
                  onPressed: () => clearCachedSettings(
                    accSettings,
                    gyroSettings,
                    deviceSettings,
                    presetsStore,
                    context.read<InputDebugState>(),
                  ),
                  child: const Text('Reset to default'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<bool> clearCachedSettings(
    AccSettings accSettings,
    GyroSettings gyroSettings,
    DeviceSettings deviceSettings,
    LayoutPresetsStore presetsStore,
    InputDebugState inputDebugState,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    final cleared = await preferences.clear();
    await preferences.setBool('tutorial_completed', true);
    accSettings.clear();
    gyroSettings.clear();
    deviceSettings.clear();
    presetsStore.resetAll();
    inputDebugState.clear();
    return cleared;
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}
