import 'package:flutter/foundation.dart';

class ServerStatusEvent {
  final List<String> connectedClients;

  const ServerStatusEvent(this.connectedClients);
}

class ServerStatusNotifier extends ChangeNotifier {
  List<String> _connectedClients = const [];

  List<String> get connectedClients => _connectedClients;
  bool get isConnected => _connectedClients.isNotEmpty;

  void updateClients(List<String> clients) {
    final next = List<String>.unmodifiable(clients);
    if (listEquals(_connectedClients, next)) {
      return;
    }
    _connectedClients = next;
    notifyListeners();
  }
}
