class AccEvent {
  final int slot;
  final double x;
  final double y;
  final double z;
  final int timestampUs;

  AccEvent(
    this.slot,
    this.x,
    this.y,
    this.z, {
    int? timestampUs,
  }) : timestampUs = timestampUs ?? DateTime.now().microsecondsSinceEpoch;
}
