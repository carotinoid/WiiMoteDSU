enum ServerLifecycleAction { pause, resume, rebind }

class ServerLifecycleEvent {
  final ServerLifecycleAction action;

  const ServerLifecycleEvent(this.action);
}
