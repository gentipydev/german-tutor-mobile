import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/theme_context.dart';
import '../topics/topic_drawing.dart';

/// The menu's drawings, one per kind of place (2026-12-15).
enum HubDrawing {
  /// Two cards, one on the other, two lines on the front one: Themen.
  cards,

  /// An open book with lines on its pages: the notebook.
  book,

  /// Three sliders, each knob somewhere else: the settings.
  sliders,

  /// The sun coming up over a line, the day's way under it: Heute.
  sunrise,

  /// Three word tiles in a row, the middle one lifted into second place:
  /// Grammatik (the verb goes second).
  tiles,

  /// A calendar's leaf, one of its days ticked: the learner's appointment.
  calendar,

  /// Two speech bubbles with lines in them, one answering the other: writing
  /// with the tutor.
  bubbles,

  /// A sheet with a greeting and lines, a pen at the last one: the exam
  /// letter.
  letter,
}

/// The menu's fine line drawings, hand-made strokes in a [box] of 120 × 80
/// as the topics' are (`TopicDrawings`), drawn in the order a hand would.
abstract final class HubDrawings {
  static const box = Size(120, 80);

  /// The strokes of [drawing], in drawing order.
  static List<Path> strokes(HubDrawing drawing) =>
      _cache.putIfAbsent(drawing, () => _make(drawing));

  static final _cache = <HubDrawing, List<Path>>{};

  /// Every stroke's length, and all of them together.
  static ({List<double> each, double total}) lengths(HubDrawing drawing) =>
      _lengths.putIfAbsent(
        drawing,
        () => StrokesPainter.lengthsOf(strokes(drawing)),
      );

  static final _lengths = <HubDrawing, ({List<double> each, double total})>{};

  /// A card [w] × [h] about [centre], turned [degrees].
  static Path _card(Offset centre, double w, double h, double degrees) {
    final card = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: w, height: h),
          const Radius.circular(6),
        ),
      );
    final turn = degrees * math.pi / 180;
    return card.transform(
      (Matrix4.rotationZ(
        turn,
      )..setTranslationRaw(centre.dx, centre.dy, 0)).storage,
    );
  }

  /// A line from [a] to [b], turned with a card about [centre].
  static Path _line(Offset a, Offset b, Offset centre, double degrees) {
    final turn = degrees * math.pi / 180;
    Offset turned(Offset p) {
      final d = p - centre;
      return centre +
          Offset(
            d.dx * math.cos(turn) - d.dy * math.sin(turn),
            d.dx * math.sin(turn) + d.dy * math.cos(turn),
          );
    }

    final from = turned(a), to = turned(b);
    return Path()
      ..moveTo(from.dx, from.dy)
      ..lineTo(to.dx, to.dy);
  }

  static List<Path> _make(HubDrawing drawing) => switch (drawing) {
    HubDrawing.cards => () {
      const back = Offset(52, 40), front = Offset(68, 44);
      final behind = _card(back, 44, 56, -9);
      final before = _card(front, 44, 56, 7);
      return [
        // The card behind, leaning left, as much of it as shows; then the
        // one in front, leaning right, and its two lines.
        Path.combine(PathOperation.difference, behind, before),
        before,
        _line(const Offset(56, 36), const Offset(80, 36), front, 7),
        _line(const Offset(56, 46), const Offset(74, 46), front, 7),
      ];
    }(),
    HubDrawing.book => [
      // The left page from the spine out and back, then the right one.
      Path()
        ..moveTo(60, 22)
        ..cubicTo(48, 15, 32, 14, 18, 18)
        ..lineTo(18, 64)
        ..cubicTo(32, 60, 48, 61, 60, 68),
      Path()
        ..moveTo(60, 22)
        ..cubicTo(72, 15, 88, 14, 102, 18)
        ..lineTo(102, 64)
        ..cubicTo(88, 60, 72, 61, 60, 68),
      // The spine.
      Path()
        ..moveTo(60, 22)
        ..lineTo(60, 68),
      // A few lines on each page.
      Path()
        ..moveTo(26, 30)
        ..quadraticBezierTo(38, 27.5, 51, 30),
      Path()
        ..moveTo(26, 40)
        ..quadraticBezierTo(38, 37.5, 51, 40),
      Path()
        ..moveTo(69, 30)
        ..quadraticBezierTo(82, 27.5, 94, 30),
      Path()
        ..moveTo(69, 40)
        ..quadraticBezierTo(80, 37.5, 88, 40),
    ],
    HubDrawing.sunrise => [
      // The sun, half up, from left to right over the top; the line it
      // rises over; three rays; the day ahead, a shorter line under it.
      Path()
        ..moveTo(42, 52)
        ..arcToPoint(const Offset(78, 52), radius: const Radius.circular(18)),
      Path()
        ..moveTo(22, 52)
        ..lineTo(98, 52),
      Path()
        ..moveTo(60, 26)
        ..lineTo(60, 18),
      Path()
        ..moveTo(39, 35)
        ..lineTo(33, 29),
      Path()
        ..moveTo(81, 35)
        ..lineTo(87, 29),
      Path()
        ..moveTo(44, 62)
        ..lineTo(76, 62),
    ],
    HubDrawing.tiles => () {
      // A word tile [w] wide with its top left at [at], and the word on it.
      List<Path> tile(Offset at, double w) => [
        Path()..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(at.dx, at.dy, w, 18),
            const Radius.circular(5),
          ),
        ),
        Path()
          ..moveTo(at.dx + 6, at.dy + 9)
          ..lineTo(at.dx + w - 6, at.dy + 9),
      ];
      return [
        // The first word and the third, in their row; the place between
        // them, still empty; then the second, lifted, on its way down.
        ...tile(const Offset(16, 46), 28),
        ...tile(const Offset(80, 46), 24),
        Path()
          ..moveTo(50, 64)
          ..lineTo(74, 64),
        ...tile(const Offset(48, 20), 28),
        // Its way into its place.
        Path()
          ..moveTo(62, 42)
          ..lineTo(62, 56),
        Path()
          ..moveTo(57.5, 51.5)
          ..lineTo(62, 56)
          ..lineTo(66.5, 51.5),
      ];
    }(),
    HubDrawing.calendar => [
      // The leaf, its two rings, the line under its head; then three days, and
      // the tick on the fourth.
      Path()..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(36, 18, 48, 48),
          const Radius.circular(6),
        ),
      ),
      for (final x in const [48.0, 72.0])
        Path()
          ..moveTo(x, 12)
          ..lineTo(x, 23),
      Path()
        ..moveTo(36, 32)
        ..lineTo(84, 32),
      for (final (x, y) in const [(44.0, 42.0), (57.0, 42.0), (44.0, 55.0)])
        Path()
          ..moveTo(x, y)
          ..lineTo(x + 6, y),
      Path()
        ..moveTo(59, 53)
        ..lineTo(65, 59)
        ..lineTo(76, 44),
    ],
    HubDrawing.bubbles => () {
      // A bubble [w] × [h] at [at], its tail at the left or right of its foot.
      Path bubble(Offset at, double w, double h, {required bool left}) {
        const r = 7.0;
        final x = at.dx, y = at.dy;
        const round = Radius.circular(r);
        final path = Path()
          ..moveTo(x + r, y)
          ..lineTo(x + w - r, y)
          ..arcToPoint(Offset(x + w, y + r), radius: round)
          ..lineTo(x + w, y + h - r);
        if (left) {
          path
            ..arcToPoint(Offset(x + w - r, y + h), radius: round)
            ..lineTo(x + 18, y + h)
            ..lineTo(x + 9, y + h + 8)
            ..lineTo(x + 9, y + h)
            ..lineTo(x + r, y + h);
        } else {
          path
            ..arcToPoint(Offset(x + w - r, y + h), radius: round)
            ..lineTo(x + w - 9, y + h)
            ..lineTo(x + w - 9, y + h + 8)
            ..lineTo(x + w - 18, y + h)
            ..lineTo(x + r, y + h);
        }
        return path
          ..arcToPoint(Offset(x, y + h - r), radius: round)
          ..lineTo(x, y + r)
          ..arcToPoint(Offset(x + r, y), radius: round);
      }

      Path line(double x, double y, double to) => Path()
        ..moveTo(x, y)
        ..lineTo(to, y);
      return [
        bubble(const Offset(20, 10), 50, 24, left: true),
        line(29, 19, 60),
        line(29, 26, 50),
        bubble(const Offset(52, 42), 48, 22, left: false),
        line(61, 50, 90),
        line(61, 57, 80),
      ];
    }(),
    HubDrawing.letter => [
      // The sheet, open where the pen writes; the greeting, the lines.
      Path()
        ..moveTo(82, 40)
        ..lineTo(82, 20)
        ..arcToPoint(
          const Offset(76, 14),
          radius: const Radius.circular(6),
          clockwise: false,
        )
        ..lineTo(40, 14)
        ..arcToPoint(
          const Offset(34, 20),
          radius: const Radius.circular(6),
          clockwise: false,
        )
        ..lineTo(34, 60)
        ..arcToPoint(
          const Offset(40, 66),
          radius: const Radius.circular(6),
          clockwise: false,
        )
        ..lineTo(64, 66),
      for (final (y, to) in const [
        (24.0, 56.0),
        (33.0, 74.0),
        (41.0, 74.0),
        (49.0, 64.0),
      ])
        Path()
          ..moveTo(42, y)
          ..lineTo(to, y),
      // The pen: its tip on the paper, up to the right.
      Path()
        ..moveTo(68, 62)
        ..lineTo(70, 54)
        ..lineTo(91, 33)
        ..lineTo(97, 39)
        ..lineTo(76, 60)
        ..close(),
      Path()
        ..moveTo(86, 38)
        ..lineTo(92, 44),
    ],
    HubDrawing.sliders => [
      for (final (y, knob) in const [
        (24.0, 70.0),
        (40.0, 42.0),
        (56.0, 84.0),
      ]) ...[
        // The track up to the knob, the knob, the track after it.
        Path()
          ..moveTo(20, y)
          ..lineTo(knob - 6, y),
        Path()..addOval(Rect.fromCircle(center: Offset(knob, y), radius: 5.5)),
        Path()
          ..moveTo(knob + 6, y)
          ..lineTo(100, y),
      ],
    ],
  };
}

/// A menu drawing in the accent's ink, drawn as far as [progress], as the
/// topics' are (`TopicDrawingView`).
class HubDrawingView extends StatelessWidget {
  const HubDrawingView({
    super.key,
    required this.drawing,
    this.progress = kAlwaysCompleteAnimation,
    this.stroke = 1.4,
  });

  final HubDrawing drawing;
  final Animation<double> progress;
  final double stroke;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      painter: StrokesPainter(
        strokes: HubDrawings.strokes(drawing),
        lengths: HubDrawings.lengths(drawing),
        box: HubDrawings.box,
        progress: progress,
        color: context.colors.primary.withValues(alpha: TopicDrawingView.ink),
        stroke: stroke,
      ),
      child: const SizedBox.expand(),
    ),
  );
}
