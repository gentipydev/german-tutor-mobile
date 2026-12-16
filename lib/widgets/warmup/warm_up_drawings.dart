import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/theme_context.dart';
import '../../warmup/warm_up_items.dart';
import '../topics/topic_drawing.dart';

/// The warm-up's tiny line marks (2026-12-16), hand-made strokes in a [box]
/// of 24 × 24 as the topics' and the menu's drawings are (`TopicDrawings`),
/// in the order a hand would draw them: one for each kind of tile (a word, a
/// pattern, a phrase, help), the three steps of "So geht's", and the
/// Spickzettel's note.
enum WarmUpDrawing {
  /// A word's card, a line on it.
  word,

  /// Three words in a row, and an arrow taking the first to the end.
  pattern,

  /// A speech bubble.
  phrase,

  /// A lifebelt.
  help,

  /// Just start speaking: sound leaving a mouth.
  speak,

  /// Pauses are fine: two bars.
  pause,

  /// A tap on the orb: a circle and the finger's dot in it.
  tap,

  /// The Spickzettel: a note with a folded corner and two lines.
  sheet;

  /// The mark a tile of [mark]'s kind carries.
  static WarmUpDrawing of(WarmUpMark mark) => switch (mark) {
    WarmUpMark.word => word,
    WarmUpMark.pattern => pattern,
    WarmUpMark.phrase => phrase,
    WarmUpMark.help => help,
  };

  /// The glyph of a step of "So geht's".
  static WarmUpDrawing step(HowToGlyph glyph) => switch (glyph) {
    HowToGlyph.speak => speak,
    HowToGlyph.pause => pause,
    HowToGlyph.tap => tap,
  };
}

abstract final class WarmUpDrawings {
  static const box = Size(24, 24);

  /// The strokes of [drawing], in drawing order.
  static List<Path> strokes(WarmUpDrawing drawing) =>
      _cache.putIfAbsent(drawing, () => _make(drawing));

  static final _cache = <WarmUpDrawing, List<Path>>{};

  /// Every stroke's length, and all of them together.
  static ({List<double> each, double total}) lengths(WarmUpDrawing drawing) =>
      _lengths.putIfAbsent(
        drawing,
        () => StrokesPainter.lengthsOf(strokes(drawing)),
      );

  static final _lengths =
      <WarmUpDrawing, ({List<double> each, double total})>{};

  static Path _circle(double x, double y, double r) =>
      Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

  static Path _line(double x1, double y1, double x2, double y2) => Path()
    ..moveTo(x1, y1)
    ..lineTo(x2, y2);

  /// An arc about ([x], [y]) from [from] to [to] degrees (0 is to the
  /// right, clockwise).
  static Path _arc(double x, double y, double r, double from, double to) =>
      Path()..addArc(
        Rect.fromCircle(center: Offset(x, y), radius: r),
        from * math.pi / 180,
        (to - from) * math.pi / 180,
      );

  static List<Path> _make(WarmUpDrawing drawing) => switch (drawing) {
    WarmUpDrawing.word => [
      Path()..addRRect(RRect.fromLTRBR(4, 6, 20, 18, const Radius.circular(3))),
      _line(8, 12, 16, 12),
    ],
    WarmUpDrawing.pattern => [
      // Three words on a line, then the arrow from the first over to the end.
      _line(3, 17, 8, 17),
      _line(10, 17, 15, 17),
      _line(17, 17, 21, 17),
      Path()
        ..moveTo(5.5, 13.5)
        ..quadraticBezierTo(11, 3.5, 19, 12.5),
      Path()
        ..moveTo(15.2, 12)
        ..lineTo(19, 12.5)
        ..lineTo(19.4, 8.6),
    ],
    WarmUpDrawing.phrase => [
      // The bubble from its tail round and back.
      Path()
        ..moveTo(9, 16)
        ..lineTo(7, 20)
        ..lineTo(13, 16)
        ..lineTo(17, 16)
        ..arcToPoint(
          const Offset(20, 13),
          radius: const Radius.circular(3),
          clockwise: false,
        )
        ..lineTo(20, 8)
        ..arcToPoint(
          const Offset(17, 5),
          radius: const Radius.circular(3),
          clockwise: false,
        )
        ..lineTo(7, 5)
        ..arcToPoint(
          const Offset(4, 8),
          radius: const Radius.circular(3),
          clockwise: false,
        )
        ..lineTo(4, 13)
        ..arcToPoint(
          const Offset(7, 16),
          radius: const Radius.circular(3),
          clockwise: false,
        )
        ..lineTo(9, 16),
    ],
    WarmUpDrawing.help => [
      _circle(12, 12, 8),
      _circle(12, 12, 3.4),
      for (var i = 0; i < 4; i++)
        () {
          final a = (45 + 90 * i) * math.pi / 180;
          return _line(
            12 + 3.4 * math.cos(a),
            12 + 3.4 * math.sin(a),
            12 + 8 * math.cos(a),
            12 + 8 * math.sin(a),
          );
        }(),
    ],
    WarmUpDrawing.speak => [
      _circle(6.5, 12, 2.2),
      _arc(6.5, 12, 6.5, -42, 42),
      _arc(6.5, 12, 11, -42, 42),
    ],
    WarmUpDrawing.pause => [_line(9, 7, 9, 17), _line(15, 7, 15, 17)],
    WarmUpDrawing.tap => [_circle(12, 12, 7.5), _circle(12, 12, 1.8)],
    WarmUpDrawing.sheet => [
      Path()
        ..moveTo(15, 4)
        ..lineTo(8, 4)
        ..arcToPoint(
          const Offset(6, 6),
          radius: const Radius.circular(2),
          clockwise: false,
        )
        ..lineTo(6, 18)
        ..arcToPoint(
          const Offset(8, 20),
          radius: const Radius.circular(2),
          clockwise: false,
        )
        ..lineTo(16, 20)
        ..arcToPoint(
          const Offset(18, 18),
          radius: const Radius.circular(2),
          clockwise: false,
        )
        ..lineTo(18, 7)
        ..close(),
      Path()
        ..moveTo(15, 4)
        ..lineTo(15, 7)
        ..lineTo(18, 7),
      _line(9, 11, 15, 11),
      _line(9, 15, 13.5, 15),
    ],
  };
}

/// One of the warm-up's marks in the accent's ink (or [color]), drawn as
/// far as [progress]; it takes the room it's given, at the box's shape.
class WarmUpDrawingView extends StatelessWidget {
  const WarmUpDrawingView({
    super.key,
    required this.drawing,
    this.progress = kAlwaysCompleteAnimation,
    this.stroke = 1.4,
    this.color,
  });

  final WarmUpDrawing drawing;
  final Animation<double> progress;
  final double stroke;
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      painter: StrokesPainter(
        strokes: WarmUpDrawings.strokes(drawing),
        lengths: WarmUpDrawings.lengths(drawing),
        box: WarmUpDrawings.box,
        progress: progress,
        color:
            color ??
            context.colors.primary.withValues(alpha: TopicDrawingView.ink),
        stroke: stroke,
      ),
      child: const SizedBox.expand(),
    ),
  );
}
