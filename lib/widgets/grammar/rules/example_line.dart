import 'package:flutter/material.dart';

import '../../../grammar/rule_groups.dart';
import '../../../theme/theme_context.dart';
import '../stage/laid_text.dart';
import '../stage/stage_layout.dart';

/// A stretch of a word in one weight.
typedef ExampleRun = ({String text, double left, double width, bool lit});

/// A word of an example where it stands, from the example's top left corner.
@immutable
class PlacedExampleWord {
  const PlacedExampleWord({
    required this.word,
    required this.at,
    required this.width,
    required this.runs,
  });

  final ExampleWord word;
  final Offset at;
  final double width;
  final List<ExampleRun> runs;
}

/// A rule's example as its row shows it (2026-12-24): a quiet sentence, on as
/// many lines as it needs, with the letters the rule is about bold and in the
/// text's own ink. No mark and no colour: many rules stand under each other.
///
/// Laid out once, then drawn word by word, at rest or on the way into the
/// sentence of the rule's stage.
@immutable
class ExampleLine {
  const ExampleLine._({
    required this.plain,
    required this.bold,
    required this.words,
    required this.size,
  });

  factory ExampleLine.of(
    RuleExample example, {
    required double room,
    required TextTheme text,
    required TextScaler scaler,
  }) {
    final style = styleOf(text);
    final plain = _measure(style, scaler);
    final bold = _measure(style.copyWith(fontWeight: FontWeight.w700), scaler);
    final words = <PlacedExampleWord>[];
    var left = 0.0, top = 0.0, wide = 0.0;
    for (final word in example.words) {
      final runs = _runs(word, plain, bold);
      final width = runs.last.left + runs.last.width;
      if (left > 0 && left + width > room + 0.01) {
        left = 0;
        top += bold.height;
      }
      words.add(
        PlacedExampleWord(
          word: word,
          at: Offset(left, top),
          width: width,
          runs: runs,
        ),
      );
      wide = wide < left + width ? left + width : wide;
      left += width + plain.space;
    }
    return ExampleLine._(
      plain: plain,
      bold: bold,
      words: List.unmodifiable(words),
      size: Size(wide, top + bold.height),
    );
  }

  final StageMeasure plain, bold;

  /// By their places in the sentence.
  final List<PlacedExampleWord> words;
  final Size size;

  /// How big its letters are on the screen.
  double get letters => bold.scaler.scale(bold.style.fontSize!);

  static TextStyle styleOf(TextTheme text) =>
      text.bodyMedium!.copyWith(fontWeight: FontWeight.w400);

  static final _kept = <(TextStyle, TextScaler), StageMeasure>{};

  static StageMeasure _measure(TextStyle style, TextScaler scaler) {
    if (_kept.length > 40) _kept.clear();
    return _kept[(style, scaler)] ??= StageMeasure(
      style: style,
      scaler: scaler,
    );
  }

  /// Two weights in one word: each stretch as wide as it is by itself.
  static List<ExampleRun> _runs(
    ExampleWord word,
    StageMeasure plain,
    StageMeasure bold,
  ) {
    final text = word.text;
    final cuts = {
      0,
      text.length,
      for (final range in word.lit) ...[range.from, range.to],
    }.toList()..sort();
    final runs = <ExampleRun>[];
    var left = 0.0;
    for (var i = 0; i + 1 < cuts.length; i++) {
      final part = text.substring(cuts[i], cuts[i + 1]);
      final lit = word.lit.any((r) => cuts[i] >= r.from && cuts[i] < r.to);
      final width = (lit ? bold : plain).width(part);
      runs.add((text: part, left: left, width: width, lit: lit));
      left += width;
    }
    return runs;
  }

  static final _texts = LaidText(most: 400);

  /// Draws [word] with its top left corner at [at], [scale] times as large
  /// from that corner, [opacity] of it.
  void paint(
    Canvas canvas,
    PlacedExampleWord word,
    Offset at,
    ExampleInk ink, {
    double scale = 1,
    double opacity = 1,
  }) {
    final seen = LaidText.step(opacity);
    if (seen <= 0) return;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(scale);
    for (final run in word.runs) {
      final measure = run.lit ? bold : plain;
      final color = run.lit ? ink.lit : ink.plain;
      _texts
          .of(
            run.text,
            measure.style.copyWith(
              color: color.withValues(alpha: color.a * seen),
            ),
            measure.scaler,
          )
          .paint(canvas, Offset(run.left, 0));
    }
    canvas.restore();
  }
}

/// The colours of an example.
@immutable
class ExampleInk {
  const ExampleInk({required this.plain, required this.lit});

  factory ExampleInk.of(BuildContext context) => ExampleInk(
    plain: context.colors.onSurfaceVariant,
    lit: context.colors.onSurface,
  );

  final Color plain, lit;

  @override
  bool operator ==(Object other) =>
      other is ExampleInk && other.plain == plain && other.lit == lit;

  @override
  int get hashCode => Object.hash(plain, lit);
}

/// An example where it stands. [shown] false: its words are on their way
/// between here and the rule's stage, and somebody else draws them.
class ExampleView extends StatelessWidget {
  const ExampleView(this.line, {super.key, this.shown = true});

  final ExampleLine line;
  final bool shown;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: line.size,
    painter: _ExamplePainter(line, ExampleInk.of(context), shown: shown),
  );
}

class _ExamplePainter extends CustomPainter {
  const _ExamplePainter(this.line, this.ink, {required this.shown});

  final ExampleLine line;
  final ExampleInk ink;
  final bool shown;

  @override
  void paint(Canvas canvas, Size size) {
    if (!shown) return;
    for (final word in line.words) {
      line.paint(canvas, word, word.at, ink);
    }
  }

  @override
  bool shouldRepaint(_ExamplePainter old) =>
      !identical(old.line, line) || old.ink != ink || old.shown != shown;
}
