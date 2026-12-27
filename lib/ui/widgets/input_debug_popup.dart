import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:wiimote_dsu/models/input_debug_state.dart';

class InputDebugPopup extends StatelessWidget {
  const InputDebugPopup({super.key});

  @override
  Widget build(BuildContext context) {
    final debugState = context.watch<InputDebugState>();
    if (!debugState.enabled) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final keys = debugState.formattedActiveKeys;
    final isSpinning = debugState.isSpinning;
    final hasInput = isSpinning || keys.isNotEmpty;

    final Color borderColor = isSpinning
        ? const Color(0xFFF5A623)
        : (keys.isNotEmpty
            ? accent
            : (isDark ? Colors.white24 : Colors.black26));
    final Color bgColor = isDark
        ? const Color(0xD8141418)
        : const Color(0xE8F6F7FA);
    final Color fgColor = isDark ? Colors.white : Colors.black87;
    final Color mutedColor = isDark ? Colors.white60 : Colors.black54;

    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10, left: 12, right: 12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: borderColor,
                    width: isSpinning ? 1.8 : 1.2,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bug_report,
                          size: 13,
                          color: isSpinning ? const Color(0xFFF5A623) : accent,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'INPUT DEBUG',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                            color: fgColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white12 : Colors.black12,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${debugState.lastAccelMagnitudeG.toStringAsFixed(2)}g',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: fgColor,
                            ),
                          ),
                        ),
                        if (debugState.isOneTwoCombo) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: accent, width: 0.8),
                            ),
                            child: Text(
                              '1+2 COMBO',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: isDark ? Colors.white : accent,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    if (!hasInput)
                      Text(
                        '입력 대기 중...',
                        style: TextStyle(fontSize: 11, color: mutedColor),
                      )
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (isSpinning)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF5A623)
                                    .withValues(alpha: 0.28),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: const Color(0xFFF5A623),
                                  width: 1.0,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.vibration,
                                    size: 12,
                                    color: isDark
                                        ? const Color(0xFFFFD580)
                                        : const Color(0xFFB45309),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'SPIN (${debugState.spinSource == 'VIRTUAL' ? '가상' : '흔들기'} ${debugState.lastSpinPeakG.toStringAsFixed(1)}g)',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? const Color(0xFFFFE4A3)
                                          : const Color(0xFF92400E),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          for (final label in keys)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: accent, width: 0.9),
                              ),
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : accent,
                                ),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
