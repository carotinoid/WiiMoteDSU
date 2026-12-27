import 'dart:typed_data';

import 'package:crclib/catalog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wiimote_dsu/devices/device.dart';
import 'package:wiimote_dsu/devices/sensor_mapper.dart';
import 'package:wiimote_dsu/server/dsu_device_state.dart';
import 'package:wiimote_dsu/server/dsu_server.dart';
import 'package:wiimote_dsu/server/events/acc_event.dart';
import 'package:wiimote_dsu/server/events/gyro_event.dart';

void main() {
  test('SensorMapper.mps2ToG converts 1g accurately', () {
    expect(SensorMapper.mps2ToG(9.80665), closeTo(1.0, 1e-6));
    expect(SensorMapper.mps2ToG(-9.80665), closeTo(-1.0, 1e-6));
  });

  test('SensorMapper.mapAccelerometer maps all 4 orientations and applies gain', () {
    const g = SensorMapper.gravityMetersPerSecSq;

    for (final orientation in DeviceOrientation.values) {
      final flat = SensorMapper.mapAccelerometer(
        0,
        0,
        g,
        orientation,
        invertX: true,
        invertY: true,
        invertZ: false,
        sensitivity: 1.0,
      );
      expect(flat.x, closeTo(0.0, 1e-6));
      expect(flat.y, closeTo(-1.0, 1e-6));
      expect(flat.z, closeTo(0.0, 1e-6));
    }

    // Landscape left swaps rawY -> X (negated) and rawX -> Z, with sensitivity gain.
    final left = SensorMapper.mapAccelerometer(
      g,
      2 * g,
      0,
      DeviceOrientation.landscapeLeft,
      invertX: false,
      invertY: false,
      invertZ: false,
      sensitivity: 1.5,
    );
    expect(left.x, closeTo(-3.0, 1e-6));
    expect(left.y, closeTo(0.0, 1e-6));
    expect(left.z, closeTo(1.5, 1e-6));

    // Landscape right swaps rawY -> X and rawX -> Z (negated).
    final right = SensorMapper.mapAccelerometer(
      g,
      2 * g,
      0,
      DeviceOrientation.landscapeRight,
      invertX: false,
      invertY: false,
      invertZ: false,
      sensitivity: 1.0,
    );
    expect(right.x, closeTo(2.0, 1e-6));
    expect(right.y, closeTo(0.0, 1e-6));
    expect(right.z, closeTo(-1.0, 1e-6));
  });

  test('DSUServer.buildDataPacket produces valid 100-byte Cemuhook 0x100002 packet', () {
    final server = DSUServer();
    final state = DsuDeviceState(
      deviceName: 'WiiMoteDSU',
      mac: const [0xFA, 0xCE, 0xB0, 0x0C, 0x00, 0x11],
      model: 0x01,
      slot: 0,
    );
    state.setStates({'1': 0xFF, '2': 0xFF});
    state.setAcc(AccEvent(0, 1.25, -2.5, 3.0, timestampUs: 123456789012345));
    state.setGyro(GyroEvent(0, 45.0, -90.0, 180.0));

    final packet = server.buildDataPacket(state, 0, packetCounter: 42);
    expect(packet.length, 100);

    // Header: "DSUS", version 1001, data length 84, type 0x100002.
    expect(String.fromCharCodes(packet.sublist(0, 4)), 'DSUS');
    final headerBd = ByteData.sublistView(packet);
    expect(headerBd.getUint16(4, Endian.little), 1001);
    expect(headerBd.getUint16(6, Endian.little), 84);
    expect(headerBd.getUint32(16, Endian.little), 0x00100002);

    // Verify CRC32 matches IEEE CRC32 over packet with bytes 8..11 zeroed.
    final storedCrc = headerBd.getUint32(8, Endian.little);
    final zeroed = Uint8List.fromList(packet)..setRange(8, 12, [0, 0, 0, 0]);
    final computedCrc = Crc32Xz().convert(zeroed).toBigInt().toInt() & 0xFFFFFFFF;
    expect(storedCrc, computedCrc);

    // Payload starts at offset 20.
    // buttons2 at payload[17] -> packet[37]: 1 (triangle bit 7) + 2 (circle bit 6) = 0xC0.
    expect(packet[37], 0xC0);

    // PS button at payload[18] -> packet[38]: 0 when unpressed, 1 when pressed.
    expect(packet[38], 0);
    state.setState('HOME', 0xFF);
    final packetHome = server.buildDataPacket(state, 0, packetCounter: 43);
    expect(packetHome[38], 1);

    // motionTimestampUs at payload[48..55] -> packet[68..75].
    expect(headerBd.getUint64(68, Endian.little), 123456789012345);

    // Little-endian float32 accel (76..87) and gyro (88..99).
    expect(headerBd.getFloat32(76, Endian.little), closeTo(1.25, 1e-5));
    expect(headerBd.getFloat32(80, Endian.little), closeTo(-2.5, 1e-5));
    expect(headerBd.getFloat32(84, Endian.little), closeTo(3.0, 1e-5));
    expect(headerBd.getFloat32(88, Endian.little), closeTo(45.0, 1e-4));
    expect(headerBd.getFloat32(92, Endian.little), closeTo(-90.0, 1e-4));
    expect(headerBd.getFloat32(96, Endian.little), closeTo(180.0, 1e-4));
  });

  test('motionTimestampUs updates only on AccEvent, never on GyroEvent or rebuilds', () {
    final server = DSUServer();
    final state = DsuDeviceState(
      deviceName: 'WiiMoteDSU',
      mac: const [0xFA, 0xCE, 0xB0, 0x0C, 0x00, 0x11],
      model: 0x01,
    );

    state.setAcc(AccEvent(0, 0.0, -1.0, 0.0, timestampUs: 1000001));
    final p1 = server.buildDataPacket(state, 0, packetCounter: 1);
    final p2 = server.buildDataPacket(state, 0, packetCounter: 2);
    expect(ByteData.sublistView(p1).getUint64(68, Endian.little), 1000001);
    expect(ByteData.sublistView(p2).getUint64(68, Endian.little), 1000001);

    state.setGyro(GyroEvent(0, 10, 20, 30));
    final p3 = server.buildDataPacket(state, 0, packetCounter: 3);
    expect(ByteData.sublistView(p3).getUint64(68, Endian.little), 1000001);

    state.setAcc(AccEvent(0, 2.5, -1.0, 0.5, timestampUs: 1005001));
    final p4 = server.buildDataPacket(state, 0, packetCounter: 4);
    expect(ByteData.sublistView(p4).getUint64(68, Endian.little), 1005001);
  });

  test('Device.computeVirtualShakeOffset generates +/-3g spikes and ends at zero', () {
    final s1 = Device.computeVirtualShakeOffset(
      elapsedMs: 10,
      durationMs: 150,
      peakG: 3.2,
    );
    expect(s1.x, greaterThanOrEqualTo(3.0));
    expect(s1.z, greaterThanOrEqualTo(3.0));

    final s2 = Device.computeVirtualShakeOffset(
      elapsedMs: 65,
      durationMs: 150,
      peakG: 3.2,
    );
    expect(s2.x, lessThanOrEqualTo(-3.0));
    expect(s2.z, lessThanOrEqualTo(-3.0));

    final s3 = Device.computeVirtualShakeOffset(
      elapsedMs: 120,
      durationMs: 150,
      peakG: 3.2,
    );
    expect(s3.x, greaterThan(0.0));

    final done = Device.computeVirtualShakeOffset(
      elapsedMs: 150,
      durationMs: 150,
      peakG: 3.2,
    );
    expect(done.x, 0.0);
    expect(done.y, 0.0);
    expect(done.z, 0.0);
  });
}
