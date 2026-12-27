import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiimote_dsu/devices/accel_telemetry.dart';
import 'package:wiimote_dsu/devices/device.dart';
import 'package:wiimote_dsu/main.dart';
import 'package:wiimote_dsu/models/acc_settings.dart';
import 'package:wiimote_dsu/models/app_theme_settings.dart';
import 'package:wiimote_dsu/models/device_settings.dart';
import 'package:wiimote_dsu/models/gyro_settings.dart';
import 'package:wiimote_dsu/models/input_debug_state.dart';
import 'package:wiimote_dsu/models/layout_presets_store.dart';
import 'package:wiimote_dsu/server/events/server_status_event.dart';
import 'package:wiimote_dsu/ui/screens/settings_screen.dart';
import 'package:wiimote_dsu/ui/theme/app_themes.dart';
import 'package:wiimote_dsu/ui/widgets/accel_graph.dart';

class _TestEnv {
  final SharedPreferences prefs;
  final GyroSettings gyroSettings;
  final AccSettings accSettings;
  final DeviceSettings deviceSettings;
  final AppThemeSettings appThemeSettings;
  final LayoutPresetsStore layoutPresetsStore;
  final InputDebugState inputDebugState;
  final ServerStatusNotifier serverStatusNotifier;
  final Device device;
  final ReceivePort receivePort;

  _TestEnv({
    required this.prefs,
    required this.gyroSettings,
    required this.accSettings,
    required this.deviceSettings,
    required this.appThemeSettings,
    required this.layoutPresetsStore,
    required this.inputDebugState,
    required this.serverStatusNotifier,
    required this.device,
    required this.receivePort,
  });

  static Future<_TestEnv> create({Map<String, Object> initialPrefs = const {}}) async {
    SharedPreferences.setMockInitialValues({
      'tutorial_completed': true,
      ...initialPrefs,
    });
    final prefs = await SharedPreferences.getInstance();
    final gyroSettings = GyroSettings.getSettings(prefs);
    final accSettings = AccSettings.getSettings(prefs);
    final deviceSettings = DeviceSettings.getSettings(prefs);
    final appThemeSettings = AppThemeSettings.getSettings(prefs);
    final layoutPresetsStore = LayoutPresetsStore.load(prefs);
    final inputDebugState = InputDebugState.getSettings(prefs);
    final serverStatusNotifier = ServerStatusNotifier();
    final receivePort = ReceivePort();
    final device = Device(
      gyroSettings,
      accSettings,
      deviceSettings,
      receivePort.sendPort,
      inputDebugState: inputDebugState,
    );

    return _TestEnv(
      prefs: prefs,
      gyroSettings: gyroSettings,
      accSettings: accSettings,
      deviceSettings: deviceSettings,
      appThemeSettings: appThemeSettings,
      layoutPresetsStore: layoutPresetsStore,
      inputDebugState: inputDebugState,
      serverStatusNotifier: serverStatusNotifier,
      device: device,
      receivePort: receivePort,
    );
  }

  Widget wrap(Widget child) {
    return MultiProvider(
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
          value: serverStatusNotifier,
        ),
        Provider<Device>.value(value: device),
        ChangeNotifierProvider<AccelTelemetry>.value(value: device.telemetry),
        Provider<SendPort>.value(value: receivePort.sendPort),
      ],
      child: child,
    );
  }

  void dispose() {
    device.dispose();
    inputDebugState.dispose();
    receivePort.close();
  }
}

void main() {
  testWidgets('CustomCanvasLayout renders HUD and toggles Edit Mode in landscape without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(840, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final env = await _TestEnv.create();
    addTearDown(env.dispose);

    await tester.pumpWidget(env.wrap(WiiMoteDSUApp(env.prefs)));
    await tester.pumpAndSettle();

    expect(find.widgetWithIcon(IconButton, Icons.settings), findsOneWidget);
    expect(find.widgetWithIcon(IconButton, Icons.tune), findsOneWidget);

    // Open Edit Mode and switch across all 3 tabs.
    await tester.tap(find.widgetWithIcon(IconButton, Icons.tune));
    await tester.pumpAndSettle();
    expect(find.text('편집 완료'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('1-2 튜닝'));
    await tester.pumpAndSettle();
    expect(find.text('1-2 간격'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('프리셋'));
    await tester.pumpAndSettle();
    expect(find.text('새 이름으로 저장'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Exit Edit Mode.
    await tester.tap(find.text('편집 완료'));
    await tester.pumpAndSettle();
    expect(find.widgetWithIcon(IconButton, Icons.settings), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CustomCanvasLayout Edit Mode renders in portrait without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final env = await _TestEnv.create();
    addTearDown(env.dispose);

    await tester.pumpWidget(env.wrap(WiiMoteDSUApp(env.prefs)));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithIcon(IconButton, Icons.tune));
    await tester.pumpAndSettle();
    expect(find.text('편집 완료'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SettingsScreen renders Motion & Shake graph, Debug toggle, and Network section',
      (WidgetTester tester) async {
    final env = await _TestEnv.create();
    addTearDown(env.dispose);

    await tester.pumpWidget(
      env.wrap(
        MaterialApp(
          theme: AppThemes.lightTheme,
          home: SettingsScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Motion & Shake (흔들기 안정화)'), findsOneWidget);
    expect(find.byType(AccelGraphWidget), findsOneWidget);
    expect(find.text('Sensor Sampling Rate'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -450));
    await tester.pump();

    expect(find.text('Debug (디버그)'), findsOneWidget);
    expect(find.text('입력 디버그 팝업 (Input & Spin Debug)'), findsOneWidget);
    expect(env.inputDebugState.enabled, isFalse);

    await tester.tap(find.text('입력 디버그 팝업 (Input & Spin Debug)'));
    await tester.pump();
    expect(env.inputDebugState.enabled, isTrue);

    expect(find.text('Network (Wi-Fi / USB 테더링)'), findsOneWidget);
    expect(find.text('Waiting for DSU client...'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('InputDebugPopup hides when disabled and displays active keys, 1+2 combo, and SPIN when enabled',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(840, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final env = await _TestEnv.create();
    addTearDown(env.dispose);

    await tester.pumpWidget(env.wrap(WiiMoteDSUApp(env.prefs)));
    await tester.pumpAndSettle();

    expect(find.text('INPUT DEBUG'), findsNothing);

    env.inputDebugState.setEnabled(true);
    await tester.pump();
    expect(find.text('INPUT DEBUG'), findsOneWidget);
    expect(find.text('입력 대기 중...'), findsOneWidget);

    env.inputDebugState.updateKeys({'D_UP': 0xFF, '1': 0xFF, '2': 0xFF});
    env.inputDebugState.recordAccelSample(3.2, 0.4, 0.0, virtualShake: true);
    await tester.pump();

    expect(find.text('↑'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('1+2 COMBO'), findsOneWidget);
    expect(find.textContaining('SPIN (가상'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Flush the spin hold timer cleanly before test teardown.
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('SPIN'), findsNothing);
  });

  testWidgets('Fresh launch opens controller directly without onboarding tutorial and uses DSU Controller title',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(840, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final gyroSettings = GyroSettings.getSettings(prefs);
    final accSettings = AccSettings.getSettings(prefs);
    final deviceSettings = DeviceSettings.getSettings(prefs);
    final appThemeSettings = AppThemeSettings.getSettings(prefs);
    final layoutPresetsStore = LayoutPresetsStore.load(prefs);
    final inputDebugState = InputDebugState.getSettings(prefs);
    final serverStatusNotifier = ServerStatusNotifier();
    final receivePort = ReceivePort();
    final device = Device(
      gyroSettings,
      accSettings,
      deviceSettings,
      receivePort.sendPort,
      inputDebugState: inputDebugState,
    );
    addTearDown(() {
      device.dispose();
      inputDebugState.dispose();
      receivePort.close();
    });

    await tester.pumpWidget(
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
            value: serverStatusNotifier,
          ),
          Provider<Device>.value(value: device),
          ChangeNotifierProvider<AccelTelemetry>.value(value: device.telemetry),
          Provider<SendPort>.value(value: receivePort.sendPort),
        ],
        child: WiiMoteDSUApp(prefs),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Skip'), findsNothing);
    expect(find.widgetWithIcon(IconButton, Icons.settings), findsOneWidget);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.title, 'DSU Controller');
  });
}
