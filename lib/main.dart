import 'dart:isolate';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiimote_dsu/devices/accel_telemetry.dart';
import 'package:wiimote_dsu/devices/device.dart';
import 'package:wiimote_dsu/models/acc_settings.dart';
import 'package:wiimote_dsu/models/app_theme_settings.dart';
import 'package:wiimote_dsu/models/device_settings.dart';
import 'package:wiimote_dsu/models/gyro_settings.dart';
import 'package:wiimote_dsu/models/input_debug_state.dart';
import 'package:wiimote_dsu/models/layout_presets_store.dart';
import 'package:wiimote_dsu/server/events/server_status_event.dart';
import 'package:wiimote_dsu/server/server_isolate.dart';
import 'package:wiimote_dsu/ui/layouts/custom_canvas_layout.dart';
import 'package:wiimote_dsu/ui/screens/device_screen.dart';
import 'package:wiimote_dsu/ui/screens/settings_screen.dart';
import 'package:wiimote_dsu/ui/screens/tutorial_screen.dart';
import 'package:wiimote_dsu/ui/theme/app_themes.dart';
import 'package:wiimote_dsu/ui/widgets/input_debug_popup.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

const String _kTutorialCompletedKey = 'tutorial_completed';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  final gyroSettings = GyroSettings.getSettings(prefs);
  final accSettings = AccSettings.getSettings(prefs);
  final deviceSettings = DeviceSettings.getSettings(prefs);
  final appThemeSettings = AppThemeSettings.getSettings(prefs);
  final layoutPresetsStore = LayoutPresetsStore.load(prefs);
  final inputDebugState = InputDebugState.getSettings(prefs);

  await SystemChrome.setPreferredOrientations(
    deviceSettings.getPreferredOrientations(
      customCanvasOrientation: layoutPresetsStore.activePreset.orientation,
    ),
  );

  final serverHandle = await ServerIsolate.init();

  final dsuDevice = Device(
    gyroSettings,
    accSettings,
    deviceSettings,
    serverHandle.sendPort,
    inputDebugState: inputDebugState,
  );
  serverHandle.sendPort.send(dsuDevice.toRegisterEvent());
  dsuDevice.start();

  WakelockPlus.enable();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<GyroSettings>.value(value: gyroSettings),
        ChangeNotifierProvider<AccSettings>.value(value: accSettings),
        ChangeNotifierProvider<DeviceSettings>.value(value: deviceSettings),
        ChangeNotifierProvider<AppThemeSettings>.value(value: appThemeSettings),
        ChangeNotifierProvider<LayoutPresetsStore>.value(
          value: layoutPresetsStore,
        ),
        ChangeNotifierProvider<InputDebugState>.value(value: inputDebugState),
        ChangeNotifierProvider<ServerStatusNotifier>.value(
          value: serverHandle.statusNotifier,
        ),
        Provider<Device>.value(value: dsuDevice),
        ChangeNotifierProvider<AccelTelemetry>.value(value: dsuDevice.telemetry),
        Provider<SendPort>.value(value: serverHandle.sendPort),
      ],
      child: WiiMoteDSUApp(prefs),
    ),
  );
}

class WiiMoteDSUApp extends StatelessWidget {
  final SharedPreferences preferences;

  WiiMoteDSUApp(this.preferences);

  @override
  Widget build(BuildContext context) {
    return Consumer<AppThemeSettings>(
      builder: (context, themeSettings, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'WiiMoteDSU',
          theme: AppThemes.lightTheme,
          darkTheme: themeSettings.useBlackWiiTheme
              ? AppThemes.blackWiiTheme
              : AppThemes.darkTheme,
          themeMode: themeSettings.themeMode,
          home: _TutorialGate(title: 'WiiMoteDSU', preferences: preferences),
        );
      },
    );
  }
}

class _TutorialGate extends StatefulWidget {
  final SharedPreferences preferences;
  final String title;

  const _TutorialGate({required this.preferences, required this.title});

  @override
  State<_TutorialGate> createState() => _TutorialGateState();
}

class _TutorialGateState extends State<_TutorialGate> {
  bool _showTutorial = false;

  @override
  void initState() {
    super.initState();
    final completed = widget.preferences.getBool(_kTutorialCompletedKey);
    _showTutorial = completed != true;
  }

  void _openHome(BuildContext context) {
    widget.preferences.setBool(_kTutorialCompletedKey, true);
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) =>
            MyHomePage(title: widget.title, preferences: widget.preferences),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_showTutorial) {
      return TutorialScreen(onComplete: _openHome);
    }
    return MyHomePage(title: widget.title, preferences: widget.preferences);
  }
}

class MyHomePage extends StatefulWidget {
  MyHomePage({Key? key, required this.title, required this.preferences})
      : super(key: key);

  final String title;
  final SharedPreferences preferences;

  @override
  _MyHomePageState createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final deviceSettings = context.watch<DeviceSettings>();
    final isCustomCanvas =
        deviceSettings.deviceName == CustomCanvasLayout.name;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Stack(
          children: <Widget>[
            DeviceScreen(onOpenSettings: () => _openSettings(context)),
            if (!isCustomCanvas) ...[
              Positioned(
                top: 42.0,
                left: 2.0,
                child: IconButton(
                  icon: const Icon(Icons.settings),
                  onPressed: () => _openSettings(context),
                ),
              ),
              Positioned(
                top: 42.0,
                right: 2.0,
                child: Consumer<DeviceSettings>(
                  builder: (context, settings, child) {
                    return IconButton(
                      icon: Text(
                        "${settings.slot}",
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16.0,
                        ),
                      ),
                      onPressed: null,
                    );
                  },
                ),
              ),
            ],
            const InputDebugPopup(),
          ],
        ),
      ),
    );
  }

  void _openSettings(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (BuildContext context) {
          return SettingsScreen();
        },
      ),
    );
  }
}
