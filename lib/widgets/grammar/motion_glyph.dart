import 'package:flutter/material.dart';

import '../../grammar/rule_motion.dart';
import '../../theme/theme_context.dart';

/// A rule's small drawing in the list: a sentence as a few short strokes, and
/// in the accent's thin line what the rule does in it, as on its stage
/// ([RuleMotion]). It says nothing to a screen reader: the rule's name does.
class MotionGlyph extends StatelessWidget {
  const MotionGlyph(this.motion, {super.key});

  final RuleMotion motion;

  static const size = Size(38, 30);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ExcludeSemantics(
      child: CustomPaint(
        size: size,
        painter: _GlyphPainter(
          motion,
          word: colors.onSurfaceVariant.withValues(alpha: 0.38),
          accent: colors.primary,
          articles: [
            for (final a in const ['der', 'die', 'das'])
              (
                context.tutorColors.ofArticle(a).fill,
                context.tutorColors.ofArticle(a).edge,
              ),
          ],
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(
    this.motion, {
    required this.word,
    required this.accent,
    required this.articles,
  });

  final RuleMotion motion;

  /// The words' strokes; the rule's.
  final Color word, accent;
  final List<(Color, Color)> articles;

  /// A word's stroke; the rule's line.
  static const _thick = 3.2, _line = 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 38, size.height / 30);
    void bar(double from, double to, double y, Color color) => canvas.drawLine(
      Offset(from + _thick / 2, y),
      Offset(to - _thick / 2, y),
      Paint()
        ..color = color
        ..strokeWidth = _thick
        ..strokeCap = StrokeCap.round,
    );
    void line(Path path) => canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = accent
        ..strokeWidth = _line
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    void point(double x, double y) =>
        canvas.drawCircle(Offset(x, y), 1.9, Paint()..color = accent);
    final faint = accent.withValues(alpha: 0.3);

    switch (motion) {
      case RuleMotion.trade:
        // One goes over the middle word to the front, one under it back.
        bar(3, 11, 15, word);
        bar(14.5, 23.5, 15, accent);
        bar(27, 35, 15, word);
        line(
          Path()
            ..moveTo(31, 10.5)
            ..cubicTo(27, 2.5, 11, 2.5, 7, 10.5),
        );
        line(
          Path()
            ..moveTo(7, 19.5)
            ..cubicTo(11, 27.5, 27, 27.5, 31, 19.5),
        );
      case RuleMotion.bracket:
        bar(3, 9, 11, word);
        bar(11.5, 17.5, 11, accent);
        bar(20, 26, 11, word);
        bar(28.5, 35, 11, accent);
        line(
          Path()
            ..moveTo(14.5, 16)
            ..lineTo(14.5, 18.5)
            ..quadraticBezierTo(14.5, 21.5, 17.5, 21.5)
            ..lineTo(28.8, 21.5)
            ..quadraticBezierTo(31.8, 21.5, 31.8, 18.5)
            ..lineTo(31.8, 16),
        );
      case RuleMotion.ending:
        bar(4, 21, 15, word);
        bar(24, 33, 7, faint);
        bar(24, 33, 15, accent);
        bar(24, 33, 23, faint);
      case RuleMotion.docking:
        bar(3, 11, 7, faint);
        bar(4, 12, 15, accent);
        bar(15, 34, 15, word);
        line(
          Path()
            ..moveTo(6, 20)
            ..quadraticBezierTo(8, 23.5, 12, 23.5)
            ..quadraticBezierTo(17, 23.5, 18, 20),
        );
      case RuleMotion.link:
        bar(3, 11, 11, word);
        bar(14, 21, 11, word);
        bar(25, 35, 11, accent);
        line(
          Path()
            ..moveTo(7, 16)
            ..cubicTo(11, 25.5, 25, 25.5, 30, 17),
        );
        point(30, 16.6);
      case RuleMotion.article:
        for (final (i, (fill, edge)) in articles.indexed) {
          final centre = Offset(8.5 + 10.5 * i, 15);
          canvas
            ..drawCircle(centre, 4.4, Paint()..color = fill)
            ..drawCircle(
              centre,
              4.4,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 0.75
                ..color = edge,
            );
        }
      case RuleMotion.swap:
        bar(3, 10, 15, word);
        bar(14, 24, 7, faint);
        bar(14, 24, 15, accent);
        bar(14, 24, 23, faint);
        bar(28, 35, 15, word);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.motion != motion || old.word != word || old.accent != accent;
}
