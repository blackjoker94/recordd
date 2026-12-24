import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Paints the full-bleed obsidian launcher background with a subtle crimson
/// subsurface glow, matching the Stitch `AppIconShowcase.html` spec.
void paintRecorddLauncherBackground(Canvas canvas, Size size) {
  final rect = Offset.zero & size;
  final center = Offset(size.width * 0.5, size.height * 0.25);

  canvas.drawRect(
    rect,
    Paint()
      ..shader = ui.Gradient.radial(
        center,
        size.longestSide * 0.85,
        const <Color>[AppColors.iconBgTop, AppColors.iconBgBottom],
        const <double>[0.0, 1.0],
      ),
  );

  // Restrained crimson subsurface glow behind the microphone mark.
  final glowCenter = Offset(size.width * 0.5, size.height * 0.5);
  canvas.drawCircle(
    glowCenter,
    size.shortestSide * 0.34,
    Paint()
      ..shader = ui.Gradient.radial(
        glowCenter,
        size.shortestSide * 0.34,
        <Color>[
          AppColors.signalCrimson.withValues(alpha: 0.24),
          AppColors.signalCrimson.withValues(alpha: 0.0),
        ],
        const <double>[0.0, 1.0],
      ),
  );
}

/// Paints the pure-vector `recordd` logo mark (viewBox 64x64) matching the
/// Stitch `AppIconShowcase.html` SVG geometry.
void paintRecorddLogoMark(
  Canvas canvas,
  Size size, {
  bool monochrome = false,
  bool showCapsuleFill = true,
  bool showOuterArcs = true,
  double scale = 1.0,
}) {
  canvas.save();

  final fitScale = (size.shortestSide / 64.0) * scale;
  final dx = (size.width - 64.0 * fitScale) / 2.0;
  final dy = (size.height - 64.0 * fitScale) / 2.0;
  canvas.translate(dx, dy);
  canvas.scale(fitScale, fitScale);

  final Color baseColor = monochrome ? Colors.white : AppColors.signalCrimson;
  final Shader? strokeShader = monochrome
      ? null
      : ui.Gradient.linear(
          const Offset(32, 12),
          const Offset(32, 52),
          const <Color>[AppColors.signalCrimsonGlow, AppColors.signalCrimson],
        );

  Paint strokePaint(double width, {double opacity = 1.0}) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (monochrome) {
      p.color = baseColor.withValues(alpha: opacity);
    } else if (opacity < 1.0) {
      p.shader = strokeShader;
      p.color = Colors.white.withValues(alpha: opacity);
    } else {
      p.shader = strokeShader;
    }
    return p;
  }

  // Left inner soundwave arc
  final leftInner = Path()
    ..moveTo(18.5, 23)
    ..cubicTo(16.3, 25.8, 15.2, 28.9, 15.2, 32)
    ..cubicTo(15.2, 35.1, 16.3, 38.2, 18.5, 41);
  canvas.drawPath(leftInner, strokePaint(2.6));

  // Left middle soundwave arc
  final leftMid = Path()
    ..moveTo(13, 18.5)
    ..cubicTo(9.8, 22.4, 8.2, 27.1, 8.2, 32)
    ..cubicTo(8.2, 36.9, 9.8, 41.6, 13, 45.5);
  canvas.drawPath(leftMid, strokePaint(2.25, opacity: 0.72));

  // Right inner soundwave arc
  final rightInner = Path()
    ..moveTo(45.5, 23)
    ..cubicTo(47.7, 25.8, 48.8, 28.9, 48.8, 32)
    ..cubicTo(48.8, 35.1, 47.7, 38.2, 45.5, 41);
  canvas.drawPath(rightInner, strokePaint(2.6));

  // Right middle soundwave arc
  final rightMid = Path()
    ..moveTo(51, 18.5)
    ..cubicTo(54.2, 22.4, 55.8, 27.1, 55.8, 32)
    ..cubicTo(55.8, 36.9, 54.2, 41.6, 51, 45.5);
  canvas.drawPath(rightMid, strokePaint(2.25, opacity: 0.72));

  if (showOuterArcs) {
    final leftOuter = Path()
      ..moveTo(7.5, 14)
      ..cubicTo(3.5, 19.1, 1.5, 25.4, 1.5, 32)
      ..cubicTo(1.5, 38.6, 3.5, 44.9, 7.5, 50);
    canvas.drawPath(leftOuter, strokePaint(1.9, opacity: 0.42));

    final rightOuter = Path()
      ..moveTo(56.5, 14)
      ..cubicTo(60.5, 19.1, 62.5, 25.4, 62.5, 32)
      ..cubicTo(62.5, 38.6, 60.5, 44.9, 56.5, 50);
    canvas.drawPath(rightOuter, strokePaint(1.9, opacity: 0.42));
  }

  // Studio mic capsule
  final capsule = RRect.fromRectAndRadius(
    const Rect.fromLTWH(23.5, 13, 17, 27),
    const Radius.circular(8.5),
  );
  if (showCapsuleFill && !monochrome) {
    canvas.drawRRect(
      capsule,
      Paint()
        ..color = AppColors.iconBgTop.withValues(alpha: 0.78)
        ..style = PaintingStyle.fill,
    );
  }
  canvas.drawRRect(capsule, strokePaint(2.6));

  // Bold solid phone handset silhouette inside capsule
  canvas.save();
  canvas.translate(-0.5, 2.2);
  final handset = Path()
    ..moveTo(28.2, 20.6)
    ..cubicTo(27.5, 21.3, 27.4, 22.4, 27.9, 23.4)
    ..cubicTo(29.1, 25.8, 31.2, 27.9, 33.6, 29.1)
    ..cubicTo(34.6, 29.6, 35.7, 29.5, 36.4, 28.8)
    ..lineTo(37.3, 27.9)
    ..cubicTo(37.8, 27.4, 37.7, 26.6, 37.1, 26.1)
    ..lineTo(35.4, 24.9)
    ..cubicTo(34.9, 24.5, 34.2, 24.6, 33.8, 25.0)
    ..lineTo(33.1, 25.7)
    ..cubicTo(32.0, 25.1, 31.1, 24.2, 30.5, 23.1)
    ..lineTo(31.2, 22.4)
    ..cubicTo(31.6, 22.0, 31.7, 21.3, 31.3, 20.8)
    ..lineTo(30.1, 19.1)
    ..cubicTo(29.6, 18.5, 28.8, 18.4, 28.3, 18.9)
    ..lineTo(28.2, 20.6)
    ..close();
  canvas.drawPath(
    handset,
    Paint()
      ..color = monochrome ? Colors.white : AppColors.textPrimary
      ..style = PaintingStyle.fill,
  );
  canvas.restore();

  // Mic stand U-arc
  final standArc = Path()
    ..moveTo(20, 32.5)
    ..cubicTo(20, 39.1, 25.4, 44.5, 32, 44.5)
    ..cubicTo(38.6, 44.5, 44, 39.1, 44, 32.5);
  canvas.drawPath(standArc, strokePaint(2.5));

  // Stem & base
  final stemAndBase = Path()
    ..moveTo(32, 44.5)
    ..lineTo(32, 50.5)
    ..moveTo(26.5, 50.5)
    ..lineTo(37.5, 50.5);
  canvas.drawPath(stemAndBase, strokePaint(2.5));

  canvas.restore();
}

class RecorddLogoPainter extends CustomPainter {
  const RecorddLogoPainter({
    this.monochrome = false,
    this.showCapsuleFill = true,
    this.showOuterArcs = true,
    this.scale = 1.0,
  });

  final bool monochrome;
  final bool showCapsuleFill;
  final bool showOuterArcs;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    paintRecorddLogoMark(
      canvas,
      size,
      monochrome: monochrome,
      showCapsuleFill: showCapsuleFill,
      showOuterArcs: showOuterArcs,
      scale: scale,
    );
  }

  @override
  bool shouldRepaint(covariant RecorddLogoPainter oldDelegate) =>
      oldDelegate.monochrome != monochrome ||
      oldDelegate.showCapsuleFill != showCapsuleFill ||
      oldDelegate.showOuterArcs != showOuterArcs ||
      oldDelegate.scale != scale;
}

class RecorddLogoMark extends StatelessWidget {
  const RecorddLogoMark({
    super.key,
    this.size = 24,
    this.monochrome = false,
    this.showCapsuleFill = false,
    this.showOuterArcs = false,
  });

  final double size;
  final bool monochrome;
  final bool showCapsuleFill;
  final bool showOuterArcs;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(size),
        painter: RecorddLogoPainter(
          monochrome: monochrome,
          showCapsuleFill: showCapsuleFill,
          showOuterArcs: showOuterArcs,
        ),
      ),
    );
  }
}

/// Strictly LTR two-tone brand wordmark lockup (`rec` bold + `ordd` medium).
class RecorddWordmark extends StatelessWidget {
  const RecorddWordmark({
    super.key,
    this.iconSize = 24,
    this.fontSize = 20,
  });

  final double iconSize;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RecorddLogoMark(
            size: iconSize,
            showOuterArcs: false,
            showCapsuleFill: false,
          ),
          const SizedBox(width: 8),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'rec',
                  style: TextStyle(
                    fontFamily: fontInter,
                    color: AppColors.textPrimary,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                    height: 1.1,
                  ),
                ),
                TextSpan(
                  text: 'ordd',
                  style: TextStyle(
                    fontFamily: fontInter,
                    color: AppColors.textSecondary,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -0.5,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
