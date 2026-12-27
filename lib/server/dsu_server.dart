import 'dart:async';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:wiimote_dsu/server/dsu_device_state.dart';
import 'package:wiimote_dsu/server/events/change_slot_event.dart';

import 'message.dart';

class _DsuClient {
  final InternetAddress address;
  final int port;
  DateTime lastSeen;

  _DsuClient(this.address, this.port, this.lastSeen);

  String get key => '${address.address}:$port';
}

class DSUServer {
  static const ListEquality<int> _listEq = ListEquality<int>();

  final int timeOut; // seconds
  final int portNum;
  final void Function(List<String> clients)? onClientsChanged;

  int counter = 0;
  final Map<String, _DsuClient> _clients = {};
  List<String> _lastReportedClients = const [];
  final List<DsuDeviceState?> slots = [null, null, null, null];

  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _socketSub;
  Timer? _reportTimer;
  Timer? _rebindTimer;
  bool _paused = false;
  bool _binding = false;

  DSUServer({
    this.portNum = 26760,
    this.timeOut = 20,
    this.onClientsChanged,
  });

  bool get isSocketBound => _socket != null;
  int? get boundPort => _socket?.port;
  List<String> get connectedClientKeys => _clients.keys.toList()..sort();

  Future<void> init() async {
    _paused = false;
    printSlots();
    await bindSocket();
    _startReportTimer();
  }

  Future<void> bindSocket() async {
    if (_paused || _binding) {
      return;
    }
    _binding = true;
    _rebindTimer?.cancel();
    _rebindTimer = null;

    try {
      _closeSocketOnly();

      RawDatagramSocket sock;
      final tryReusePort =
          Platform.isLinux || Platform.isAndroid || Platform.isMacOS || Platform.isIOS;
      try {
        sock = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          portNum,
          reuseAddress: true,
          reusePort: tryReusePort,
        );
      } on SocketException {
        sock = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          portNum,
          reuseAddress: true,
          reusePort: false,
        );
      }

      if (_paused) {
        sock.close();
        return;
      }

      _socket = sock;
      debugPrint(
        "[udp] Listening on ${sock.address.address}:${sock.port}",
      );

      _socketSub = sock.listen(
        (RawSocketEvent event) {
          if (event == RawSocketEvent.read) {
            while (_socket != null) {
              Datagram? datagram;
              try {
                datagram = _socket?.receive();
              } catch (_) {
                _handleSocketBroken();
                return;
              }
              if (datagram == null) {
                break;
              }
              incoming(datagram);
            }
          } else if (event == RawSocketEvent.closed ||
              event == RawSocketEvent.readClosed) {
            _handleSocketBroken();
          }
        },
        onError: (Object error) {
          debugPrint("[udp] Socket error: $error");
          _handleSocketBroken();
        },
        onDone: () {
          if (!_paused) {
            debugPrint("[udp] Socket stream closed unexpectedly");
            _handleSocketBroken();
          }
        },
        cancelOnError: false,
      );
    } catch (error) {
      debugPrint("[udp] Failed to bind port $portNum: $error");
      _scheduleRebind();
    } finally {
      _binding = false;
    }
  }

  void _handleSocketBroken() {
    if (_paused) {
      return;
    }
    _closeSocketOnly();
    _scheduleRebind();
  }

  void _scheduleRebind() {
    if (_paused || _rebindTimer != null) {
      return;
    }
    _rebindTimer = Timer(const Duration(milliseconds: 500), () {
      _rebindTimer = null;
      if (!_paused) {
        bindSocket();
      }
    });
  }

  void _closeSocketOnly() {
    _socketSub?.cancel();
    _socketSub = null;
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
  }

  void _startReportTimer() {
    _reportTimer?.cancel();
    if (_paused) {
      return;
    }
    _reportTimer = Timer.periodic(const Duration(milliseconds: 5), (_) {
      if (_paused || _socket == null) {
        return;
      }
      _pruneExpiredClients();
      if (_clients.isEmpty) {
        return;
      }
      for (final device in slots) {
        if (device != null) {
          report(device);
        }
      }
    });
  }

  /// Releases all pressed buttons, stops heartbeat, and closes the UDP socket
  /// cleanly when the app goes to background so Android never leaves a dead fd.
  void pause() {
    _paused = true;
    _rebindTimer?.cancel();
    _rebindTimer = null;
    _reportTimer?.cancel();
    _reportTimer = null;
    _releaseAllDeviceButtons();
    _closeSocketOnly();
    _clients.clear();
    _notifyClientsIfChanged();
    debugPrint("[udp] Server paused and socket closed");
  }

  Future<void> resume() async {
    _paused = false;
    await bindSocket();
    _startReportTimer();
    debugPrint("[udp] Server resumed");
  }

  Future<void> rebind() async {
    _paused = false;
    await bindSocket();
    _startReportTimer();
  }

  void close() {
    pause();
  }

  void _releaseAllDeviceButtons() {
    for (final device in slots) {
      if (device == null) continue;
      for (final key in DsuDeviceState.keyMap.keys) {
        if (key.startsWith('LEFT_ANALOG_') || key.startsWith('RIGHT_ANALOG_')) {
          continue;
        }
        device.setState(key, 0x00);
      }
    }
  }

  void incoming(Datagram datagram) {
    final Uint8List message = datagram.data;
    if (message.length < 20) {
      return;
    }

    final InternetAddress address = datagram.address;
    final int port = datagram.port;
    final Uint8List type = message.sublist(16, 20);

    if (_listEq.equals(type, Message.TYPE_VERSION)) {
      incomingVersionRequest(address, port);
    } else if (_listEq.equals(type, Message.TYPE_PORTS)) {
      incomingPortRequest(message, address, port);
    } else if (_listEq.equals(type, Message.TYPE_DATA)) {
      incomingDataRequest(message, address, port);
    } else {
      debugPrint("[udp] Unknown message type: $type");
    }
  }

  void incomingVersionRequest(InternetAddress address, int port) {
    final versionData = Uint8List.fromList([0xE9, 0x03]); // protocol 1001
    _sendPacket(Message().make(Message.TYPE_VERSION, versionData), address, port);
  }

  void incomingPortRequest(
    Uint8List message,
    InternetAddress address,
    int port,
  ) {
    if (message.length < 24) {
      return;
    }
    final int rawCount = message[20];
    final int requestsCount = rawCount.clamp(0, 4);

    for (var i = 0; i < requestsCount; i++) {
      final int slotIdx = message.length > 24 + i ? message[24 + i] : i;
      final Uint8List ports = sendPorts(slotIdx);
      _sendPacket(ports, address, port);
    }
  }

  void incomingDataRequest(
    Uint8List message,
    InternetAddress address,
    int port,
  ) {
    // Cemuhook DSU 0x100002 request layout:
    // [0..19] header + type, [20] flags (0=all, 1=slot, 2=MAC), [21] slot, [22..27] MAC.
    if (message.length < 22) {
      return;
    }
    final int flags = message[20];
    final int regId = message[21];

    final bool shouldRegister =
        flags == 0 || (flags == 1 && regId < 4) || flags == 2;
    if (shouldRegister) {
      final key = '${address.address}:$port';
      final isNew = !_clients.containsKey(key);
      _clients[key] = _DsuClient(address, port, DateTime.now());
      if (isNew) {
        debugPrint("[udp] Client connected: $key");
        _notifyClientsIfChanged();
      }
      for (final device in slots) {
        if (device != null) {
          report(device);
        }
      }
    }
  }

  void _pruneExpiredClients({DateTime? now}) {
    final cutoff = (now ?? DateTime.now()).subtract(Duration(seconds: timeOut));
    final before = _clients.length;
    _clients.removeWhere((_, client) => client.lastSeen.isBefore(cutoff));
    if (_clients.length != before) {
      _notifyClientsIfChanged();
    }
  }

  void _notifyClientsIfChanged() {
    final next = _clients.keys.toList()..sort();
    if (!listEquals(next, _lastReportedClients)) {
      _lastReportedClients = List<String>.unmodifiable(next);
      onClientsChanged?.call(_lastReportedClients);
    }
  }

  int absToButton(num value) {
    if (value > 0.75 * 255) {
      return 255;
    }
    return 0;
  }

  Uint8List sendPorts(int index) {
    if (index >= 0 && index < slots.length && slots[index] != null) {
      final DsuDeviceState device = slots[index]!;
      final Uint8List data = Uint8List.fromList([
        index, // pad id
        0x02, // state (connected)
        device.model, // model (generic)
        0x01, // Connection type USB
        device.mac[0], device.mac[1], device.mac[2], // Mac part 1
        device.mac[3], device.mac[4], device.mac[5], // Mac part 2
        0x05, // Battery (full)
        0x00, // ? (Needs to be a zero byte according to specs)
      ]);

      return Message().make(Message.TYPE_PORTS, data);
    } else {
      final Uint8List data = Uint8List.fromList([
        index, // pad id
        0x00, // state (disconnected)
        0x00, // model (not-applicable)
        0x00, // Connection type not-applicable
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, // Mac
        0x00, // Battery
        0x00, // ? (Needs to be a zero byte according to specs)
      ]);

      return Message().make(Message.TYPE_PORTS, data);
    }
  }

  /// Builds an exact 100-byte Cemuhook DSU 0x100002 data packet.
  Uint8List buildDataPacket(
    DsuDeviceState device,
    int slotIndex, {
    required int packetCounter,
  }) {
    final deviceState = device.getReport();

    int buttons1 = 0x00;
    buttons1 |= (deviceState["button_share"]! / 255).round();
    buttons1 |= (deviceState["button_l3"]! / 255).round() << 1;
    buttons1 |= (deviceState["button_r3"]! / 255).round() << 2;
    buttons1 |= (deviceState["button_options"]! / 255).round() << 3;
    buttons1 |= (deviceState["dpad_up"]! / 255).round() << 4;
    buttons1 |= (deviceState["dpad_right"]! / 255).round() << 5;
    buttons1 |= (deviceState["dpad_down"]! / 255).round() << 6;
    buttons1 |= (deviceState["dpad_left"]! / 255).round() << 7;

    int buttons2 = 0x00;
    buttons2 |= (deviceState["button_l2"]! / 255).round();
    buttons2 |= (deviceState["button_r2"]! / 255).round() << 1;
    buttons2 |= (deviceState["button_l1"]! / 255).round() << 2;
    buttons2 |= (deviceState["button_r1"]! / 255).round() << 3;
    buttons2 |= (deviceState["button_square"]! / 255).round() << 4;
    buttons2 |= (deviceState["button_cross"]! / 255).round() << 5;
    buttons2 |= (deviceState["button_circle"]! / 255).round() << 6;
    buttons2 |= (deviceState["button_triangle"]! / 255).round() << 7;

    final int motionTime = device.motionTimestampUs;

    final bdFloats = ByteData(24);
    bdFloats.setFloat32(0, device.accX, Endian.little);
    bdFloats.setFloat32(4, device.accY, Endian.little);
    bdFloats.setFloat32(8, device.accZ, Endian.little);
    bdFloats.setFloat32(12, device.motionX, Endian.little);
    bdFloats.setFloat32(16, device.motionY, Endian.little);
    bdFloats.setFloat32(20, device.motionZ, Endian.little);

    final Uint8List data = Uint8List.fromList([
      slotIndex,
      0x02,
      device.model,
      0x02,
      device.mac[0], device.mac[1], device.mac[2], // Mac part 1
      device.mac[3], device.mac[4], device.mac[5], // Mac part 2
      deviceState["battery"]!, // Battery always full for now
      0x01, // Is active (true)
      packetCounter & 0xFF,
      (packetCounter >> 8) & 0xFF,
      (packetCounter >> 16) & 0xFF,
      (packetCounter >> 24) & 0xFF,

      buttons1,
      buttons2,
      deviceState["button_ps"]! > 0 ? 1 : 0, // PS
      deviceState["touch_button"]! > 0 ? 1 : 0, // recenter

      deviceState["left_analog_x"]!, // position left x
      deviceState["left_analog_y"]!, // position left y
      deviceState["right_analog_x"]!, // position right x
      deviceState["right_analog_y"]!, // position right y

      absToButton(deviceState["dpad_left"]! * 127 + 128), // dpad left
      absToButton(deviceState["dpad_down"]! * 127 + 128), // dpad down
      absToButton(deviceState["dpad_right"]! * 127 + 128), // dpad right
      absToButton(deviceState["dpad_up"]! * 127 + 128), // dpad up

      absToButton(deviceState["button_square"]! * 127 + 128), // square
      absToButton(deviceState["button_cross"]! * 127 + 128), // cross
      absToButton(deviceState["button_circle"]! * 127 + 128), // circle
      absToButton(deviceState["button_triangle"]! * 127 + 128), // triangle

      absToButton(deviceState["button_r1"]! * 127 + 128), // r1
      absToButton(deviceState["button_l1"]! * 127 + 128), // l1

      absToButton(deviceState["button_r2"]! * 127 + 128), // r2
      absToButton(deviceState["button_l2"]! * 127 + 128), // l2

      0x00, // track pad first is active (false)
      0x00, // track pad first id

      0x00, 0x00, // track pad first x
      0x00, 0x00, // track pad first y

      0x00, // track pad second is active (false)
      0x00, // track pad second id

      0x00, 0x00, // track pad second x
      0x00, 0x00, // track pad second y

      motionTime & 0xFF,
      (motionTime >> 8) & 0xFF,
      (motionTime >> 16) & 0xFF,
      (motionTime >> 24) & 0xFF,
      (motionTime >> 32) & 0xFF,
      (motionTime >> 40) & 0xFF,
      (motionTime >> 48) & 0xFF,
      (motionTime >> 56) & 0xFF,

      ...bdFloats.buffer.asUint8List(),
    ]);

    return Message().make(Message.TYPE_DATA, data);
  }

  void _sendPacket(Uint8List packet, InternetAddress address, int port) {
    final sock = _socket;
    if (sock == null || _paused) {
      return;
    }
    try {
      sock.send(packet, address, port);
    } on SocketException catch (error) {
      debugPrint("[udp] Send SocketException: $error");
      _handleSocketBroken();
    } catch (_) {
      // Ignore transient non-socket errors.
    }
  }

  void report(DsuDeviceState device) {
    if (_paused || _socket == null || device.disconnected) {
      return;
    }

    _pruneExpiredClients();
    if (_clients.isEmpty) {
      return;
    }

    final int i = slots.indexOf(device);
    if (i == -1) {
      return;
    }

    final Uint8List packet = buildDataPacket(
      device,
      i,
      packetCounter: counter,
    );
    counter += 1;

    reportToClients(packet);
  }

  void reportClean(DsuDeviceState device) {
    if (_paused || _socket == null) {
      return;
    }
    final int index = slots.indexOf(device);
    if (index == -1) {
      return;
    }

    final Uint8List data = Uint8List.fromList([
      index,
      0x00, // state disconnected
      0x02, // model (generic)
      0x01, // connection type (usb)
      0x00, 0x00, 0x00, 0x00, 0x00, 0x00, // MAC
      0x00, // Battery (charged)
      0x00, // Zero byte from spec
    ]);

    reportToClients(Message().make(Message.TYPE_DATA, data));
  }

  void reportToClients(Uint8List message) {
    if (_paused || _socket == null) {
      return;
    }
    for (final client in _clients.values) {
      _sendPacket(message, client.address, client.port);
    }
  }

  void printSlots() {
    for (final device in slots) {
      if (device != null) {
        debugPrint("Slot: ${device.deviceName}");
      }
    }
  }

  void changeSlot(ChangeSlotEvent changeSlotEvent) {
    if (changeSlotEvent.oldSlot < 0 ||
        changeSlotEvent.oldSlot >= slots.length ||
        changeSlotEvent.newSlot < 0 ||
        changeSlotEvent.newSlot >= slots.length) {
      return;
    }
    if (changeSlotEvent.oldSlot == changeSlotEvent.newSlot) {
      return;
    }
    final swapDevice = slots[changeSlotEvent.oldSlot];
    if (swapDevice == null) {
      return;
    }
    swapDevice.slot = changeSlotEvent.newSlot;
    slots[changeSlotEvent.newSlot] = swapDevice;
    slots[changeSlotEvent.oldSlot] = null;
    debugPrint("Slot changed: $changeSlotEvent");
  }

  void registerDevice(DsuDeviceState device) {
    final currentIndex = slots.indexOf(device);
    if (currentIndex > -1) {
      slots[currentIndex] = null;
    }
    if (device.slot < 0 || device.slot >= slots.length) {
      return;
    }
    slots[device.slot] = device;
    debugPrint("Registered device: Slot[${device.slot}] ${device.deviceName}");
  }

  factory DSUServer.make({
    int portNum = 26760,
    void Function(List<String> clients)? onClientsChanged,
  }) {
    return DSUServer(portNum: portNum, onClientsChanged: onClientsChanged);
  }
}
