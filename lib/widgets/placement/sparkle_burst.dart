import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A right answer's little sparkle: ten dots in the confetti's soft palette
/// flying out from the card's middle and fading, once, as [progress] runs
/// 0 → 1. Draws nothing at 0 or 1.
class SparkleBurst extends StatelessWidget {
  const SparkleBurst({
    super.key,
    required this.progress,
    required this.radius,
    this.spread = 0,
  });

  final Animation<double> progress;

  /// How far out the dots get.
  final double radius;

  /// Sideways room added to that, for something wide (a built sentence).
  final double spread;

  static const colors = [
    Color(0xFFA5AEE9),
    Color(0xFFC0ABDB),
    Color(0xFFECAE8E),
    Color(0xFFE6B875),
    Color(0xFF95CAAF),
    Color(0xFF97C1DB),
  ];

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(painter: _Sparkle(progress, radius, spread)),
  );
}

class _Sparkle extends CustomPainter {
  _Sparkle(this.progress, this.radius, this.spread) : super(repaint: progress);

  final Animation<double> progress;
  final double radius;
  final double spread;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0 || t >= 1) return;
    final centre = size.center(Offset.zero);
    final out = Curves.easeOutCubic.transform(t);
    final paint = Paint();
    for (var i = 0; i < 10; i++) {
      final angle = i / 10 * 2 * math.pi + (i.isEven ? 0.18 : -0.12);
      final reach = radius * (0.55 + 0.45 * out) * (i.isEven ? 1 : 0.82);
      final at =
          centre +
          Offset(math.cos(angle) * (reach + spread), math.sin(angle) * reach);
      paint.color = SparkleBurst.colors[i % SparkleBurst.colors.length]
          .withValues(alpha: (1 - t) * 0.95);
      canvas.drawCircle(at, 3.2 * (1 - 0.4 * t), paint);
    }
  }

  @override
  bool shouldRepaint(_Sparkle old) =>
      old.progress != progress || old.radius != radius || old.spread != spread;
}
