import 'package:flutter/material.dart';

import '../../theme/theme_context.dart';
import 'svg_path.dart';
import 'topic_drawing.dart';
import 'word_drawings_data.dart';

/// Each topic word's fine line drawing (round 2, 2026-12-16), in the style
/// of the topics' own ([TopicDrawings]): hand-made strokes in a fixed [box]
/// of 64 × 64, in the order a hand draws them, the same width and round
/// caps. The data is SVG path data ([wordStrokes], read by `SvgPath`).
///
/// An id it doesn't know (or none) draws nothing: the word's meaning still
/// comes, and new content never breaks an older app.
abstract final class WordDrawings {
  static const box = Size(64, 64);

  /// Every drawing it knows.
  static Iterable<String> get ids => wordStrokes.keys;

  static bool knows(String? id) => id != null && wordStrokes.containsKey(id);

  /// The strokes of [id], in drawing order; null for one it doesn't know.
  static List<Path>? strokes(String? id) {
    if (id == null) return null;
    if (_cache[id] case final strokes?) return strokes;
    final data = wordStrokes[id];
    if (data == null) return null;
    return _cache[id] = [for (final s in data) SvgPath.parse(s)];
  }

  static final _cache = <String, List<Path>>{};

  /// Every stroke's length, and all of them together; null for one it
  /// doesn't know.
  static ({List<double> each, double total})? lengths(String? id) {
    final made = strokes(id);
    if (made == null) return null;
    return _lengths.putIfAbsent(id!, () => strokeLengths(made));
  }

  static final _lengths = <String, ({List<double> each, double total})>{};

  /// How long [id] takes to draw itself, as a hand would: longer for more
  /// line, never rushed and never slow.
  static Duration drawTime(String? id) {
    final total = lengths(id)?.total ?? 0;
    final strokes = WordDrawings.strokes(id)?.length ?? 0;
    final ms = 520 + 3.2 * total + 60 * strokes;
    return Duration(milliseconds: ms.clamp(900, 1800).round());
  }
}

/// A word's drawing in the accent's ink (or [color]), drawn as far as
/// [progress] as a hand would ([StrokePacing.hand]); nothing for a drawing
/// the app doesn't know.
class WordDrawingView extends StatelessWidget {
  const WordDrawingView({
    super.key,
    required this.drawing,
    this.progress = kAlwaysCompleteAnimation,
    this.stroke = 1.4,
    this.color,
  });

  final String? drawing;
  final Animation<double> progress;
  final double stroke;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final strokes = WordDrawings.strokes(drawing);
    if (strokes == null) return const SizedBox.expand();
    return ExcludeSemantics(
      child: CustomPaint(
        painter: StrokesPainter(
          strokes: strokes,
          lengths: WordDrawings.lengths(drawing)!,
          box: WordDrawings.box,
          progress: progress,
          color:
              color ??
              context.colors.primary.withValues(alpha: TopicDrawingView.ink),
          stroke: stroke,
          pacing: StrokePacing.hand,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}
