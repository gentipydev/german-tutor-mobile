import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../../grammar/scene.dart';
import '../../../grammar/showcase.dart';
import '../../../grammar/word_change.dart' show LetterRange;
import '../stage/stage_layout.dart';

/// How much of [text] is the word itself: all but the punctuation at its end.
int bareLength(String text) {
  var end = text.length;
  while (end > 0 && '.,!?…'.contains(text[end - 1])) {
    end--;
  }
  return end;
}

/// A word of the sentence where it stands, as it is read: "anrufen" is one,
/// though it is made of two parts that travel by themselves.
@immutable
class StandingWord {
  const StandingWord({
    required this.at,
    required this.text,
    required this.box,
    required this.line,
    required this.gap,
    required this.lit,
    required this.given,
    required this.parts,
    this.article,
    this.tag,
  });

  /// Its place in the sentence.
  final int at;
  final String text;

  /// From the sentence's top left corner, its punctuation too.
  final Rect box;
  final int line;

  /// Between the word and its punctuation, where the edge of its tile runs.
  final double gap;

  /// Which of its letters the rule lights, and in whose colour.
  final List<LetterRange> lit;
  final String? article;

  /// What stands under it ("2", "Ende").
  final String? tag;

  /// It came from the key: it stands on a tile.
  final bool given;

  /// Its parts, by their ids.
  final List<String> parts;

  bool get shown => lit.isNotEmpty;

  /// The whole word lights, in no article's colour.
  bool get litWhole =>
      article == null &&
      lit.length == 1 &&
      lit.first.from == 0 &&
      lit.first.to >= bareLength(text);
}

/// A part of a word that travels by itself; mostly the word.
@immutable
class StandingPart {
  const StandingPart({
    required this.id,
    required this.text,
    required this.word,
    required this.from,
    required this.box,
    required this.gap,
  });

  final String id, text;
  final StandingWord word;

  /// Its first letter's place in the word.
  final int from;
  final Rect box;
  final double gap;

  bool get given => word.given;

  /// Whether one of its letters lights.
  bool get lit =>
      word.lit.any((r) => r.from < from + text.length && r.to > from);

  bool lights(int letter) =>
      word.lit.any((r) => from + letter >= r.from && from + letter < r.to);
}

/// The tile round words that came from the key and stand side by side.
typedef GivenTile = ({Rect box, List<int> words});

/// One state's sentence where it stands.
class StandingSentence {
  StandingSentence(this.words, this.tiles, this._parts);

  final List<StandingWord> words;
  final List<GivenTile> tiles;
  final Map<String, StandingPart> _parts;

  StandingPart? operator [](String id) => _parts[id];
  Iterable<StandingPart> get parts => _parts.values;
}

/// Every state of a rule's sentence, laid out for its showcase
/// (2026-12-23): as large as it can be, and as large in all of them.
///
/// - One line at 32 down to 22 pt; if that is too wide for one of the states,
///   two at 30 down to 20. (`most`: none larger than that.)
/// - After a comma, or a full stop in the middle, a new line; a state that has
///   none stands on the second one from the start, where its words will be.
/// - Words from the key stand on a tile, with room for its edge.
/// - On one line a pinned word stands at the same place in every state. The
///   block as a whole stands in the middle, and its left edge never moves.
@immutable
class SentenceLayout {
  const SentenceLayout._({
    required this.measure,
    required this.states,
    required this.lines,
    required this.row,
    required this.foot,
    required this.width,
    required this.pin,
  });

  factory SentenceLayout.of(
    RuleScene scene,
    RuleCast cast, {
    required TextStyle style,
    required TextScaler scaler,
    required double width,
    double? most,
  }) {
    final breaks = scene.frames.any((f) {
      final words = sentenceWords(f.text);
      return words.indexed.any((w) => _breaks(w.$2) && w.$1 + 1 < words.length);
    });
    late StageMeasure measure;
    late List<_Laid> laid;
    for (final (size, rows) in _tries(scaler, most)) {
      measure = StageMeasure(
        style: style.copyWith(fontSize: size, height: lineHeight),
        scaler: scaler,
      );
      laid = [
        for (final (i, f) in scene.frames.indexed)
          _Laid(f, cast.states[i], measure, width, breaks: breaks),
      ];
      if (laid.every((l) => l.lines <= rows && l.right <= width + 0.01)) break;
    }
    final lines = laid.map((l) => l.lines).reduce(math.max);
    // (Two lines have one left edge; a word doesn't push its own line off it.)
    if (scene.pin case final pin? when lines == 1) {
      _alignPin(laid, pin, measure, width);
    }

    // (The sentence is centred as a block, all states alike.)
    final right = laid.map((l) => l.right).reduce(math.max);
    final left = math.max(0.0, (width - right) / 2);
    final row = measure.height + _under(measure, laid);
    // (Where room is short, and nothing is ever drawn under the last line.)
    final bare = most != null && !laid.any((l) => l.draws(lines - 1));
    return SentenceLayout._(
      measure: measure,
      states: [for (final l in laid) l.place(left, row)],
      lines: lines,
      row: row,
      foot: bare ? 8 : row - measure.height,
      width: width,
      pin: scene.pin,
    );
  }

  /// The sentence's own style, laid out; what is over it, under it and
  /// between its lines is said in its size.
  final StageMeasure measure;
  final List<StandingSentence> states;
  final int lines;

  /// From one line's top to the next one's: with room under each for a line, a
  /// bracket or a tag, and for a word that waits over the second one.
  final double row;

  /// The room under the last line.
  final double foot;
  final double width;

  /// The word (its id) that shall rather stay than move.
  final String? pin;

  double get height => (lines - 1) * row + measure.height + foot;

  /// Where the words stand in [state] that come back to its key ([form]): the
  /// left end of their line's middle.
  Offset formAt(int state, List<String> form) {
    final words = states[state].words;
    String plain(String w) => bareWord(w.replaceAll(RegExp(r'[\[\]]'), ''));
    final first = form.where((w) => w != '…').map(plain).firstOrNull;
    return (words.where((w) => bareWord(w.text) == first).firstOrNull ??
            words.first)
        .box
        .centerLeft;
  }

  double topOf(int line) => line * row;

  /// How big its letters are on the screen.
  double get size => measure.scaler.scale(measure.style.fontSize!);

  static const lineHeight = 1.35;

  /// A tile reaches this far past its words, to the sides, over and under.
  static const pad = 7.0, padOver = 2.0;

  /// The least between two words.
  static const space = 6.0;

  static double spaceOf(StageMeasure measure) => math.max(space, measure.space);

  static const _one = [
    32.0, 31.0, 30.0, 29.0, 28.0, 27.0, 26.0, 25.0, 24.0, //
    23.0, 22.0,
  ];
  static const _two = [30.0, 28.0, 26.0, 24.0, 22.0, 21.0, 20.0];

  /// The sizes to try, each with how many lines it may take. With large text
  /// on a small phone also smaller ones, which on the screen are still larger
  /// than the least is without; then a third line. [most]: none larger, and
  /// as many lines as it takes.
  static Iterable<(double, int)> _tries(
    TextScaler scaler, [
    double? most,
  ]) sync* {
    if (most != null) {
      for (final size in const [..._two, 18.0, 16.0, 14.0, 12.0]) {
        if (size <= most) yield (size, 9);
      }
      return;
    }
    for (final size in _one) {
      yield (size, 1);
    }
    for (final size in _two) {
      yield (size, 2);
    }
    final small = [
      for (final size in const [18.0, 16.0, 14.0, 12.0])
        if (scaler.scale(size) >= _two.last) size,
    ];
    for (final size in small) {
      yield (size, 2);
    }
    for (final lines in const [3, 4]) {
      for (final size in [_two.last, ...small]) {
        yield (size, lines);
      }
    }
  }

  static double _under(StageMeasure measure, List<_Laid> laid) {
    final lines = measure.style.fontSize! > 24 ? 28.0 : 25.0;
    final tags = laid.any((l) => l.words.any((w) => w.tag != null));
    return math.max(
      tags
          ? tagOver +
                measure.scaler.scale(tagSizeAt(measure.style.fontSize!)) * 1.2 +
                4
          : lines,
      math.max(lines, 0.68 * measure.height),
    );
  }

  /// The letters of a tag under words in [size], and the room between them.
  static double tagSizeAt(double size) => math.min(15, 0.75 * size);
  static const tagOver = 3.0;

  static bool _breaks(String word) => RegExp(r'[,.!?]$').hasMatch(word);

  /// Lines the pinned word up, where it stands on the same line in every state
  /// and all of them still fit.
  static void _alignPin(
    List<_Laid> laid,
    String pin,
    StageMeasure measure,
    double width,
  ) {
    final at = [for (final l in laid) l.leftOf(pin)];
    if (at.any((a) => a == null)) return;
    final line = at.first!.line;
    if (at.any((a) => a!.line != line)) return;
    final most = at.map((a) => a!.left).reduce(math.max);
    for (final (i, l) in laid.indexed) {
      final by = most - at[i]!.left;
      if (l.rightOf(line) + by <= width) l.shift(line, by);
    }
  }
}

/// A word on its way to being placed.
class _LaidWord {
  _LaidWord(this.at, this.text, this.width);

  final int at;
  final String text;
  final double width;
  double left = 0, gap = 0;
  int line = 0;
  List<LetterRange> lit = const [];
  String? article, tag;
  bool given = false;

  double get right => left + width + gap;
}

/// One state being laid out from the left edge.
class _Laid {
  _Laid(
    this.frame,
    this.cast,
    this.measure,
    this.width, {
    required bool breaks,
  }) {
    const pad = SentenceLayout.pad;
    final space = SentenceLayout.spaceOf(measure);
    final given = {for (final g in cast.give) ...g.at};
    for (final (at, parts) in frame.whole.indexed) {
      final text = parts.map((i) => frame.words[i].text).join();
      words.add(
        _LaidWord(at, text, measure.width(text))..given = given.contains(at),
      );
      if (!given.contains(at)) continue;
      given.contains(at - 1) ? runs.last.add(at) : runs.add([at]);
    }
    for (final shown in frame.show?.words ?? const <ShownWord>[]) {
      if (shown.at >= words.length) continue;
      final word = words[shown.at];
      final start = math.max(0, word.text.indexOf(shown.bare));
      word
        ..lit = [
          for (final r in shown.lit) (from: start + r.from, to: start + r.to),
        ]
        ..article = shown.article
        ..tag = shown.tag;
    }

    final last = words.length - 1;
    var left = 0.0, line = 0;
    if (breaks &&
        !words.any((w) => SentenceLayout._breaks(w.text) && w.at < last)) {
      line = 1;
    }
    for (final word in words) {
      final run = runs.where((r) => r.first == word.at).firstOrNull;
      // (Words on one tile stay on one line.)
      var needs = word.width;
      if (run != null) {
        needs =
            [for (final at in run) words[at].width].reduce((a, b) => a + b) +
            space * (run.length - 1) +
            2 * pad;
      }
      if (left > 0 && left + needs > width + 1) {
        left = 0;
        line++;
      }
      if (run != null) left += pad;
      final ends = runs.any((r) => r.last == word.at);
      if (ends && bareLength(word.text) < word.text.length) word.gap = pad + 1;
      word
        ..left = left
        ..line = line;
      left = word.right + space;
      if (ends && word.gap == 0) left += pad;
      if (breaks && SentenceLayout._breaks(word.text) && word.at < last) {
        left = 0;
        line++;
      }
    }
  }

  final SceneFrame frame;
  final StateCast cast;
  final StageMeasure measure;
  final double width;
  final words = <_LaidWord>[];

  /// The words that came from the key, those side by side together.
  final runs = <List<int>>[];

  int get lines => words.last.line + 1;

  double get right => [for (final w in words) _reach(w)].reduce(math.max);

  double rightOf(int line) => [
    for (final w in words)
      if (w.line == line) _reach(w),
  ].reduce(math.max);

  /// (Its tile's edge too.)
  double _reach(_LaidWord w) =>
      w.right + (w.given && w.gap == 0 ? SentenceLayout.pad : 0);

  ({double left, int line})? leftOf(String part) {
    final i = frame.indexOf(part);
    final word = words[frame.whole.indexWhere((parts) => parts.contains(i))];
    return (
      left: word.left + measure.before(word.text, _firstLetter(word.at, i)),
      line: word.line,
    );
  }

  /// Whether a tag, a line or a bracket stands under [line].
  bool draws(int line) =>
      words.any((w) => w.line == line && w.tag != null) ||
      cast.lines.any(
        (l) => words[l.from].line == line || words[l.to].line == line,
      );

  void shift(int line, double by) {
    for (final w in words) {
      if (w.line == line) w.left += by;
    }
  }

  int _firstLetter(int word, int part) => [
    for (final i in frame.whole[word])
      if (i < part) frame.words[i].text.length,
  ].fold(0, (a, b) => a + b);

  /// Where all of it stands, [from] the left edge, a line every [row].
  StandingSentence place(double from, double row) {
    final placed = <StandingWord>[];
    final parts = <String, StandingPart>{};
    for (final w in words) {
      final ids = [for (final i in frame.whole[w.at]) frame.words[i].id];
      final word = StandingWord(
        at: w.at,
        text: w.text,
        box: Rect.fromLTWH(
          from + w.left,
          w.line * row,
          w.width + w.gap,
          measure.height,
        ),
        line: w.line,
        gap: w.gap,
        lit: w.lit,
        given: w.given,
        parts: ids,
        article: w.article,
        tag: w.tag,
      );
      placed.add(word);
      for (final i in frame.whole[w.at]) {
        final part = frame.words[i], letter = _firstLetter(w.at, i);
        final last = i == frame.whole[w.at].last;
        parts[part.id] = StandingPart(
          id: part.id,
          text: part.text,
          word: word,
          from: letter,
          gap: last ? w.gap : 0,
          box: Rect.fromLTWH(
            word.box.left + measure.before(w.text, letter),
            word.box.top,
            measure.width(part.text) + (last ? w.gap : 0),
            measure.height,
          ),
        );
      }
    }
    return StandingSentence(placed, [
      for (final run in runs)
        () {
          final a = placed[run.first], b = placed[run.last];
          final end = b.box.left + measure.before(b.text, bareLength(b.text));
          return (
            box: Rect.fromLTRB(
              a.box.left - SentenceLayout.pad,
              a.box.top - SentenceLayout.padOver,
              end + SentenceLayout.pad,
              a.box.bottom + SentenceLayout.padOver,
            ),
            words: run,
          );
        }(),
    ], parts);
  }
}
