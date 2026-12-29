import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../placement/placement_items.dart';
import '../grammar/stage/stage_layout.dart';
import 'answer_pill.dart';
import 'exercise_metrics.dart';

/// A sentence with gaps on an exercise's paper (2026-12-23), laid out piece by
/// piece: its own words in plain weight, the learner's in bold on their pills.
///
/// It is as big as it can be at two lines, with the widest answers in its
/// gaps. With those its lines are broken, once: no word changes its line when
/// an answer lands, whichever it is. A sentence to build is broken where any
/// order of its tiles fits. The lines begin at the left edge.
class ExerciseFlow {
  ExerciseFlow._(
    this._units,
    this._starts, {
    required this.plain,
    required this.bold,
    required this.size,
    required this.width,
    required this.words,
    required this.slots,
    required this.centred,
    required this.hangs,
    required this.beside,
  });

  /// [sentence] with `___` for each gap; [answers]: all that can go in there.
  /// [width]: a line's room. [sizes]: how big it may be, [lines]: at how many
  /// lines; [larger]: and beyond that ([ExerciseMetrics.larger]). [centred]: a word alone, in the middle. [hangs]: its rule draws a
  /// line or a tag under it, once it is answered.
  factory ExerciseFlow.of(
    String sentence,
    List<String> answers, {
    required TextStyle Function(double size) plain,
    required TextStyle Function(double size) bold,
    required TextScaler scaler,
    required double width,
    List<double> sizes = ExerciseMetrics.sentence,
    List<double> larger = const [],
    int lines = ExerciseMetrics.lines,
    bool centred = false,
    bool hangs = false,
  }) {
    // Only the plain space breaks: "aus Berlin" is written with a non-breaking
    // one and stays together.
    final units = <List<FlowPart>>[];
    final words = <String>[];
    var slots = 0;
    for (final chunk in sentence.split(' ')) {
      if (chunk.isEmpty) continue;
      final parts = <FlowPart>[];
      for (final (i, piece) in chunk.split(PlacementItem.slot).indexed) {
        if (i > 0) parts.add((word: null, slot: slots++));
        if (piece.isEmpty) continue;
        parts.add((word: words.length, slot: null));
        words.add(piece);
      }
      units.add(parts);
    }

    ExerciseFlow at(double size, [double beside = AnswerPill.seated]) {
      final measures = (
        plain: StageMeasure(style: plain(size), scaler: scaler),
        bold: StageMeasure(style: bold(size), scaler: scaler),
      );
      final widest = [
        for (final a in answers)
          math.max(rest, measures.bold.width(a) + 2 * beside),
      ]..sort((a, b) => b.compareTo(a));
      final starts = _wrap(units, words, widest, measures.plain, width);
      return ExerciseFlow._(
        units,
        starts,
        plain: measures.plain,
        bold: measures.bold,
        size: size,
        width: width,
        words: words,
        slots: slots,
        centred: centred,
        hangs: hangs,
        beside: beside,
      ).._widest = widest;
    }

    for (final size in sizes) {
      final flow = at(size);
      if (!flow._fits || flow.lines > lines) continue;
      return size < sizes.first
          ? flow
          : ExerciseMetrics.grown(
              flow,
              larger,
              at: at,
              lines: (flow) => flow._fits ? flow.lines : null,
            );
    }
    // Else at the least, over three lines: with its pills a little narrower or,
    // with large text, a little smaller, if that is all it takes.
    final least = at(sizes.last);
    if (least._fits && least.lines <= ExerciseMetrics.mostLines) return least;
    // (If not, the one with the fewest lines.)
    var fewest = least;
    if (sizes.last <= ExerciseMetrics.sentence.last) {
      for (final flow in [
        at(sizes.last, AnswerPill.snug),
        for (final size in ExerciseMetrics.belowLeast(scaler)) ...[
          at(size),
          at(size, AnswerPill.snug),
        ],
      ]) {
        if (!flow._fits) continue;
        if (flow.lines <= ExerciseMetrics.mostLines) return flow;
        if (!fewest._fits || flow.lines < fewest.lines) fewest = flow;
      }
    }
    // (A word that is wider than the paper, with large text on a small phone,
    // is all that makes a sentence smaller than that.)
    var flow = fewest;
    for (final size in const [18.0, 16.0, 14.0, 12.0]) {
      if (flow._fits) break;
      flow = at(size);
    }
    return flow;
  }

  /// An empty gap's width.
  static const rest = 64.0;

  /// More room beside a gap than a space gives.
  static const _apart = 3.0;

  /// Between a gap and the full stop written straight after it.
  static const glue = 1.0;

  /// Around a word's letters on its pill in the sentence, and between two
  /// lines of pills, where a sign may draw its line ([under]): at 24 pt a pill
  /// is 42 high, and a line 52 or 58.
  static const around = 9.6, between = 10.0, under = 16.0;
  double get _scale => math.max(1, plain.scaler.scale(1));

  /// How the sentence's own words are measured, and the learner's.
  final StageMeasure plain, bold;

  /// How big it is set.
  final double size;

  /// A line's room.
  final double width;
  final bool centred, hangs;

  /// Beside a word on its pill.
  final double beside;

  /// The sentence's words, in order (punctuation with them).
  final List<String> words;
  final int slots;

  /// Its pieces that never break: a word, a gap, or a gap with what is written
  /// straight after it.
  final List<List<FlowPart>> _units;

  /// The unit each line starts with.
  final List<int> _starts;
  late final List<double> _widest;

  int get lines => _starts.length;
  double get slotHeight => (plain.height + around * _scale).ceilToDouble();
  double get pitch => slotHeight + (hangs ? under : between) * _scale;

  /// The lines, and under the last one the room for what hangs there: between
  /// two lines there is enough.
  double get height => lines * pitch + (hangs ? _tail * _scale : 0);
  static const _tail = 6.0;

  /// How wide [answer]'s pill is in the sentence.
  double widthOf(String answer) => bold.width(answer) + 2 * beside;

  static double _space(
    List<FlowPart> a,
    List<FlowPart> b,
    StageMeasure plain,
  ) => plain.space + (a.last.slot != null || b.first.slot != null ? _apart : 0);

  static double _wide(
    List<FlowPart> unit,
    List<String> words,
    double Function(int slot) slotOf,
    StageMeasure plain,
  ) {
    var width = glue * (unit.length - 1);
    for (final part in unit) {
      width += switch (part.slot) {
        final slot? => slotOf(slot),
        null => plain.width(words[part.word!]),
      };
    }
    return width;
  }

  /// The lines, broken where the [widest] answers that could meet on one still
  /// fit.
  static List<int> _wrap(
    List<List<FlowPart>> units,
    List<String> words,
    List<double> widest,
    StageMeasure plain,
    double max,
  ) {
    final starts = [0];
    var width = 0.0, gaps = 0;
    double held(int n) => n < widest.length ? widest[n] : widest.last;
    for (final (i, unit) in units.indexed) {
      double needs(int before) {
        var n = before;
        return _wide(unit, words, (_) => held(n++), plain);
      }

      final own = unit.where((p) => p.slot != null).length;
      final space = i == 0 ? 0.0 : _space(units[i - 1], unit, plain);
      if (i > starts.last && width + space + needs(gaps) > max + 0.01) {
        starts.add(i);
        width = needs(0);
        gaps = own;
      } else {
        width += (i == starts.last ? 0 : space) + needs(gaps);
        gaps += own;
      }
    }
    return starts;
  }

  /// Whether no single piece is wider than the paper.
  bool get _fits => _units.every(
    (unit) => _wide(unit, words, (_) => _widest.first, plain) <= width + 0.01,
  );

  /// Where the letters of [part] from [from] to [to] stand, of those that are
  /// its own.
  Rect boxOf(FlowLetters part, int from, int to) {
    final run = part.run;
    final measure = run.card ? bold : plain;
    // A pill's word stands in its middle; the sentence's own where it is.
    final left = run.card
        ? run.rect.center.dx - measure.width(run.text) / 2
        : run.rect.left;
    final middle = run.rect.center.dy, half = measure.height / 2;
    return Rect.fromLTRB(
      left + measure.before(run.text, part.from + from),
      middle - half,
      left + measure.before(run.text, part.from + to),
      middle + half,
    );
  }

  /// The sentence with [fills] in its gaps; null: an empty one. [on]: the words on
  /// whose pills they stand meanwhile, where those are still in them.
  FlowLayout layout(List<String?> fills, {List<String?>? on}) {
    assert(fills.length == slots);
    double slotOf(int slot) => switch ((on ?? fills)[slot]) {
      final fill? => widthOf(fill),
      null => rest,
    };
    final wordRects = List.filled(words.length, Rect.zero);
    final slotRects = List.filled(slots, Rect.zero);
    final runs = <FlowRun>[];
    for (final (line, from) in _starts.indexed) {
      final to = line + 1 < _starts.length ? _starts[line + 1] : _units.length;
      var all = 0.0;
      for (var i = from; i < to; i++) {
        if (i > from) all += _space(_units[i - 1], _units[i], plain);
        all += _wide(_units[i], words, slotOf, plain);
      }
      var left = centred ? (width - all) / 2 : 0.0;
      final middle = (line + 0.5) * pitch;
      for (var i = from; i < to; i++) {
        if (i > from) left += _space(_units[i - 1], _units[i], plain);
        for (final (n, part) in _units[i].indexed) {
          if (n > 0) left += glue;
          final slot = part.slot;
          final wide = slot == null
              ? plain.width(words[part.word!])
              : slotOf(slot);
          final rect = Rect.fromCenter(
            center: Offset(left + wide / 2, middle),
            width: wide,
            height: slot == null ? plain.height : slotHeight,
          );
          slot == null ? wordRects[part.word!] = rect : slotRects[slot] = rect;
          runs.add(
            FlowRun(
              slot == null ? words[part.word!] : fills[slot] ?? '',
              rect,
              line: line,
              glued: n > 0,
              card: slot != null,
            ),
          );
          left += wide;
        }
      }
    }
    return FlowLayout(words: wordRects, slots: slotRects, runs: runs);
  }
}

/// A word of the sentence, or one of its gaps.
typedef FlowPart = ({int? word, int? slot});

/// Where a sentence's pieces are, from its first line's top left corner.
@immutable
class FlowLayout {
  const FlowLayout({
    required this.words,
    required this.slots,
    required this.runs,
  });

  /// One per word of [ExerciseFlow.words]: its letters' box.
  final List<Rect> words;

  /// One per gap: its pill's box.
  final List<Rect> slots;

  /// Its letters from the first to the last, the learner's own among them.
  final List<FlowRun> runs;

  /// Its words as they are read, each letter by letter: a card can hold several,
  /// and one can be a card and what is written after it.
  List<List<FlowLetters>> get read {
    final words = <List<FlowLetters>>[];
    for (final run in runs) {
      var open = run.glued;
      for (final m in RegExp(r'\s+|\S+').allMatches(run.text)) {
        if (m.group(0)!.trim().isEmpty) {
          open = false;
          continue;
        }
        final letters = FlowLetters(run, m.start, m.end);
        if (open && words.isNotEmpty) {
          words.last.add(letters);
        } else {
          words.add([letters]);
        }
        open = true;
      }
    }
    return words;
  }
}

/// A word of the sentence as it is read, or a part of one: letters of one
/// [run].
@immutable
class FlowLetters {
  const FlowLetters(this.run, this.from, this.to);

  final FlowRun run;
  final int from, to;

  String get text => run.text.substring(from, to);
}

/// Letters of a sentence where they stand: a word of its own, or a [card] in
/// one of its gaps.
@immutable
class FlowRun {
  const FlowRun(
    this.text,
    this.rect, {
    required this.line,
    required this.glued,
    this.card = false,
  });

  final String text;
  final Rect rect;
  final int line;

  /// Written straight after the run before it, without a space.
  final bool glued;
  final bool card;
}
