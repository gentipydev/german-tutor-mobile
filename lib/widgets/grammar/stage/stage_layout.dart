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
  final _starts = <String, List<double>>{}, _places = <String, List<double>>{};

  double width(String text) => text.isEmpty
      ? 0
      : _widths.putIfAbsent(text, () => _painted(text, (p) => p.width));

  /// Where letter [at] of [word] starts, from the word's left edge.
  double before(String word, int at) => (_starts[word] ??= [
    for (var i = 0; i <= word.length; i++) width(word.substring(0, i)),
  ])[at];

  /// The same, to a hair: some pairs of letters, as "fe", stand closer together
  /// than each of them alone. So a word can be put together out of pieces.
  double placeOf(String word, int at) => at == word.length
      ? width(word)
      : (_places[word] ??= _painted(word, (p) {
          double? left(int i) => p
              .getBoxesForSelection(
                TextSelection(baseOffset: i, extentOffset: i + 1),
              )
              .firstOrNull
              ?.left;
          return [
            for (var i = 0; i < word.length; i++) left(i) ?? before(word, i),
          ];
        }))[at];

  /// How tall a line of words is, and how far down it their letters stand.
  /// (They are painted at whole points, wherever their style would have them.)
  late final double height = _painted('Ag', (p) => p.height);
  late final double baseline = _painted(
    'Ag',
    (p) => p
        .computeDistanceToActualBaseline(TextBaseline.alphabetic)
        .roundToDouble(),
  );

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

/// A letter at one moment: where it is, from its word's top left corner, how
/// much of it shows, and how far it has the ink of the mark behind it.
typedef StageLetter = ({Offset at, double seen, double lit});

/// A soft mark behind some of a word's letters, from the word's left edge.
/// [article]: in that article's colour; null: the accent's.
typedef StageMark = ({
  double left,
  double right,
  double strength,
  String? article,
});

/// A word where it stands: its box, from the stage's top left corner.
@immutable
class PlacedWord {
  const PlacedWord(
    this.word,
    this.rect,
    this.line, {
    this.up = 0,
    this.letters,
    this.marks,
    this.own,
  });

  final SceneWord word;

  /// Its place on its line, also while it is lifted off it.
  final Rect rect;
  final int line;

  /// For a word caught in the air: how high it is, as a share of the whole
  /// lift; negative over its line, positive under it.
  final double up;

  /// For a word caught on its way: its letters one by one, and its marks.
  /// Null: it stands as it is written, marked as its sentence's sign says.
  final List<StageLetter>? letters;
  final List<StageMark>? marks;

  /// What it is measured with where it stands in another weight than the rest:
  /// the learner's own word, in bold.
  final StageMeasure? own;

  String get id => word.id;
  String get text => word.text;
}

/// A sentence where it stands.
@immutable
class PlacedFrame {
  PlacedFrame(this.words, this.show, {List<List<int>>? whole, this.pin})
    : whole =
          whole ??
          [
            for (var i = 0; i < words.length; i++) [i],
          ],
      _byId = {for (final (i, w) in words.indexed) w.id: i};

  final List<PlacedWord> words;
  final RuleShow? show;

  /// The word (its id) that shall rather stay than move, when others have to
  /// pass.
  final String? pin;

  /// The sentence's words as it is read, by their parts in [words]
  /// ([SceneFrame.whole]): what a sign counts.
  final List<List<int>> whole;
  final Map<String, int> _byId;

  PlacedWord? operator [](String id) => switch (_byId[id]) {
    final i? => words[i],
    null => null,
  };

  int indexOf(String id) => _byId[id] ?? -1;

  /// The words (their ids) its sign is about.
  Set<String> get signed => {
    for (final shown in show?.words ?? const <ShownWord>[])
      if (shown.at < whole.length)
        for (final part in whole[shown.at]) words[part].id,
  };
}

/// Every state of a scene laid out in one room, so that going from one to
/// another moves only what the rule moves.
///
/// The sentence breaks into lines where it has to, all of them from the left
/// edge. With a [pin] the word of that id stands at the same place in every
/// state, the words before it ending where it begins ("Ich gehe", "Heute
/// gehe": the verb doesn't move); where that would be too wide for a line,
/// the pin is let go.
///
/// Where the states' words travel ([StageLayout.of], `clauses`), what follows
/// a comma has a line of its own, and a main clause alone stands on that line
/// from the start: "Ich bin müde." is where "weil ich müde bin." will be.
@immutable
class StageLayout {
  const StageLayout._(this.frames, this.size, this.pinned);

  /// [below]: the room under each line, where it isn't the signs' to say;
  /// [above]: some over the first one. [clauses]: a new line after a comma.
  factory StageLayout.of(
    List<SceneFrame> frames, {
    required StageMeasure measure,
    required double maxWidth,
    String? pin,
    double? below,
    double above = 0,
    bool clauses = false,
  }) {
    final under = below ?? underFor(frames.map((f) => f.show?.sign));
    final step = measure.height + under * measure.scaler.scale(1);
    final lines = [
      for (final f in frames) _lines(f, measure, maxWidth, clauses: clauses),
    ];
    final top = clauses
        ? _topLines(frames, lines)
        : List.filled(lines.length, 0);

    // Where the pinned word would have to stand for every state to fit.
    double? pinAt;
    if (pin != null && top.every((line) => line == 0)) {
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
      rows = math.max(rows, top[n] + starts.length);
      final words = <PlacedWord>[];
      for (final (row, from) in starts.indexed) {
        final line = top[n] + row;
        final to = row + 1 < starts.length ? starts[row + 1] : f.words.length;
        var left = 0.0;
        if (pinAt != null) {
          // (The lines under the pinned one begin where it does, if they can.)
          left = pinAt - _before(f, f.indexOf(pin!), measure);
          if (row > 0) {
            final room = maxWidth - _width(f, from, to, measure);
            left = math.max(0, math.min(left, room));
          }
        }
        for (var i = from; i < to; i++) {
          final w = measure.width(f.words[i].text);
          words.add(
            PlacedWord(
              f.words[i],
              Rect.fromLTWH(left, above + line * step, w, measure.height),
              line,
            ),
          );
          left += w;
          width = math.max(width, left);
          left += _gap(f, i, measure);
        }
      }
      placed.add(PlacedFrame(words, f.show, whole: f.whole, pin: pin));
    }
    return StageLayout._(
      List.unmodifiable(placed),
      Size(width.ceilToDouble(), (above + rows * step).ceilToDouble()),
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
      ? underLine
      : 8;

  /// Enough for a line, a bracket or a tag, and for a word that passes under
  /// the others.
  static const underLine = 22.0;

  /// The line each state begins on: 0; but among sentences of two clauses a
  /// main clause alone begins where their second one does.
  static List<int> _topLines(List<SceneFrame> frames, List<List<int>> lines) {
    final second = [
      for (final (n, f) in frames.indexed)
        switch (f.words.indexWhere((w) => w.text.endsWith(','))) {
          final comma when comma >= 0 && comma + 1 < f.words.length =>
            lines[n].indexOf(comma + 1),
          _ => null,
        },
    ];
    final least = second.nonNulls.fold<int?>(
      null,
      (least, line) => least == null || line < least ? line : least,
    );
    return [for (final line in second) line == null ? least ?? 0 : 0];
  }

  /// The word each line of [frame] starts with; what is written together
  /// stays together. [clauses]: what follows a comma has a line of its own.
  static List<int> _lines(
    SceneFrame frame,
    StageMeasure measure,
    double max, {
    required bool clauses,
  }) {
    final starts = [0];
    var width = 0.0;
    for (final parts in frame.whole) {
      final w = _width(frame, parts.first, parts.last + 1, measure);
      final gap = measure.space;
      final clause =
          clauses &&
          parts.first > 0 &&
          frame.words[parts.first - 1].text.endsWith(',');
      if (parts.first > starts.last &&
          (clause || width + gap + w > max + 0.01)) {
        starts.add(parts.first);
        width = w;
      } else {
        width += (parts.first == starts.last ? 0 : gap) + w;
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
