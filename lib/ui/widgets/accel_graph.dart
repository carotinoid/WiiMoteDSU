import 'package:flutter/material.dart';
import 'package:wiimote_dsu/devices/accel_telemetry.dart';

class AccelGraphWidget extends StatelessWidget {
  final AccelTelemetry telemetry;
  final VoidCallback? onTestShake;
  final VoidCallback? onClose;
  final bool compact;

  const AccelGraphWidget({
    super.key,
    required this.telemetry,
    this.onTestShake,
    this.onClose,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: telemetry,
      builder: (context, _) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final bgColor = isDark
            ? const Color(0xD81C1C1E)
            : const Color(0xE8F7F7F9);
        final borderColor = telemetry.isVirtualShakeActive
            ? const Color(0xFFF5A623)
            : (isDark ? Colors.white24 : Colors.black12);
        final peakHighlight =
            telemetry.peakG >= 2.5 || telemetry.isVirtualShakeActive;

        if (compact) {
          return Container(
            width: 220,
            height: 76,
            padding: const EdgeInsets.fromLTRB(8, 4, 4, 6),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: 1.2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Accel (g)',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: peakHighlight
                            ? const Color(0xFFF5A623).withValues(alpha: 0.25)
                            : (isDark ? Colors.white12 : Colors.black12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Peak ${telemetry.peakG.toStringAsFixed(2)}g',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: peakHighlight
                              ? const Color(0xFFFFB74D)
                              : (isDark ? Colors.white : Colors.black87),
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (onClose != null)
                      GestureDetector(
                        onTap: onClose,
                        child: Icon(
                          Icons.close,
                          size: 14,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Expanded(
                  child: CustomPaint(
                    painter: _AccelGraphPainter(
                      samples: telemetry.samples,
                      isDark: isDark,
                      compact: true,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 1.2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _LegendDot(color: Color(0xFFFF5F56), label: 'X'),
                      const SizedBox(width: 8),
                      const _LegendDot(color: Color(0xFF34C759), label: 'Y'),
                      const SizedBox(width: 8),
                      const _LegendDot(color: Color(0xFF3186FF), label: 'Z'),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: peakHighlight
                              ? const Color(0xFFF5A623).withValues(alpha: 0.22)
                              : (isDark ? Colors.white12 : Colors.black12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Peak: ${telemetry.peakG.toStringAsFixed(2)} g',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: peakHighlight
                                ? const Color(0xFFD97706)
                                : (isDark ? Colors.white : Colors.black87),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (onTestShake != null)
                    FilledButton.tonalIcon(
                      onPressed: onTestShake,
                      icon: const Icon(Icons.vibration, size: 16),
                      label: const Text('Test Shake (±3g)'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 110,
                child: CustomPaint(
                  painter: _AccelGraphPainter(
                    samples: telemetry.samples,
                    isDark: isDark,
                    compact: false,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _AccelGraphPainter extends CustomPainter {
  static const double maxAbsG = 4.5;

  final List<AccelSample> samples;
  final bool isDark;
  final bool compact;

  _AccelGraphPainter({
    required this.samples,
    required this.isDark,
    required this.compact,
  });

  double _gToY(double g, double height) {
    final clamped = g.clamp(-maxAbsG, maxAbsG);
    return height * (0.5 - clamped / (2.0 * maxAbsG));
  }

  void _drawDashedLine(
    Canvas canvas,
    double y,
    double width,
    Paint paint,
  ) {
    const dash = 4.0;
    const gap = 4.0;
    double x = 0.0;
    while (x < width) {
      canvas.drawLine(
        Offset(x, y),
        Offset((x + dash).clamp(0.0, width), y),
        paint,
      );
      x += dash + gap;
    }
  }

  void _drawSeries(
    Canvas canvas,
    Size size,
    double Function(AccelSample s) selector,
    Color color,
  ) {
    if (samples.length < 2) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = compact ? 1.4 : 1.8
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final path = Path();
    final denom = (AccelTelemetry.maxSamples - 1).toDouble();
    final startOffset = AccelTelemetry.maxSamples - samples.length;

    for (int i = 0; i < samples.length; i++) {
      final px = ((startOffset + i) / denom) * size.width;
      final py = _gToY(selector(samples[i]), size.height);
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final zeroPaint = Paint()
      ..color = isDark ? Colors.white24 : Colors.black26
      ..strokeWidth = 0.8;
    final oneGPaint = Paint()
      ..color = isDark ? Colors.white12 : Colors.black12
      ..strokeWidth = 0.6;
    final threshPaint = Paint()
      ..color = const Color(0xFFF5A623).withValues(alpha: 0.65)
      ..strokeWidth = 0.9;

    final zeroY = _gToY(0.0, size.height);
    canvas.drawLine(Offset(0, zeroY), Offset(size.width, zeroY), zeroPaint);
    canvas.drawLine(
      Offset(0, _gToY(1.0, size.height)),
      Offset(size.width, _gToY(1.0, size.height)),
      oneGPaint,
    );
    canvas.drawLine(
      Offset(0, _gToY(-1.0, size.height)),
      Offset(size.width, _gToY(-1.0, size.height)),
      oneGPaint,
    );

    _drawDashedLine(canvas, _gToY(3.0, size.height), size.width, threshPaint);
    _drawDashedLine(canvas, _gToY(-3.0, size.height), size.width, threshPaint);

    if (!compact) {
      final labelColor = isDark ? Colors.white54 : Colors.black45;
      for (final g in const [3.0, 0.0, -3.0]) {
        final tp = TextPainter(
          text: TextSpan(
            text: g == 0 ? '0g' : '${g > 0 ? '+' : ''}${g.toInt()}g',
            style: TextStyle(fontSize: 9, color: labelColor),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(2, (_gToY(g, size.height) - tp.height - 1).clamp(0, size.height - tp.height)));
      }
    }

    _drawSeries(canvas, size, (s) => s.x, const Color(0xFFFF5F56));
    _drawSeries(canvas, size, (s) => s.y, const Color(0xFF34C759));
    _drawSeries(canvas, size, (s) => s.z, const Color(0xFF3186FF));
  }

  @override
  bool shouldRepaint(covariant _AccelGraphPainter oldDelegate) => true;
}
