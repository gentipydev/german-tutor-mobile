import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../../grammar/scene.dart';

/// Measures words in the stage's own style, each once.
class StageMeasure {
  StageMeasure({required this.style, this.scaler = TextScaler.noScaling});

  /// The sentence's style (its size and weight; the colour doesn't matter).
  final TextStyle style;
  final TextScaler scaler;

  final _widths = <String, double>{};

  double width(String text) => text.isEmpty
      ? 0
      : _widths.putIfAbsent(text, () => _painted(text, (p) => p.width));

  /// Where letter [at] of [word] starts, from the word's left edge.
  double before(String word, int at) => width(word.substring(0, at));

  /// How tall a line of words is.
  late final double height = _painted('Ag', (p) => p.height);

  /// What a space puts between two words.
  late final double space = math.max(4, width('a b') - width('a') - width('b'));

  T _painted<T>(String text, T Function(TextPainter painter) read) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final value = read(painter);
    painter.dispose();
    return value;
  }
}

/// A word where it stands: its box, from the stage's top left corner.
@immutable
class PlacedWord {
  const PlacedWord(this.word, this.rect, this.line);

  final SceneWord word;
  final Rect rect;
  final int line;

  String get id => word.id;
  String get text => word.text;
}

/// A sentence where it stands.
@immutable
class PlacedFrame {
  PlacedFrame(this.words, this.show, {List<List<int>>? whole})
    : whole =
          whole ??
          [
            for (var i = 0; i < words.length; i++) [i],
          ],
      _byId = {for (final (i, w) in words.indexed) w.id: i};

  final List<PlacedWord> words;
  final RuleShow? show;

  /// The sentence's words as it is read, by their parts in [words]
  /// ([SceneFrame.whole]): what a sign counts.
  final List<List<int>> whole;
  final Map<String, int> _byId;

  PlacedWord? operator [](String id) => switch (_byId[id]) {
    final i? => words[i],
    null => null,
  };

  int indexOf(String id) => _byId[id] ?? -1;
}

/// Every state of a scene laid out in one room, so that going from one to
/// another moves only what the rule moves.
///
/// The sentence breaks into lines where it has to, all of them from the left
/// edge. With a [pin] the word of that id stands at the same place in every
/// state, the words before it ending where it begins ("Ich gehe", "Heute
/// gehe": the verb doesn't move); where that would be too wide for a line,
/// the pin is let go.
@immutable
class StageLayout {
  const StageLayout._(this.frames, this.size, this.pinned);

  factory StageLayout.of(
    List<SceneFrame> frames, {
    required StageMeasure measure,
    required double maxWidth,
    String? pin,
  }) {
    final under = underFor(frames.map((f) => f.show?.sign));
    final step = measure.height + under * measure.scaler.scale(1);
    final lines = [for (final f in frames) _lines(f, measure, maxWidth)];

    // Where the pinned word would have to stand for every state to fit.
    double? pinAt;
    if (pin != null) {
      var before = 0.0, after = 0.0, first = true;
      for (final (n, f) in frames.indexed) {
        final at = f.indexOf(pin);
        final last = lines[n].length > 1 ? lines[n][1] : f.words.length;
        if (at < 0 || at >= last) {
          first = false;
          break;
        }
        before = math.max(before, _before(f, at, measure));
        after = math.max(after, _width(f, at, last, measure));
      }
      if (first && before + after <= maxWidth + 0.01) pinAt = before;
    }

    var width = 0.0, rows = 1;
    final placed = <PlacedFrame>[];
    for (final (n, f) in frames.indexed) {
      final starts = lines[n];
      rows = math.max(rows, starts.length);
      final words = <PlacedWord>[];
      for (final (line, from) in starts.indexed) {
        final to = line + 1 < starts.length ? starts[line + 1] : f.words.length;
        var left = 0.0;
        if (line == 0 && pinAt != null) {
          left = pinAt - _before(f, f.indexOf(pin!), measure);
        }
        for (var i = from; i < to; i++) {
          final w = measure.width(f.words[i].text);
          words.add(
            PlacedWord(
              f.words[i],
              Rect.fromLTWH(left, line * step, w, measure.height),
              line,
            ),
          );
          left += w;
          width = math.max(width, left);
          left += _gap(f, i, measure);
        }
      }
      placed.add(PlacedFrame(words, f.show, whole: f.whole));
    }
    return StageLayout._(
      List.unmodifiable(placed),
      Size(width.ceilToDouble(), (rows * step).ceilToDouble()),
      pinAt != null,
    );
  }

  final List<PlacedFrame> frames;

  /// The room every state fits in.
  final Size size;

  /// Whether the pinned word stands still.
  final bool pinned;

  /// The room kept under each line: for a line, a bracket or a tag, or only
  /// a breath between two lines.
  static double underFor(Iterable<RuleSign?> signs) =>
      signs.any(
        (s) =>
            s == RuleSign.link || s == RuleSign.bracket || s == RuleSign.place,
      )
      ? 22
      : 8;

  /// The word each line of [frame] starts with; what is written together
  /// stays together.
  static List<int> _lines(SceneFrame frame, StageMeasure measure, double max) {
    final starts = [0];
    var width = 0.0;
    for (final parts in frame.whole) {
      final w = _width(frame, parts.first, parts.last + 1, measure);
      if (parts.first > starts.last && width + measure.space + w > max + 0.01) {
        starts.add(parts.first);
        width = w;
      } else {
        width += (parts.first == starts.last ? 0 : measure.space) + w;
      }
    }
    return starts;
  }

  /// Between word [i] and the one after it.
  static double _gap(SceneFrame f, int i, StageMeasure measure) =>
      f.words[i].joins ? 0 : measure.space;

  /// The width of words [from] to [to] (not included), side by side.
  static double _width(SceneFrame f, int from, int to, StageMeasure measure) {
    var width = 0.0;
    for (var i = from; i < to; i++) {
      width += measure.width(f.words[i].text);
      if (i + 1 < to) width += _gap(f, i, measure);
    }
    return width;
  }

  /// How far word [at] of a line starts from the line's left edge.
  static double _before(SceneFrame f, int at, StageMeasure measure) =>
      at == 0 ? 0 : _width(f, 0, at, measure) + _gap(f, at - 1, measure);
}
