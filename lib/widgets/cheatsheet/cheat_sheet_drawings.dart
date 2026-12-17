import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/theme_context.dart';
import '../../cheatsheet/cheat_sheet_items.dart';
import '../topics/topic_drawing.dart';

/// The Spickzettel's tiny line marks (2026-12-16), hand-made strokes in a
/// [box] of 24 × 24 as the topics' and the menu's drawings are
/// (`TopicDrawings`), in the order a hand would draw them: one for each kind
/// of tile (a word, a pattern, a phrase, help), and the Spickzettel's note.
enum SheetDrawing {
  /// A word's card, a line on it.
  word,

  /// Three words in a row, and an arrow taking the first to the end.
  pattern,

  /// A speech bubble.
  phrase,

  /// A lifebelt.
  help,

  /// The Spickzettel: a note with a folded corner and two lines.
  sheet;

  /// The mark a tile of [mark]'s kind carries.
  static SheetDrawing of(SheetMark mark) => switch (mark) {
    SheetMark.word => word,
    SheetMark.pattern => pattern,
    SheetMark.phrase => phrase,
    SheetMark.help => help,
  };
}

abstract final class SheetDrawings {
  static const box = Size(24, 24);

  /// The strokes of [drawing], in drawing order.
  static List<Path> strokes(SheetDrawing drawing) =>
      _cache.putIfAbsent(drawing, () => _make(drawing));

  static final _cache = <SheetDrawing, List<Path>>{};

  /// Every stroke's length, and all of them together.
  static ({List<double> each, double total}) lengths(SheetDrawing drawing) =>
      _lengths.putIfAbsent(
        drawing,
        () => StrokesPainter.lengthsOf(strokes(drawing)),
      );

  static final _lengths = <SheetDrawing, ({List<double> each, double total})>{};

  static Path _circle(double x, double y, double r) =>
      Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

  static Path _line(double x1, double y1, double x2, double y2) => Path()
    ..moveTo(x1, y1)
    ..lineTo(x2, y2);

  static List<Path> _make(SheetDrawing drawing) => switch (drawing) {
    SheetDrawing.word => [
      Path()..addRRect(RRect.fromLTRBR(4, 6, 20, 18, const Radius.circular(3))),
      _line(8, 12, 16, 12),
    ],
    SheetDrawing.pattern => [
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
    SheetDrawing.phrase => [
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
    SheetDrawing.help => [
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
    SheetDrawing.sheet => [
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

/// One of the Spickzettel's marks in the accent's ink (or [color]), drawn as
/// far as [progress]; it takes the room it's given, at the box's shape.
class SheetDrawingView extends StatelessWidget {
  const SheetDrawingView({
    super.key,
    required this.drawing,
    this.progress = kAlwaysCompleteAnimation,
    this.stroke = 1.4,
    this.color,
  });

  final SheetDrawing drawing;
  final Animation<double> progress;
  final double stroke;
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      painter: StrokesPainter(
        strokes: SheetDrawings.strokes(drawing),
        lengths: SheetDrawings.lengths(drawing),
        box: SheetDrawings.box,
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
