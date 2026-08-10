import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A large animated record button.
///
/// - **Idle / stopped**: shows a white outer ring + red dot in the centre.
/// - **Armed**: pulses continuously to indicate the app is waiting for a call.
/// - **Recording**: turns full-red and shows a pulsing "live" ring.
class RecordButton extends StatefulWidget {
  const RecordButton({
    super.key,
    required this.isArmed,
    required this.isRecording,
    required this.onPressed,
    this.size = 200,
  });

  /// True when the user has armed the recorder and it is waiting for a call.
  final bool isArmed;

  /// True when a recording is actively in progress.
  final bool isRecording;

  /// Called when the button is tapped.
  final VoidCallback onPressed;

  /// Diameter of the button.
  final double size;

  @override
  State<RecordButton> createState() => _RecordButtonState();
}

class _RecordButtonState extends State<RecordButton>
    with TickerProviderStateMixin {
  // Pulse animation
  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;

  // Press‐feedback scale animation
  late final AnimationController _scaleCtrl;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _pulseAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeOut),
    );

    _scaleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      lowerBound: 0.0,
      upperBound: 1.0,
      value: 1.0,
    );
    _scaleAnim = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(parent: _scaleCtrl, curve: Curves.easeOut),
    );

    _syncPulse();
  }

  @override
  void didUpdateWidget(RecordButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isArmed != widget.isArmed ||
        oldWidget.isRecording != widget.isRecording) {
      _syncPulse();
    }
  }

  void _syncPulse() {
    if (widget.isArmed || widget.isRecording) {
      _pulseCtrl.repeat();
    } else {
      _pulseCtrl.stop();
      _pulseCtrl.reset();
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _scaleCtrl.dispose();
    super.dispose();
  }

  // ── Colours ───────────────────────────────────────────────────────────────

  Color get _ringColor {
    if (widget.isRecording) return const Color(0xFFFF1744);
    if (widget.isArmed) return const Color(0xFFFF6D00);
    return Colors.white;
  }

  Color get _dotColor {
    if (widget.isRecording) return Colors.white;
    return const Color(0xFFFF1744);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final double outerR = widget.size / 2;
    final double ringWidth = outerR * 0.09;
    final double innerR = outerR - ringWidth - outerR * 0.06;
    final double dotR = innerR * 0.44;

    return GestureDetector(
      onTapDown: (_) => _scaleCtrl.reverse(),
      onTapUp: (_) {
        _scaleCtrl.forward();
        widget.onPressed();
      },
      onTapCancel: () => _scaleCtrl.forward(),
      child: AnimatedBuilder(
        animation: Listenable.merge([_pulseAnim, _scaleAnim]),
        builder: (context, _) {
          return Transform.scale(
            scale: _scaleAnim.value,
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: CustomPaint(
                painter: _RecordButtonPainter(
                  pulseValue: _pulseAnim.value,
                  ringColor: _ringColor,
                  dotColor: _dotColor,
                  outerRadius: outerR,
                  ringWidth: ringWidth,
                  innerRadius: innerR,
                  dotRadius: dotR,
                  isArmed: widget.isArmed,
                  isRecording: widget.isRecording,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RecordButtonPainter extends CustomPainter {
  _RecordButtonPainter({
    required this.pulseValue,
    required this.ringColor,
    required this.dotColor,
    required this.outerRadius,
    required this.ringWidth,
    required this.innerRadius,
    required this.dotRadius,
    required this.isArmed,
    required this.isRecording,
  });

  final double pulseValue;
  final Color ringColor;
  final Color dotColor;
  final double outerRadius;
  final double ringWidth;
  final double innerRadius;
  final double dotRadius;
  final bool isArmed;
  final bool isRecording;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // 1. Pulsing halo (only when armed or recording)
    if (isArmed || isRecording) {
      final double maxHaloR = outerRadius * (isRecording ? 1.55 : 1.4);
      final double haloR =
          outerRadius + (maxHaloR - outerRadius) * pulseValue;
      final double haloOpacity = (1.0 - pulseValue).clamp(0.0, 1.0);

      canvas.drawCircle(
        center,
        haloR,
        Paint()
          ..color = ringColor.withValues(alpha: haloOpacity * 0.35)
          ..style = PaintingStyle.fill,
      );
    }

    // 2. Outer disc (dark background of the button)
    canvas.drawCircle(
      center,
      outerRadius,
      Paint()
        ..color = const Color(0xFF1A1A1A)
        ..style = PaintingStyle.fill,
    );

    // 3. Coloured ring
    canvas.drawCircle(
      center,
      outerRadius - ringWidth / 2,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringWidth,
    );

    // 4. Inner disc
    canvas.drawCircle(
      center,
      innerRadius,
      Paint()
        ..color = const Color(0xFF141414)
        ..style = PaintingStyle.fill,
    );

    // 5. Dot / REC indicator
    if (isRecording) {
      // Rounded square for "recording" — classic camera-style
      final double halfSide = dotRadius * 0.82;
      final rrect = RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: center,
            width: halfSide * 2,
            height: halfSide * 2),
        Radius.circular(halfSide * 0.3),
      );
      canvas.drawRRect(rrect, Paint()..color = dotColor);
    } else {
      // Circle dot when idle/armed
      canvas.drawCircle(center, dotRadius, Paint()..color = dotColor);
    }

    // 6. Tiny "REC" glow dot in top-right when recording
    if (isRecording) {
      final double glowOpacity = 0.55 + 0.45 * math.sin(pulseValue * math.pi);
      canvas.drawCircle(
        Offset(center.dx + outerRadius * 0.45, center.dy - outerRadius * 0.45),
        outerRadius * 0.07,
        Paint()..color = const Color(0xFFFF1744).withValues(alpha: glowOpacity),
      );
    }
  }

  @override
  bool shouldRepaint(_RecordButtonPainter old) =>
      old.pulseValue != pulseValue ||
      old.ringColor != ringColor ||
      old.dotColor != dotColor ||
      old.isArmed != isArmed ||
      old.isRecording != isRecording;
}
