import 'dart:async';
import 'dart:isolate';

import 'package:flutter/widgets.dart';
import 'package:wiimote_dsu/server/dsu_device_state.dart';
import 'package:wiimote_dsu/server/dsu_server.dart';
import 'package:wiimote_dsu/server/events/acc_event.dart';
import 'package:wiimote_dsu/server/events/button_event.dart';
import 'package:wiimote_dsu/server/events/change_slot_event.dart';
import 'package:wiimote_dsu/server/events/gyro_event.dart';
import 'package:wiimote_dsu/server/events/multi_button_event.dart';
import 'package:wiimote_dsu/server/events/register_device_event.dart';
import 'package:wiimote_dsu/server/events/server_lifecycle_event.dart';
import 'package:wiimote_dsu/server/events/server_status_event.dart';

class ServerIsolateHandle {
  final SendPort sendPort;
  final ServerStatusNotifier statusNotifier;

  const ServerIsolateHandle({
    required this.sendPort,
    required this.statusNotifier,
  });
}

class ServerIsolate {
  static Isolate? _activeIsolate;

  static Future<ServerIsolateHandle> init() async {
    // Kill any stale server isolate if Android recreates the Flutter engine
    // within the same OS process, preventing port 26760 conflicts.
    _activeIsolate?.kill(priority: Isolate.immediate);
    _activeIsolate = null;

    final completer = Completer<SendPort>();
    final statusNotifier = ServerStatusNotifier();
    final isolateToMainStream = ReceivePort();

    isolateToMainStream.listen((data) {
      if (data is SendPort) {
        if (!completer.isCompleted) {
          completer.complete(data);
        }
      } else if (data is ServerStatusEvent) {
        statusNotifier.updateClients(data.connectedClients);
      } else {
        debugPrint('[isolate->main] $data');
      }
    });

    _activeIsolate =
        await Isolate.spawn(_serverIsolate, [isolateToMainStream.sendPort]);
    final sendPort = await completer.future;
    return ServerIsolateHandle(
      sendPort: sendPort,
      statusNotifier: statusNotifier,
    );
  }

  static void _serverIsolate(List<dynamic> args) {
    final SendPort isolateToMainStream = args[0] as SendPort;
    final server = DSUServer.make(
      onClientsChanged: (clients) {
        isolateToMainStream.send(ServerStatusEvent(clients));
      },
    );

    unawaited(server.init());

    final mainToIsolateStream = ReceivePort();
    isolateToMainStream.send(mainToIsolateStream.sendPort);

    mainToIsolateStream.listen((data) {
      if (data is RegisterDeviceEvent) {
        server.registerDevice(
          DsuDeviceState(
            deviceName: data.deviceName,
            mac: List<int>.from(data.mac),
            model: data.model,
            slot: data.slot,
          ),
        );
      } else if (data is ServerLifecycleEvent) {
        switch (data.action) {
          case ServerLifecycleAction.pause:
            server.pause();
          case ServerLifecycleAction.resume:
            unawaited(server.resume());
          case ServerLifecycleAction.rebind:
            unawaited(server.rebind());
        }
      } else if (data is ChangeSlotEvent) {
        server.changeSlot(data);
      } else if (data is GyroEvent) {
        if (data.slot >= 0 && data.slot < server.slots.length) {
          server.slots[data.slot]?.setGyro(data);
        }
      } else if (data is AccEvent) {
        if (data.slot >= 0 && data.slot < server.slots.length) {
          final device = server.slots[data.slot];
          if (device != null) {
            device.setAcc(data);
            server.report(device);
          }
        }
      } else if (data is MultiButtonEvent) {
        if (data.slot >= 0 && data.slot < server.slots.length) {
          final device = server.slots[data.slot];
          if (device != null) {
            device.setStates(data.value);
            server.report(device);
          }
        }
      } else if (data is ButtonEvent) {
        if (data.slot >= 0 && data.slot < server.slots.length) {
          final device = server.slots[data.slot];
          if (device != null) {
            device.setState(data.btnType, data.value);
            server.report(device);
          }
        }
      } else {
        debugPrint('${DateTime.now().millisecondsSinceEpoch} [main->isolate] $data');
      }
    });
  }
}
