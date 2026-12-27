import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:wiimote_dsu/models/acc_settings.dart';
import 'package:wiimote_dsu/models/device_settings.dart';
import 'package:wiimote_dsu/models/layout_presets_store.dart';
import 'package:wiimote_dsu/ui/layouts/custom_canvas_layout.dart';

class DeviceScreen extends StatefulWidget {
  final VoidCallback? onOpenSettings;

  const DeviceScreen({super.key, this.onOpenSettings});

  @override
  State<DeviceScreen> createState() => _DeviceScreenState();
}

class _DeviceScreenState extends State<DeviceScreen> {
  DeviceOrientation? _lastPreferredOrientation;

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeRight,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    super.dispose();
  }

  void _syncOrientation(
    DeviceSettings deviceSettings,
    LayoutPresetsStore presetStore,
    AccSettings accSettings,
  ) {
    final presetOrientation = presetStore.activePreset.orientation;
    final preferred = deviceSettings.getPreferredOrientations(
      customCanvasOrientation: presetOrientation,
    );
    final targetOrientation = preferred.first;

    if (_lastPreferredOrientation != targetOrientation) {
      _lastPreferredOrientation = targetOrientation;
      SystemChrome.setPreferredOrientations(preferred);
    }

    if (deviceSettings.deviceName == CustomCanvasLayout.name &&
        accSettings.landscapeAxisAutoSync &&
        deviceSettings.orientation != targetOrientation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final current = context.read<DeviceSettings>();
        final activePresetOrientation =
            context.read<LayoutPresetsStore>().activePreset.orientation;
        if (current.deviceName == CustomCanvasLayout.name &&
            context.read<AccSettings>().landscapeAxisAutoSync &&
            current.orientation != activePresetOrientation) {
          current.setDeviceOrientation(activePresetOrientation);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final deviceSettings = context.watch<DeviceSettings>();
    final presetStore = context.watch<LayoutPresetsStore>();
    final accSettings = context.watch<AccSettings>();

    _syncOrientation(deviceSettings, presetStore, accSettings);

    return Center(
      child: deviceSettings.getButtonLayout(
        onOpenSettings: widget.onOpenSettings,
      ),
    );
  }
}
