import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/theme_context.dart';
import '../spoken_language.dart';
import '../topics/topic_card.dart';

/// How much of a rule is practised (2026-12-21): a fine ring, filled as far
/// as [share], in the menu's own manner (`GoalRing`); closed it is sage, with
/// a check in it. It never says a number on the page.
class PracticeRing extends StatelessWidget {
  const PracticeRing({
    super.key,
    required this.share,
    this.size = 22,
    this.stroke = 2,
    this.child,
  });

  /// 0 to 1, as far as it is drawn now.
  final double share;
  final double size, stroke;

  /// What stands in it; null: nothing, and a check once it is closed.
  final Widget? child;

  static const _track = 0.13;

  @override
  Widget build(BuildContext context) {
    final closed = share >= 1;
    final colors = context.colors;
    return Semantics(
      container: true,
      attributedLabel: german(
        closed ? 'geübt' : '${(share * 100).round()} Prozent geübt',
      ),
      excludeSemantics: true,
      child: CustomPaint(
        painter: _RingPainter(
          share: share.clamp(0, 1).toDouble(),
          stroke: stroke,
          ink: closed ? context.tutorColors.success : colors.primary,
          track: colors.onSurface.withValues(alpha: _track),
        ),
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child:
                child ??
                (closed
                    ? TopicCheck(
                        progress: kAlwaysCompleteAnimation,
                        size: size * 0.6,
                      )
                    : null),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.share,
    required this.stroke,
    required this.ink,
    required this.track,
  });

  final double share, stroke;
  final Color ink, track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawOval(rect, paint);
    if (share <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * share,
      false,
      paint..color = ink,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.share != share ||
      old.stroke != stroke ||
      old.ink != ink ||
      old.track != track;
}
