import 'dart:math' as math;
import 'package:flutter/material.dart';

class RadialGauge extends StatelessWidget {
  final String title;
  final double value;
  final double min;
  final double max;
  final String unit;
  final Color color;
  final double? dangerStart;
  final double size;

  const RadialGauge({
    super.key,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.unit,
    Color? color,
    Color? activeColor,
    this.dangerStart,
    this.size = 155,
  }) : color = activeColor ?? color ?? Colors.cyanAccent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final clamped = value.clamp(min, max).toDouble();

    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131B2A) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(isDark ? 0.14 : 0.08),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: clamped),
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        builder: (context, animatedValue, _) {
          final progress = ((animatedValue - min) / (max - min)).clamp(0.0, 1.0);
          final isDanger = dangerStart != null && animatedValue >= dangerStart!;
          final displayColor = isDanger ? Colors.redAccent : color;

          return CustomPaint(
            painter: _GaugePainter(
              progress: progress,
              color: displayColor,
              trackColor: isDark ? Colors.white12 : Colors.black12,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    animatedValue >= 100 || animatedValue == animatedValue.roundToDouble()
                        ? animatedValue.toInt().toString()
                        : animatedValue.toStringAsFixed(1),
                    style: TextStyle(
                      fontSize: size * 0.18,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  Text(
                    unit,
                    style: TextStyle(
                      fontSize: size * 0.08,
                      fontWeight: FontWeight.w600,
                      color: displayColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: size * 0.078,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;

  _GaugePainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 8;
    const startAngle = 135 * math.pi / 180;
    const sweepAngle = 270 * math.pi / 180;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      trackPaint,
    );

    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle * progress,
      false,
      activePaint,
    );

    final needleAngle = startAngle + (sweepAngle * progress);
    final dotX = center.dx + radius * math.cos(needleAngle);
    final dotY = center.dy + radius * math.sin(needleAngle);
    canvas.drawCircle(
      Offset(dotX, dotY),
      5.5,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _GaugePainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}
