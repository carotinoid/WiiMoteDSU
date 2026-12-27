import 'dart:io';

import 'package:network_info_plus/network_info_plus.dart';

class LocalNetworkAddress {
  final String interfaceName;
  final String address;
  final String kindLabel;

  const LocalNetworkAddress({
    required this.interfaceName,
    required this.address,
    required this.kindLabel,
  });

  int get sortPriority {
    if (kindLabel == 'USB Tethering') return 0;
    if (kindLabel == 'Wi-Fi') return 1;
    return 2;
  }
}

class NetworkAddressHelper {
  NetworkAddressHelper._();

  static String classifyInterface(String interfaceName, String address) {
    final lower = interfaceName.toLowerCase();
    if (lower.startsWith('rndis') ||
        lower.startsWith('usb') ||
        lower.startsWith('ncm') ||
        lower.startsWith('eth') ||
        address.startsWith('192.168.42.') ||
        address.startsWith('172.20.10.')) {
      return 'USB Tethering';
    }
    if (lower.startsWith('wlan') ||
        lower.startsWith('wi-fi') ||
        lower == 'en0') {
      return 'Wi-Fi';
    }
    return 'LAN ($interfaceName)';
  }

  static Future<List<LocalNetworkAddress>> getLocalAddresses() async {
    final results = <LocalNetworkAddress>[];
    final seenIps = <String>{};

    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        includeLinkLocal: false,
        type: InternetAddressType.IPv4,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (seenIps.contains(ip)) continue;
          seenIps.add(ip);
          results.add(
            LocalNetworkAddress(
              interfaceName: iface.name,
              address: ip,
              kindLabel: classifyInterface(iface.name, ip),
            ),
          );
        }
      }
    } catch (_) {
      // Fall back to network_info_plus below.
    }

    if (results.isEmpty) {
      try {
        final wifiIp = await NetworkInfo().getWifiIP();
        if (wifiIp != null && wifiIp.isNotEmpty) {
          results.add(
            LocalNetworkAddress(
              interfaceName: 'wifi',
              address: wifiIp,
              kindLabel: classifyInterface('wlan0', wifiIp),
            ),
          );
        }
      } catch (_) {
        // Return empty list rather than hanging forever.
      }
    }

    results.sort((a, b) {
      final p = a.sortPriority.compareTo(b.sortPriority);
      if (p != 0) return p;
      return a.address.compareTo(b.address);
    });
    return results;
  }
}
