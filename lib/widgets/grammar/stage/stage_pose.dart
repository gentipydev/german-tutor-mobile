import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

import '../../../grammar/scene.dart';
import '../../../grammar/word_change.dart';
import '../../../theme/app_tokens.dart';
import 'stage_layout.dart';

/// Letters of a word on the stage: where, how much of them shows, and how far
/// they have taken the ink of the mark behind them.
typedef PosedLetters = ({
  String text,
  Offset at,
  double opacity,
  double lit,
  String? article,
});

/// A soft mark behind letters. [article]: in that article's colour (coming
/// from [before]'s, [turn] of the way); null: the accent's.
typedef PosedMark = ({
  Rect rect,
  double strength,
  String? article,
  String? before,
  double turn,
});

/// A thin line under the words, drawn [drawn] of its way. [points]: it ends
/// in a small point, at the word it leads to.
typedef PosedLine = ({Path path, double drawn, double opacity, bool points});

/// What stands under a word in its place ("2", "Ende"), centred on [at].
typedef PosedTag = ({String text, Offset at, double opacity});

/// How long a change takes, and what happens when in it: first what goes and
/// the words that travel, then the letters and words that come, and with
/// them in place the sign: one thing after another, never all at once.
abstract final class StageTiming {
  /// From one state to the next: letters that roll and words that make room.
  static const change = Duration(milliseconds: 1300);

  /// The same where words trade places: a journey to follow with the eyes.
  static const trade = Duration(milliseconds: 1900);

  /// How long the change from [a] to [b] takes.
  static Duration changeOf(PlacedFrame a, PlacedFrame b) =>
      StagePose.trades(a, b) ? trade : change;

  /// A state's sign alone, as the stage first shows it.
  static const sign = Duration(milliseconds: 750);

  static const _go = Interval(0, 0.2, curve: Curves.easeOut);
  static const _travel = Interval(0, 0.82, curve: AppMotion.settle);
  static const _come = Interval(0.12, 0.62, curve: AppMotion.settle);

  /// The part of a change its sign takes.
  static const signFrom = 0.45;

  static double go(double t) => _go.transform(t);
  static double travel(double t) => _travel.transform(t).clamp(0.0, 1.0);
  static double come(double t) => _come.transform(t).clamp(0.0, 1.0);

  /// How far the sign is, 0–1, at [t] of a change.
  static double signAt(double t) =>
      ((t - signFrom) / (1 - signFrom)).clamp(0.0, 1.0);
}

/// A word a sign is about, over a sentence that others draw: the boxes of
/// its letters that light, and [box] around them, from which its line hangs.
/// [marked]: whether a soft mark comes up behind them (a word that stands in
/// a card has its colour there already).
typedef SignedWord = ({List<Rect> lit, Rect box, int line, bool marked});

/// When what of a sign shows, as its own time runs 0 to 1.
extension SignTiming on RuleShow {
  /// When the [n]th word lights: a range of the sign's own time.
  (double, double) _when(int n) {
    final count = words.length;
    switch (sign) {
      case RuleSign.link || RuleSign.bracket:
        // The word it starts from, then the line, then what it leads to.
        if (n == 0) return (0, 0.35);
        final step = 0.2 / math.max(1, count - 1);
        final from = 0.6 + step * (n - 1);
        return (from, math.min(1, from + 0.4));
      case RuleSign.light || RuleSign.article || RuleSign.place:
        final from = 0.55 * n / count;
        return (from, math.min(1, from + 0.45));
    }
  }

  /// How far the [n]th word has lit at [t], 0–1.
  double litAt(int n, double t) {
    final (from, to) = _when(n);
    return Interval(
      from,
      to,
      curve: AppMotion.settle,
    ).transform(t.clamp(0.0, 1.0)).clamp(0.0, 1.0);
  }

  /// A word that decides is marked a little softer than what it decides.
  double strengthOf(int n) => sign == RuleSign.link && n == 0 ? 0.6 : 1;

  /// How far a sign's lines are drawn at [t], 0–1.
  static double drawnAt(double t) => const Interval(
    0.12,
    0.8,
    curve: Curves.easeInOutCubic,
  ).transform(t.clamp(0.0, 1.0));
}

/// Everything on the stage at one moment between two states: pure geometry,
/// for the painter to draw and the tests to read.
class StagePose {
  StagePose._(this.letters, this.marks, this.lines, this.tags);

  final List<PosedLetters> letters;
  final List<PosedMark> marks;
  final List<PosedLine> lines;
  final List<PosedTag> tags;

  /// How high a word is lifted (or dipped) as it passes the others: more the
  /// farther it goes.
  static const lift = 22.0, leastLift = 11.0;

  /// How far letters roll.
  static double rollOf(StageMeasure measure) => measure.height * 0.55;

  /// The stage at [t] (0–1) of the way from [a] to [b]. Without [a] the
  /// sentence stands already and only its sign comes in.
  factory StagePose.between(
    PlacedFrame? a,
    PlacedFrame b,
    double t,
    StageMeasure measure,
  ) {
    final still = a == null || t >= 1;
    final from = still ? b : a;
    final travel = still ? 1.0 : StageTiming.travel(t);
    final go = still ? 1.0 : StageTiming.go(t);
    final come = still ? 1.0 : StageTiming.come(t);
    final sign = a == null ? t : StageTiming.signAt(t);
    final places = placesAt(from, b, still ? 1 : t);

    final now = _Signs(b, measure, places);
    final then = still ? null : _Signs(from, measure, places);

    final letters = <PosedLetters>[];
    // What only the state before has: it steps down and out.
    if (!still) {
      for (final w in from.words) {
        if (b[w.id] != null || go >= 1) continue;
        letters.add((
          text: w.text,
          at: w.rect.topLeft + Offset(0, 6 * go),
          opacity: 1 - go,
          lit: 0,
          article: null,
        ));
      }
    }
    for (final w in b.words) {
      final old = from[w.id];
      final at = places[w.id]!;
      final lit = now.litOf(w.id, sign, keeps: then);
      void add(String text, int start, Offset offset, double opacity) {
        // Cut where what lights begins and ends, for its ink.
        var cut = 0;
        for (final (:from, :to, :lit) in lit.cuts(start, text.length)) {
          if (to <= from) continue;
          letters.add((
            text: text.substring(from, to),
            at: offset + Offset(measure.before(text, from), 0),
            opacity: opacity,
            lit: lit,
            article: now.articleOf(w.id),
          ));
          cut = to;
        }
        assert(cut == text.length);
      }

      if (old == null) {
        // New here: up into its place.
        add(w.text, 0, at + Offset(0, AppMotion.enterRise * (1 - come)), come);
      } else if (old.text == w.text || still) {
        add(w.text, 0, at, 1);
      } else {
        final change = WordChange.of(old.text, w.text);
        final roll = rollOf(measure);
        for (final run in change.kept) {
          final x = _lerp(
            measure.before(old.text, run.from),
            measure.before(w.text, run.to),
            travel,
          );
          final was = old.text.substring(run.from, run.from + run.length);
          final is_ = w.text.substring(run.to, run.to + run.length);
          // A capital that comes or goes ("heute" → "Heute"): the one letter
          // turns into the other where it stands.
          final turns = was != is_;
          if (turns) {
            letters.add((
              text: was.substring(0, 1),
              at: at + Offset(x, 0),
              opacity: 1 - come,
              lit: 0,
              article: null,
            ));
            add(is_.substring(0, 1), run.to, at + Offset(x, 0), come);
          }
          if (!turns || run.length > 1) {
            final from = turns ? 1 : 0;
            // (As wide as the letter before it is by now.)
            final skip = _lerp(
              measure.before(old.text, run.from + from) -
                  measure.before(old.text, run.from),
              measure.before(w.text, run.to + from) -
                  measure.before(w.text, run.to),
              travel,
            );
            add(
              is_.substring(from),
              run.to + from,
              at + Offset(x + skip, 0),
              1,
            );
          }
        }
        if (go < 1) {
          for (final run in change.gone) {
            letters.add((
              text: old.text.substring(run.from, run.to),
              at: at + Offset(measure.before(old.text, run.from), -roll * go),
              opacity: 1 - go,
              lit: then?.litOf(w.id, 1).at(run.from) ?? 0,
              article: then?.articleOf(w.id),
            ));
          }
        }
        for (final run in change.come) {
          add(
            w.text.substring(run.from, run.to),
            run.from,
            at + Offset(measure.before(w.text, run.from), roll * (1 - come)),
            come,
          );
        }
      }
    }
    return StagePose._(
      letters,
      _joined([
        if (then != null && go < 1) ...then.leaving(now, go),
        ...now.marks(sign, then, travel),
      ]),
      [
        if (then != null && go < 1) ...then.linesLeaving(now, go),
        ...now.lines(sign, then),
      ],
      [
        if (then != null && go < 1) ...then.tagsLeaving(now, go),
        ...now.tags(sign, then),
      ],
    );
  }

  /// Only the sign of [show] at [t] of its own time, over a sentence that
  /// others draw, whose [words] stand where they say. A line that has to go
  /// over a line's end runs out at [right] and comes in again at [left].
  factory StagePose.over(
    RuleShow show,
    List<SignedWord> words,
    double t, {
    required double left,
    required double right,
  }) {
    assert(words.length == show.words.length);
    final marks = <PosedMark>[], tags = <PosedTag>[];
    for (final (n, w) in words.indexed) {
      final lit = show.litAt(n, t);
      if (lit <= 0) continue;
      if (w.marked) {
        for (final box in w.lit) {
          marks.add((
            rect: box,
            strength: lit * show.strengthOf(n),
            article: show.words[n].article,
            before: null,
            turn: 1,
          ));
        }
      }
      if (show.words[n].tag case final tag?) {
        tags.add((
          text: tag,
          at: w.box.bottomCenter + Offset(0, 2 + 4 * (1 - lit)),
          opacity: lit,
        ));
      }
    }
    final drawn = SignTiming.drawnAt(t);
    PosedLine line(Path path) => (
      path: path,
      drawn: drawn,
      opacity: 1,
      points: show.sign == RuleSign.link,
    );
    return StagePose._(const [], marks, [
      if (drawn > 0)
        if (show.sign == RuleSign.link)
          for (final to in words.skip(1))
            line(
              RuleLines.link(
                words.first.box,
                to.box,
                sameLine: words.first.line == to.line,
              ),
            )
        else if (show.sign == RuleSign.bracket)
          line(
            RuleLines.bracket(
              words.first.box,
              words.last.box,
              sameLine: words.first.line == words.last.line,
              left: left,
              right: right,
            ),
          ),
    ], tags);
  }

  /// The marks of a word's parts, side by side ("an" and "rufen"), as one.
  static List<PosedMark> _joined(List<PosedMark> marks) {
    final out = <PosedMark>[];
    for (final m in marks) {
      final last = out.lastOrNull;
      if (last != null &&
          (last.rect.right - m.rect.left).abs() < 0.5 &&
          (last.rect.top - m.rect.top).abs() < 0.5 &&
          last.article == m.article &&
          last.before == m.before &&
          (last.strength - m.strength).abs() < 0.01) {
        out.last = (
          rect: last.rect.expandToInclude(m.rect),
          strength: m.strength,
          article: m.article,
          before: m.before,
          turn: m.turn,
        );
      } else {
        out.add(m);
      }
    }
    return out;
  }

  /// Where each word of [b] is at [t] of the way from [a]: straight over
  /// when it only makes room, in an arc when it trades places: over the
  /// others on its way to the front, under them on its way back. (One that
  /// others pass on both sides, and that keeps its place among them, goes
  /// straight: "spiele" in "Ich spiele heute", "Heute spiele ich".)
  static Map<String, Offset> placesAt(PlacedFrame a, PlacedFrame b, double t) {
    final p = t >= 1 ? 1.0 : StageTiming.travel(t);
    final out = <String, Offset>{};
    for (final w in b.words) {
      final old = a[w.id];
      if (old == null || p >= 1) {
        out[w.id] = w.rect.topLeft;
        continue;
      }
      final way = w.rect.topLeft - old.rect.topLeft;
      var at = old.rect.topLeft + way * p;
      if (way.dx.abs() > 1 && way.dy.abs() < 1 && _trades(w.id, a, b)) {
        final height = (way.dx.abs() * 0.22).clamp(leastLift, lift);
        at += Offset(0, (way.dx < 0 ? -1 : 1) * height * math.sin(math.pi * p));
      }
      out[w.id] = at;
    }
    return out;
  }

  /// [b] as it stands at [t] of the way from [a]: what a change that comes in
  /// the middle of another starts from.
  static PlacedFrame caughtAt(PlacedFrame a, PlacedFrame b, double t) {
    final places = placesAt(a, b, t);
    return PlacedFrame([
      for (final w in b.words)
        PlacedWord(w.word, places[w.id]! & w.rect.size, w.line),
    ], b.show);
  }

  /// Whether any word passes another on the way from [a] to [b].
  static bool trades(PlacedFrame a, PlacedFrame b) =>
      b.words.any((w) => a[w.id] != null && _trades(w.id, a, b));

  /// Whether word [id] passes others on its way, more on one side than on
  /// the other: it trades places.
  static bool _trades(String id, PlacedFrame a, PlacedFrame b) {
    final ia = a.indexOf(id), ib = b.indexOf(id);
    var passed = 0;
    for (final other in b.words) {
      final ja = a.indexOf(other.id);
      if (other.id == id || ja < 0) continue;
      final before = ja < ia;
      if (before != (b.indexOf(other.id) < ib)) passed += before ? 1 : -1;
    }
    return passed != 0;
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
}

/// How far each letter of a word has lit.
class _Lit {
  const _Lit(this.ranges, this.amount);

  static const none = _Lit([], 0);

  final List<({int from, int to})> ranges;
  final double amount;

  double at(int letter) =>
      ranges.any((r) => letter >= r.from && letter < r.to) ? amount : 0;

  /// The [length] letters from [start] on, cut where lighting changes; the
  /// cuts counted from [start].
  List<({int from, int to, double lit})> cuts(int start, int length) {
    final edges = {0, length};
    for (final r in ranges) {
      for (final e in [r.from - start, r.to - start]) {
        if (e > 0 && e < length) edges.add(e);
      }
    }
    final sorted = edges.toList()..sort();
    return [
      for (var i = 0; i + 1 < sorted.length; i++)
        (from: sorted[i], to: sorted[i + 1], lit: at(start + sorted[i])),
    ];
  }
}

/// A state's sign on its words, where they are now.
class _Signs {
  _Signs(this.frame, this.measure, this.places) : show = frame.show {
    if (show case final show?) {
      for (final (n, shown) in show.words.indexed) {
        if (shown.at >= frame.whole.length) continue;
        // Its parts, each with the letters of its own that light.
        final parts = frame.whole[shown.at];
        final text = parts.map((i) => frame.words[i].text).join();
        final start = math.max(0, text.indexOf(shown.bare));
        var from = 0;
        final own = <String>[];
        for (final i in parts) {
          final word = frame.words[i];
          final to = from + word.text.length;
          final ranges = [
            for (final r in shown.lit)
              if (start + r.from < to && start + r.to > from)
                (
                  from: math.max(from, start + r.from) - from,
                  to: math.min(to, start + r.to) - from,
                ),
          ];
          if (ranges.isNotEmpty || parts.length == 1) {
            _byId[word.id] = (n, shown, ranges);
            own.add(word.id);
          }
          from = to;
        }
        _ids.add(own);
      }
    }
  }

  final PlacedFrame frame;
  final StageMeasure measure;
  final Map<String, Offset> places;
  final RuleShow? show;

  /// By a word's id: which of the sign's words it is (or is a part of), that
  /// word, and which of its own letters light.
  final _byId = <String, (int, ShownWord, List<({int from, int to})>)>{};

  /// The ids that make up each of the sign's words.
  final _ids = <List<String>>[];

  String? articleOf(String id) => _byId[id]?.$2.article;

  List<({int from, int to})> _rangesOf(String id) => _byId[id]?.$3 ?? const [];

  double _progress(int n, double sign) => show!.litAt(n, sign);

  /// Whether word [id] was marked before in the same way: its mark stays and
  /// moves with it, instead of going and coming.
  bool _stays(String id, _Signs? then) {
    final before = then?._byId[id], now = _byId[id];
    if (before == null || now == null) return false;
    return before.$3.length == now.$3.length;
  }

  _Lit litOf(String id, double sign, {_Signs? keeps}) {
    final shown = _byId[id];
    if (shown == null) return _Lit.none;
    return _Lit(
      _rangesOf(id),
      _stays(id, keeps) ? 1 : _progress(shown.$1, sign),
    );
  }

  /// The boxes of word [id]'s lit letters, the word being at [at].
  List<Rect> _boxes(String id, Offset at) {
    final word = frame[id]!;
    return [
      for (final r in _rangesOf(id))
        Rect.fromLTRB(
          at.dx + measure.before(word.text, r.from),
          at.dy,
          at.dx + measure.before(word.text, r.to),
          at.dy + word.rect.height,
        ),
    ];
  }

  Offset _placeOf(String id) => places[id] ?? frame[id]!.rect.topLeft;

  double _strength(int n) => show!.strengthOf(n);

  List<PosedMark> marks(double sign, _Signs? then, double travel) {
    final out = <PosedMark>[];
    for (final MapEntry(key: id, value: (n, shown, _)) in _byId.entries) {
      final boxes = _boxes(id, _placeOf(id));
      if (_stays(id, then)) {
        final (m, before, _) = then!._byId[id]!;
        final old = then._boxes(id, _placeOf(id));
        for (final (i, box) in boxes.indexed) {
          out.add((
            rect: Rect.lerp(old[i], box, travel)!,
            strength: StagePose._lerp(then._strength(m), _strength(n), travel),
            article: shown.article,
            before: before.article,
            turn: travel,
          ));
        }
      } else {
        final p = _progress(n, sign);
        if (p <= 0) continue;
        for (final box in boxes) {
          out.add((
            rect: box,
            strength: p * _strength(n),
            article: shown.article,
            before: null,
            turn: 1,
          ));
        }
      }
    }
    return out;
  }

  /// This state's marks as it goes: those the next one doesn't keep.
  Iterable<PosedMark> leaving(_Signs next, double go) sync* {
    for (final MapEntry(key: id, value: (n, shown, _)) in _byId.entries) {
      if (next._stays(id, this)) continue;
      for (final box in _boxes(id, _placeOf(id))) {
        yield (
          rect: box,
          strength: (1 - go) * _strength(n),
          article: shown.article,
          before: null,
          turn: 1,
        );
      }
    }
  }

  // ---- Lines ---------------------------------------------------------------

  /// The box around what lights of the [n]th word.
  Rect _target(int n) =>
      [for (final id in _ids[n]) ..._boxes(id, _placeOf(id))]
          .reduce((a, b) => a.expandToInclude(b));

  int _lineOf(int n) => frame[_ids[n].first]!.line;

  /// Whether the next state holds the same two words in a bracket: it then
  /// only moves with them.
  bool _sameBracket(_Signs? other) {
    final a = show, b = other?.show;
    if (a?.sign != RuleSign.bracket || b?.sign != RuleSign.bracket) {
      return false;
    }
    return _ids[0].first == other!._ids[0].first &&
        _ids[1].first == other._ids[1].first;
  }

  Iterable<Path> _paths() sync* {
    final show = this.show;
    if (show == null) return;
    switch (show.sign) {
      case RuleSign.link:
        for (var n = 1; n < show.words.length; n++) {
          yield RuleLines.link(
            _target(0),
            _target(n),
            sameLine: _lineOf(0) == _lineOf(n),
          );
        }
      case RuleSign.bracket:
        yield RuleLines.bracket(
          _target(0),
          _target(1),
          sameLine: _lineOf(0) == _lineOf(1),
          left: 0,
          right: frame.words.map((w) => w.rect.right).reduce(math.max),
        );
      case RuleSign.light || RuleSign.article || RuleSign.place:
    }
  }

  List<PosedLine> lines(double sign, _Signs? then) {
    final drawn = _sameBracket(then) ? 1.0 : SignTiming.drawnAt(sign);
    if (drawn <= 0) return const [];
    return [
      for (final path in _paths())
        (
          path: path,
          drawn: drawn,
          opacity: 1,
          points: show!.sign == RuleSign.link,
        ),
    ];
  }

  Iterable<PosedLine> linesLeaving(_Signs next, double go) sync* {
    if (next._sameBracket(this)) return;
    for (final path in _paths()) {
      yield (
        path: path,
        drawn: 1,
        opacity: 1 - go,
        points: show!.sign == RuleSign.link,
      );
    }
  }

  // ---- Tags ----------------------------------------------------------------

  Offset _under(String id) {
    final word = frame[id]!;
    return _placeOf(id) + Offset(word.rect.width / 2, word.rect.height + 2);
  }

  bool _sameTag(String id, _Signs? other) {
    final tag = _byId[id]?.$2.tag;
    return tag != null && other?._byId[id]?.$2.tag == tag;
  }

  Iterable<PosedTag> tags(double sign, _Signs? then) sync* {
    for (final MapEntry(key: id, value: (n, shown, _)) in _byId.entries) {
      final tag = shown.tag;
      if (tag == null) continue;
      final p = _sameTag(id, then) ? 1.0 : _progress(n, sign);
      if (p <= 0) continue;
      yield (text: tag, at: _under(id) + Offset(0, 4 * (1 - p)), opacity: p);
    }
  }

  Iterable<PosedTag> tagsLeaving(_Signs next, double go) sync* {
    for (final MapEntry(key: id, value: (_, shown, _)) in _byId.entries) {
      final tag = shown.tag;
      if (tag == null || next._sameTag(id, this)) continue;
      yield (text: tag, at: _under(id), opacity: 1 - go);
    }
  }
}

/// The two lines a rule is drawn with, from the boxes of the words they join.
abstract final class RuleLines {
  /// Between a word and the line that starts under it.
  static const gap = 3.0;

  /// How far a line dips under the words.
  static const dip = 13.0;

  /// From under [from] to under [to]: a shallow curve below the words; to a
  /// word on another line, a soft S between the two.
  static Path link(Rect from, Rect to, {required bool sameLine}) {
    if (!sameLine) {
      final down = to.top > from.top;
      final a = down ? from.bottomCenter : from.topCenter;
      final b = down ? to.topCenter : to.bottomCenter;
      final middle = (a.dy + b.dy) / 2;
      return Path()
        ..moveTo(a.dx, a.dy + (down ? 1 : -1))
        ..cubicTo(
          a.dx,
          middle + (down ? 6 : -6),
          b.dx,
          middle - (down ? 6 : -6),
          b.dx,
          b.dy - (down ? 1 : -1),
        );
    }
    final a = from.bottomCenter + const Offset(0, gap);
    final b = to.bottomCenter + const Offset(0, gap);
    // One open curve, a little deeper the farther it goes.
    final way = b.dx - a.dx;
    final deep = (7 + way.abs() * 0.07).clamp(9.0, dip) * 4 / 3;
    return Path()
      ..moveTo(a.dx, a.dy)
      ..cubicTo(
        a.dx + way * 0.22,
        a.dy + deep,
        b.dx - way * 0.22,
        b.dy + deep,
        b.dx,
        b.dy,
      );
  }

  /// From under [a] along to under [b], a small corner at each end. Over a
  /// line's end it runs out at [right] and comes in again at [left] below.
  static Path bracket(
    Rect a,
    Rect b, {
    required bool sameLine,
    required double left,
    required double right,
  }) {
    const corner = 5.0, drop = 9.0;
    final p = a.bottomCenter + const Offset(0, gap);
    final q = b.bottomCenter + const Offset(0, gap);
    final path = Path()
      ..moveTo(p.dx, p.dy)
      ..lineTo(p.dx, p.dy + drop - corner)
      ..quadraticBezierTo(p.dx, p.dy + drop, p.dx + corner, p.dy + drop);
    if (sameLine) {
      path.lineTo(q.dx - corner, q.dy + drop);
    } else {
      path
        ..lineTo(math.max(p.dx + corner, right), p.dy + drop)
        ..moveTo(math.min(left, q.dx - corner), q.dy + drop)
        ..lineTo(q.dx - corner, q.dy + drop);
    }
    return path
      ..quadraticBezierTo(q.dx, q.dy + drop, q.dx, q.dy + drop - corner)
      ..lineTo(q.dx, q.dy);
  }
}
