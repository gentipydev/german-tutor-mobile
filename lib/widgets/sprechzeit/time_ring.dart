import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../spoken_language.dart';

/// A call's time as a fine ring around the orb (the course, phase 3): full
/// as the call starts, it empties calmly, clockwise from the top, as the
/// call's time runs out. Never a number: the learner talks, the ring only
/// says "there is time" and, at the end, "time is nearly up". With no limit
/// ([left] null) there is no ring.
class TimeRing extends StatelessWidget {
  const TimeRing({super.key, required this.child, this.left});

  final Widget child;

  /// The share of the call's time left, 1 to 0; null: no ring.
  final ValueListenable<double>? left;

  /// How far outside the orb it runs, and how fine it is.
  static const gap = 7.0;
  static const stroke = 1.5;

  @override
  Widget build(BuildContext context) {
    final left = this.left;
    if (left == null) return child;
    final color = context.colors.primary;
    final track = context.colors.outlineVariant;
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned.fill(
          left: -gap,
          top: -gap,
          right: -gap,
          bottom: -gap,
          child: IgnorePointer(
            // Read out as words, never a count.
            child: ValueListenableBuilder<double>(
              valueListenable: left,
              builder: (context, value, _) => Semantics(
                attributedLabel: german(
                  value < 0.15 ? 'Zeit fast um' : 'Zeit läuft',
                ),
                child: CustomPaint(
                  painter: _RingPainter(
                    left: value,
                    color: color,
                    track: track.withValues(alpha: 0.35),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.left, required this.color, required this.track});

  final double left;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height) / 2 - TimeRing.stroke;
    final c = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: c, radius: r);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = TimeRing.stroke
      ..color = track;
    canvas.drawCircle(c, r, base);
    if (left <= 0) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = TimeRing.stroke
      ..color = color.withValues(alpha: 0.55 + 0.35 * left);
    // What is left, ending at the top: it empties clockwise from there.
    final sweep = 2 * math.pi * left;
    canvas.drawArc(rect, -math.pi / 2 - sweep, sweep, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.left != left || old.color != color || old.track != track;
}

/// The orb's diameter with its ring: the room it takes.
double ringedOrb() => OrbSize.diameter + 2 * TimeRing.gap;
