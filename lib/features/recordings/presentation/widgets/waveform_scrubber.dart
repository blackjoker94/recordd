import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Deterministic bar-style acoustic waveform scrubber with a 2px white playhead.
/// Always renders LTR regardless of UI locale to match media timeline conventions.
class WaveformScrubber extends StatelessWidget {
  const WaveformScrubber({
    super.key,
    required this.seedId,
    required this.progress,
    required this.onSeekFraction,
    this.barCount = 24,
    this.height = 36,
  });

  final String seedId;
  final double progress;
  final ValueChanged<double> onSeekFraction;
  final int barCount;
  final double height;

  List<double> _generateAmplitudes() {
    var hash = 2166136261;
    for (var i = 0; i < seedId.length; i++) {
      hash ^= seedId.codeUnitAt(i);
      hash = (hash * 16777619) & 0x7FFFFFFF;
    }

    return List<double>.generate(barCount, (index) {
      hash = ((hash * 1103515245) + 12345 + index * 97) & 0x7FFFFFFF;
      final normalized = (hash % 1000) / 1000.0;
      return 0.30 + normalized * 0.65;
    });
  }

  void _handleSeek(Offset localPosition, double width) {
    if (width <= 0) return;
    final fraction = (localPosition.dx / width).clamp(0.0, 1.0);
    onSeekFraction(fraction);
  }

  @override
  Widget build(BuildContext context) {
    final clampedProgress = progress.clamp(0.0, 1.0);
    final amplitudes = _generateAmplitudes();

    return Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => _handleSeek(details.localPosition, width),
            onHorizontalDragUpdate: (details) =>
                _handleSeek(details.localPosition, width),
            child: Semantics(
              slider: true,
              value: '${(clampedProgress * 100).round()}%',
              child: SizedBox(
                height: height,
                width: double.infinity,
                child: CustomPaint(
                  painter: _WaveformPainter(
                    seedId: seedId,
                    amplitudes: amplitudes,
                    progress: clampedProgress,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({
    required this.seedId,
    required this.amplitudes,
    required this.progress,
  });

  final String seedId;
  final List<double> amplitudes;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (amplitudes.isEmpty) return;

    const barWidth = 4.0;
    final count = amplitudes.length;
    final totalBarsWidth = count * barWidth;
    final gap = count > 1 ? (size.width - totalBarsWidth) / (count - 1) : 0.0;
    final playheadX = (size.width * progress).clamp(1.0, size.width - 1.0);
    final centerY = size.height / 2;

    final playedPaint = Paint()..color = AppColors.signalCrimson;
    final unplayedPaint = Paint()..color = AppColors.outline;

    for (var i = 0; i < count; i++) {
      final x = i * (barWidth + gap);
      final barCenterX = x + barWidth / 2;
      final barHeight = (size.height * amplitudes[i]).clamp(8.0, size.height);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(barCenterX, centerY),
          width: barWidth,
          height: barHeight,
        ),
        const Radius.circular(999),
      );
      canvas.drawRRect(
        rect,
        barCenterX <= playheadX ? playedPaint : unplayedPaint,
      );
    }

    // Crisp 2px vertical white playhead indicator with restrained glow
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(playheadX, centerY),
          width: 4,
          height: size.height,
        ),
        const Radius.circular(999),
      ),
      Paint()
        ..color = AppColors.textPrimary.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(playheadX, centerY),
          width: 2,
          height: size.height,
        ),
        const Radius.circular(999),
      ),
      Paint()..color = AppColors.textPrimary,
    );
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) =>
      oldDelegate.seedId != seedId ||
      oldDelegate.progress != progress ||
      oldDelegate.amplitudes.length != amplitudes.length;
}
