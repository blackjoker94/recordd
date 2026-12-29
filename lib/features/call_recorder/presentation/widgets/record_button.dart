import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Precision pro-audio hardware trigger button matching the Stitch redesign.
///
/// - **Idle**: matte obsidian 220px bezel with crimson center mic button.
/// - **Armed**: warm amber acoustic ripple arcs + breathing pulse ring.
/// - **Recording**: signal crimson ripple arcs + live 5-bar equalizer + stop square.
class RecordButton extends StatefulWidget {
  const RecordButton({
    super.key,
    required this.isArmed,
    required this.isRecording,
    required this.onPressed,
    required this.actionLabel,
    this.semanticsLabel,
    this.size = 220,
  });

  final bool isArmed;
  final bool isRecording;
  final VoidCallback onPressed;
  final String actionLabel;
  final String? semanticsLabel;
  final double size;

  @override
  State<RecordButton> createState() => _RecordButtonState();
}

class _RecordButtonState extends State<RecordButton>
    with TickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;

  late final AnimationController _eqCtrl;

  late final AnimationController _scaleCtrl;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _pulseAnim = CurvedAnimation(
      parent: _pulseCtrl,
      curve: Curves.easeInOut,
    );

    _eqCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _scaleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      value: 1.0,
    );
    _scaleAnim = Tween<double>(begin: 0.97, end: 1.0).animate(
      CurvedAnimation(parent: _scaleCtrl, curve: Curves.easeOut),
    );

    _syncAnimations();
  }

  @override
  void didUpdateWidget(covariant RecordButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isArmed != widget.isArmed ||
        oldWidget.isRecording != widget.isRecording) {
      _syncAnimations();
    }
  }

  void _syncAnimations() {
    if (widget.isArmed || widget.isRecording) {
      _pulseCtrl.repeat(reverse: true);
    } else {
      _pulseCtrl.stop();
      _pulseCtrl.reset();
    }

    if (widget.isRecording) {
      _eqCtrl.repeat();
    } else {
      _eqCtrl.stop();
      _eqCtrl.reset();
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _eqCtrl.dispose();
    _scaleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stageSize = widget.size + 60;
    final accentColor = widget.isRecording
        ? AppColors.signalCrimson
        : (widget.isArmed ? AppColors.warmAmber : AppColors.outline);

    final innerBorderColor = widget.isRecording
        ? AppColors.signalCrimson
        : (widget.isArmed
            ? AppColors.warmAmber.withValues(alpha: 0.8)
            : AppColors.outline);

    final labelColor = widget.isRecording
        ? AppColors.signalCrimson
        : (widget.isArmed ? AppColors.warmAmber : AppColors.textSecondary);

    return Semantics(
      button: true,
      label: widget.semanticsLabel ?? widget.actionLabel,
      child: SizedBox(
        width: stageSize,
        height: stageSize,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (widget.isArmed || widget.isRecording)
              IgnorePointer(
                child: CustomPaint(
                  size: Size.square(stageSize),
                  painter: _AcousticArcsPainter(
                    color: accentColor,
                    isRecording: widget.isRecording,
                  ),
                ),
              ),
            if (widget.isArmed || widget.isRecording)
              IgnorePointer(
                child: AnimatedBuilder(
                  animation: _pulseAnim,
                  builder: (context, _) {
                    final scale = 1.0 + 0.06 * _pulseAnim.value;
                    final opacity = 0.55 - 0.35 * _pulseAnim.value;
                    return Transform.scale(
                      scale: scale,
                      child: Container(
                        width: widget.size + 16,
                        height: widget.size + 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: accentColor.withValues(alpha: opacity),
                            width: 2,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            GestureDetector(
              onTapDown: (_) => _scaleCtrl.reverse(),
              onTapCancel: () => _scaleCtrl.forward(),
              onTapUp: (_) {
                _scaleCtrl.forward();
                widget.onPressed();
              },
              child: ScaleTransition(
                scale: _scaleAnim,
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.surface,
                    border: Border.all(color: AppColors.outline),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.canvas,
                      border: Border.all(
                        color: innerBorderColor,
                        width: widget.isArmed || widget.isRecording ? 2 : 1,
                      ),
                      boxShadow: widget.isRecording
                          ? [
                              BoxShadow(
                                color: AppColors.signalCrimson
                                    .withValues(alpha: 0.22),
                                blurRadius: 40,
                              ),
                            ]
                          : (widget.isArmed
                              ? [
                                  BoxShadow(
                                    color: AppColors.warmAmber
                                        .withValues(alpha: 0.14),
                                    blurRadius: 32,
                                  ),
                                ]
                              : null),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (widget.isRecording) ...[
                          _EqualizerBars(animation: _eqCtrl),
                          const SizedBox(height: 10),
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.primaryBtn,
                              border: Border.all(
                                color: AppColors.signalCrimson
                                    .withValues(alpha: 0.55),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.signalCrimson
                                      .withValues(alpha: 0.35),
                                  blurRadius: 24,
                                ),
                              ],
                            ),
                            child: Center(
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: AppColors.onPrimaryBtn,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                              ),
                            ),
                          ),
                        ] else if (widget.isArmed) ...[
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.warmAmberContainer,
                              border: Border.all(
                                color: AppColors.warmAmber
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            child: const Icon(
                              Icons.mic_rounded,
                              size: 30,
                              color: AppColors.warmAmber,
                            ),
                          ),
                        ] else ...[
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.primaryBtn,
                              border: Border.all(
                                color: AppColors.signalCrimson
                                    .withValues(alpha: 0.5),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.signalCrimson
                                      .withValues(alpha: 0.22),
                                  blurRadius: 24,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.mic_rounded,
                              size: 30,
                              color: AppColors.onPrimaryBtn,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Text(
                          widget.actionLabel,
                          style:
                              (Theme.of(context).textTheme.labelMedium ??
                                      const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ))
                                  .copyWith(
                            color: labelColor,
                            fontWeight: FontWeight.w600,
                            letterSpacing:
                                Directionality.of(context) == TextDirection.rtl
                                    ? 0.0
                                    : 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EqualizerBars extends StatelessWidget {
  const _EqualizerBars({required this.animation});

  final Animation<double> animation;

  static const List<double> _baseHeights = <double>[12, 20, 16, 20, 12];
  static const List<double> _phaseOffsets = <double>[0.0, 0.17, 0.33, 0.11, 0.28];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 20,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List<Widget>.generate(5, (i) {
              final wave = 0.5 +
                  0.5 *
                      math.sin(
                        (animation.value + _phaseOffsets[i]) * 2 * math.pi,
                      );
              final factor = 0.35 + 0.65 * wave;
              return Padding(
                padding: EdgeInsets.only(right: i == 4 ? 0 : 4),
                child: Container(
                  width: 4,
                  height: _baseHeights[i] * factor,
                  decoration: BoxDecoration(
                    color: i == 2
                        ? AppColors.signalCrimsonGlow
                        : AppColors.signalCrimson,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}

class _AcousticArcsPainter extends CustomPainter {
  const _AcousticArcsPainter({
    required this.color,
    required this.isRecording,
  });

  final Color color;
  final bool isRecording;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 280.0;
    final sy = size.height / 280.0;

    final innerOpacity = isRecording ? 0.55 : 0.45;
    final outerOpacity = isRecording ? 0.28 : 0.22;

    Paint p(double opacity) => Paint()
      ..color = color.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final leftInner = Path()
      ..moveTo(36 * sx, 92 * sy)
      ..cubicTo(23 * sx, 118 * sy, 23 * sx, 162 * sy, 36 * sx, 188 * sy);
    final leftOuter = Path()
      ..moveTo(22 * sx, 72 * sy)
      ..cubicTo(5 * sx, 112 * sy, 5 * sx, 168 * sy, 22 * sx, 208 * sy);

    final rightInner = Path()
      ..moveTo(244 * sx, 92 * sy)
      ..cubicTo(257 * sx, 118 * sy, 257 * sx, 162 * sy, 244 * sx, 188 * sy);
    final rightOuter = Path()
      ..moveTo(258 * sx, 72 * sy)
      ..cubicTo(275 * sx, 112 * sy, 275 * sx, 168 * sy, 258 * sx, 208 * sy);

    canvas.drawPath(leftInner, p(innerOpacity));
    canvas.drawPath(leftOuter, p(outerOpacity));
    canvas.drawPath(rightInner, p(innerOpacity));
    canvas.drawPath(rightOuter, p(outerOpacity));
  }

  @override
  bool shouldRepaint(covariant _AcousticArcsPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isRecording != isRecording;
}
