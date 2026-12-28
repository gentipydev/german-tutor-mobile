import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../theme/theme_context.dart';
import 'svg_path.dart';
import 'topic_drawings_data.dart';

/// Each topic's fine line drawing: hand-made strokes in a [box] of 120 × 80,
/// drawn in the order a hand would draw them. The first four (2026-12-15: a
/// pretzel and a loaf, a stethoscope, a sun and a bike, a train and a
/// clock) are drawn in code here; all others are data ([topicStrokes], SVG
/// path data, `SvgPath`). An id it doesn't know draws nothing, so new
/// content never breaks an older app.
abstract final class TopicDrawings {
  static const box = Size(120, 80);

  /// Every drawing it knows.
  static Iterable<String> get ids => {..._made, ...topicStrokes.keys};

  static const _made = {'bakery', 'doctor', 'weekend', 'station'};

  static bool knows(String? id) => id != null && ids.contains(id);

  /// The strokes of [id], in drawing order; null for one it doesn't know.
  static List<Path>? strokes(String? id) {
    if (id == null) return null;
    if (_cache[id] case final strokes?) return strokes;
    final made = _made.contains(id)
        ? _make(id)
        : switch (topicStrokes[id]) {
            final List<String> data => [for (final s in data) SvgPath.parse(s)],
            null => null,
          };
    if (made != null) _cache[id] = made;
    return made;
  }

  static final _cache = <String, List<Path>>{};

  /// Every stroke's length, and all of them together; null for a drawing it
  /// doesn't know.
  static ({List<double> each, double total})? lengths(String? id) {
    final made = strokes(id);
    if (made == null) return null;
    return _lengths.putIfAbsent(id!, () => strokeLengths(made));
  }

  static final _lengths = <String, ({List<double> each, double total})>{};

  static Path _circle(double x, double y, double r) =>
      Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

  static List<Path> _make(String drawing) => switch (drawing) {
    'bakery' => [
      // The loaf: a dome on a flat base, then its three cuts.
      Path()
        ..moveTo(14, 64)
        ..cubicTo(6, 64, 6, 49, 16, 44)
        ..cubicTo(27, 37, 51, 37, 61, 44)
        ..cubicTo(70, 50, 69, 64, 62, 64)
        ..close(),
      Path()
        ..moveTo(24, 50)
        ..quadraticBezierTo(27, 44, 33, 42),
      Path()
        ..moveTo(34, 51)
        ..quadraticBezierTo(37, 45, 43, 43),
      Path()
        ..moveTo(44, 52)
        ..quadraticBezierTo(47, 46, 53, 44),
      // The pretzel: its belly and two lobes, then the twisted arms that end
      // on the belly.
      Path()
        ..moveTo(92, 69)
        ..cubicTo(72, 69, 66, 56, 70, 44)
        ..cubicTo(74, 31, 87, 28, 92, 38)
        ..cubicTo(97, 28, 110, 31, 114, 44)
        ..cubicTo(118, 56, 112, 69, 92, 69),
      Path()
        ..moveTo(85, 35)
        ..cubicTo(88, 46, 95, 56, 107, 67),
      Path()
        ..moveTo(99, 35)
        ..cubicTo(96, 46, 89, 56, 77, 67),
    ],
    'doctor' => [
      // The ear tips, the two tubes meeting, the long tube down and round
      // to the chest piece.
      _circle(40, 9, 2.4),
      _circle(66, 9, 2.4),
      Path()
        ..moveTo(40, 12)
        ..cubicTo(38, 24, 41, 34, 53, 41),
      Path()
        ..moveTo(66, 12)
        ..cubicTo(68, 24, 65, 34, 53, 41),
      Path()
        ..moveTo(53, 41)
        ..cubicTo(53, 55, 51, 67, 63, 71)
        ..cubicTo(76, 75, 87, 67, 88, 55)
        ..cubicTo(88, 50, 88, 47, 89, 45),
      _circle(89, 36, 9),
      _circle(89, 36, 4),
    ],
    'weekend' => [
      // The sun and its rays.
      _circle(96, 19, 8),
      for (var i = 0; i < 8; i++)
        () {
          final a = i * math.pi / 4;
          return Path()
            ..moveTo(96 + 12 * math.cos(a), 19 + 12 * math.sin(a))
            ..lineTo(96 + 16 * math.cos(a), 19 + 16 * math.sin(a));
        }(),
      // The bike: wheels, frame, saddle, handlebar.
      _circle(28, 60, 13),
      _circle(76, 60, 13),
      Path()
        ..moveTo(28, 60)
        ..lineTo(45, 40)
        ..lineTo(51, 60)
        ..close(),
      Path()
        ..moveTo(45, 40)
        ..lineTo(69, 40)
        ..lineTo(51, 60),
      Path()
        ..moveTo(69, 40)
        ..lineTo(76, 60),
      Path()
        ..moveTo(45, 40)
        ..lineTo(44, 35),
      Path()
        ..moveTo(39, 35)
        ..lineTo(49, 35),
      Path()
        ..moveTo(69, 40)
        ..lineTo(67, 32)
        ..lineTo(74, 31),
    ],
    'station' => [
      // The train from the front: its body, the windscreen, its lights, the
      // rails it stands on.
      Path()
        ..addRRect(RRect.fromLTRBR(16, 18, 60, 62, const Radius.circular(10))),
      Path()
        ..addRRect(RRect.fromLTRBR(23, 25, 53, 41, const Radius.circular(4))),
      _circle(26, 52, 2.6),
      _circle(50, 52, 2.6),
      Path()
        ..moveTo(28, 62)
        ..lineTo(21, 74),
      Path()
        ..moveTo(48, 62)
        ..lineTo(55, 74),
      Path()
        ..moveTo(23, 70)
        ..lineTo(53, 70),
      // The station clock: its bracket, its face, the four marks, its hands.
      Path()
        ..moveTo(92, 6)
        ..lineTo(92, 12),
      _circle(92, 29, 17),
      for (var i = 0; i < 4; i++)
        () {
          final a = i * math.pi / 2;
          return Path()
            ..moveTo(92 + 13 * math.cos(a), 29 + 13 * math.sin(a))
            ..lineTo(92 + 15.5 * math.cos(a), 29 + 15.5 * math.sin(a));
        }(),
      // Ten past four.
      Path()
        ..moveTo(92, 29)
        ..lineTo(101.5, 23.5),
      Path()
        ..moveTo(92, 29)
        ..lineTo(97.7, 33),
    ],
    _ => const [],
  };
}

/// Paints [drawing] in thin round strokes, as far as [progress] (0–1) has
/// drawn it: stroke after stroke, as a hand would. One it doesn't know
/// paints nothing.
class TopicDrawingPainter extends StrokesPainter {
  TopicDrawingPainter({
    required this.drawing,
    required super.progress,
    required super.color,
    super.stroke,
  }) : super(
         strokes: TopicDrawings.strokes(drawing) ?? const [],
         lengths: TopicDrawings.lengths(drawing) ?? (each: const [], total: 0),
         box: TopicDrawings.box,
       );

  final String drawing;
}

/// How a drawing's strokes are drawn as its progress runs.
enum StrokePacing {
  /// At one even speed along all its lines (the topics' and the menu's).
  even,

  /// As a hand draws: each stroke eased in and out, the pen lifting between
  /// them ([handTimes]); the words' drawings.
  hand,
}

/// Paints hand-made [strokes], drawn in a [box], fitted and centred, in thin
/// round lines, as far as [progress] (0–1) has drawn them: stroke after
/// stroke, as a hand would. The topics' drawings and the menu's.
class StrokesPainter extends CustomPainter {
  StrokesPainter({
    required this.strokes,
    required this.lengths,
    required this.box,
    required this.progress,
    required this.color,
    this.stroke = 1.4,
    this.pacing = StrokePacing.even,
  }) : super(repaint: progress);

  /// The strokes, in drawing order, and their lengths ([lengthsOf]).
  final List<Path> strokes;
  final ({List<double> each, double total}) lengths;

  /// The box the strokes are drawn in.
  final Size box;

  final Animation<double> progress;
  final Color color;

  /// The line's width on screen, whatever the size.
  final double stroke;

  final StrokePacing pacing;

  /// Every stroke's length, and all of them together.
  static ({List<double> each, double total}) lengthsOf(List<Path> strokes) =>
      strokeLengths(strokes);

  static final _handTimes = Expando<List<({double start, double end})>>();

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value.clamp(0.0, 1.0);
    if (t <= 0) return;
    final scale = math.min(size.width / box.width, size.height / box.height);
    canvas
      ..save()
      ..translate(
        (size.width - box.width * scale) / 2,
        (size.height - box.height * scale) / 2,
      )
      ..scale(scale);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke / scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    if (t >= 1) {
      for (final path in strokes) {
        canvas.drawPath(path, paint);
      }
    } else if (pacing == StrokePacing.hand) {
      final times = _handTimes[strokes] ??= handTimes(lengths.each);
      for (final (i, path) in strokes.indexed) {
        final (:start, :end) = times[i];
        if (t <= start) break;
        if (t >= end) {
          canvas.drawPath(path, paint);
        } else {
          final local = Curves.easeInOutSine.transform(
            (t - start) / (end - start),
          );
          canvas.drawPath(_part(path, lengths.each[i] * local), paint);
        }
      }
    } else {
      var left = lengths.total * t;
      for (final (i, path) in strokes.indexed) {
        if (left <= 0) break;
        if (left >= lengths.each[i]) {
          canvas.drawPath(path, paint);
        } else {
          canvas.drawPath(_part(path, left), paint);
        }
        left -= lengths.each[i];
      }
    }
    canvas.restore();
  }

  /// The first [length] of [path].
  static Path _part(Path path, double length) {
    final out = Path();
    var left = length;
    for (final ui.PathMetric metric in path.computeMetrics()) {
      if (left <= 0) break;
      out.addPath(
        metric.extractPath(0, math.min(left, metric.length)),
        Offset.zero,
      );
      left -= metric.length;
    }
    return out;
  }

  @override
  bool shouldRepaint(StrokesPainter old) =>
      !identical(old.strokes, strokes) ||
      old.box != box ||
      old.progress != progress ||
      old.color != color ||
      old.stroke != stroke ||
      old.pacing != pacing;
}

/// A topic's drawing, in the accent's ink, drawn as far as [progress]; one
/// the app doesn't know draws nothing.
class TopicDrawingView extends StatelessWidget {
  const TopicDrawingView({
    super.key,
    required this.drawing,
    this.progress = kAlwaysCompleteAnimation,
    this.stroke = 1.4,
  });

  final String drawing;
  final Animation<double> progress;
  final double stroke;

  /// How strong its ink is.
  static const ink = 0.9;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      painter: TopicDrawingPainter(
        drawing: drawing,
        progress: progress,
        color: context.colors.primary.withValues(alpha: ink),
        stroke: stroke,
      ),
      child: const SizedBox.expand(),
    ),
  );
}
