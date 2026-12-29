import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../../grammar/scene.dart';
import '../../../theme/app_tokens.dart';
import 'stage_layout.dart';

/// Letters of a word on the stage: of which one (its id), where, how much of
/// them shows, and how far they have taken the ink of the mark behind them.
typedef PosedLetters = ({
  String word,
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

/// A thin line under the words, drawn [drawn] of its way. [end]: what it ends
/// in at the word it leads to. [back]: it is drawn from there.
typedef PosedLine = ({
  Path path,
  double drawn,
  double opacity,
  LineEnd end,
  bool back,
});

/// What stands under a word in its place ("2", "Ende"), centred on [at].
typedef PosedTag = ({String text, Offset at, double opacity});

/// Words in the air, over all the others: the small tile they stand on, how
/// [solid] it is by now (0–1), and what stands on it.
typedef PosedFlight = ({
  Rect tile,
  double solid,
  List<PosedMark> marks,
  List<PosedLetters> letters,
});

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

  /// From when on the [n]th word lights.
  double lightsFrom(int n) => _when(n).$1;

  /// How far the [n]th word has lit at [t], 0–1.
  double litAt(int n, double t) {
    final (from, to) = _when(n);
    return Interval(
      from,
      to,
      curve: AppMotion.settle,
    ).transform(t.clamp(0.0, 1.0)).clamp(0.0, 1.0);
  }

  /// A word that decides is marked a little softer than what it decides. (Not
  /// one in an article's colour: that says which noun it is, and never
  /// changes.)
  double strengthOf(int n) =>
      sign == RuleSign.link && n == 0 && words[n].article == null ? 0.6 : 1;

  /// A sign's lines have arrived by now, as a rule.
  static const arrives = 0.8;

  /// How far a sign's lines are drawn at [t], 0–1; they have arrived [by] then.
  static double drawnAt(double t, {double by = arrives}) => Interval(
    0.12,
    by,
    curve: Curves.easeInOutCubic,
  ).transform(t.clamp(0.0, 1.0));
}

/// Everything on the stage at one moment: pure geometry, for the painter to
/// draw and the tests to read. (How it comes about: `StageChange`.)
class StagePose {
  const StagePose({
    this.letters = const [],
    this.marks = const [],
    this.lines = const [],
    this.tags = const [],
    this.flying = const [],
  });

  final List<PosedLetters> letters;
  final List<PosedMark> marks;
  final List<PosedLine> lines;
  final List<PosedTag> tags;
  final List<PosedFlight> flying;

  /// Only the sign of [show] at [t] of its own time, over a sentence that
  /// others draw, whose [words] stand where they say. A line that has to go
  /// over a line's end runs out at [right] and comes in again at [left].
  ///
  /// [turns]: whose turn it is when, where that isn't the sign's own order; its lines
  /// have arrived [by] then, drawn [back] from where they end.
  factory StagePose.over(
    RuleShow show,
    List<SignedWord> words,
    double t, {
    required double left,
    required double right,
    List<int>? turns,
    double by = SignTiming.arrives,
    bool back = false,
  }) {
    assert(words.length == show.words.length);
    final marks = <PosedMark>[], tags = <PosedTag>[];
    for (final (n, w) in words.indexed) {
      final lit = show.litAt(turns?[n] ?? n, t);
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
    final drawn = SignTiming.drawnAt(t, by: by);
    PosedLine line(Path path) =>
        (path: path, drawn: drawn, opacity: 1, end: show.end, back: back);
    return StagePose(
      marks: marks,
      lines: [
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
      ],
      tags: tags,
    );
  }

  /// The marks of a word's parts, side by side ("an" and "rufen"), as one.
  static List<PosedMark> joined(List<PosedMark> marks) {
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
}

/// A state's sign on its words, where they stand.
class PlacedSign {
  PlacedSign(this.frame, this.measure) : show = frame.show {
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
  final RuleShow? show;

  /// By a word's id: which of the sign's words it is (or is a part of), that
  /// word, and which of its own letters light.
  final _byId = <String, (int, ShownWord, List<({int from, int to})>)>{};

  /// The ids that make up each of the sign's words.
  final _ids = <List<String>>[];

  String? articleOf(String id) => _byId[id]?.$2.article;

  /// Whether letter [at] of word [id] lights.
  bool lights(String id, int at) =>
      _byId[id]?.$3.any((r) => at >= r.from && at < r.to) ?? false;

  /// How far word [id] has lit at [t] of the sign's own time, 0–1.
  double litAt(String id, double t) => switch (_byId[id]) {
    (final n, _, _) => show!.litAt(n, t),
    null => 0,
  };

  /// The marks behind word [id] once it has lit.
  List<StageMark> marksOf(String id) => switch (_byId[id]) {
    (final n, final shown, final ranges) => [
      for (final r in ranges)
        (
          left: (frame[id]!.own ?? measure).before(frame[id]!.text, r.from),
          right: (frame[id]!.own ?? measure).before(frame[id]!.text, r.to),
          strength: show!.strengthOf(n),
          article: shown.article,
        ),
    ],
    null => const [],
  };

  // ---- Lines ---------------------------------------------------------------

  /// The box around what lights of the [n]th word.
  Rect _target(int n) => [
    for (final id in _ids[n])
      for (final m in marksOf(id))
        Rect.fromLTRB(
          frame[id]!.rect.left + m.left,
          frame[id]!.rect.top,
          frame[id]!.rect.left + m.right,
          frame[id]!.rect.bottom,
        ),
  ].reduce((a, b) => a.expandToInclude(b));

  int _lineOf(int n) => frame[_ids[n].first]!.line;

  late final List<Path> _paths = switch (show) {
    RuleShow(sign: RuleSign.link, :final words) => [
      for (var n = 1; n < words.length; n++)
        RuleLines.link(
          _target(0),
          _target(n),
          sameLine: _lineOf(0) == _lineOf(n),
        ),
    ],
    RuleShow(sign: RuleSign.bracket) => [
      RuleLines.bracket(
        _target(0),
        _target(1),
        sameLine: _lineOf(0) == _lineOf(1),
        left: 0,
        right: frame.words.map((w) => w.rect.right).reduce(math.max),
      ),
    ],
    _ => const [],
  };

  /// Its lines at [t] of its own time.
  List<PosedLine> linesAt(double t) {
    final drawn = SignTiming.drawnAt(t);
    return [
      if (drawn > 0)
        for (final path in _paths)
          (path: path, drawn: drawn, opacity: 1, end: show!.end, back: false),
    ];
  }

  // ---- Tags ----------------------------------------------------------------

  /// Its tags at [t] of its own time.
  List<PosedTag> tagsAt(double t) => [
    for (final MapEntry(key: id, value: (n, shown, _)) in _byId.entries)
      if (shown.tag case final tag?)
        if (show!.litAt(n, t) case final p when p > 0)
          (
            text: tag,
            at: frame[id]!.rect.bottomCenter + Offset(0, 2 + 4 * (1 - p)),
            opacity: p,
          ),
  ];
}

/// A line from one word to another, as one curve with its two handles
/// (2026-12-23): it can be bent into another one.
@immutable
class Bow {
  const Bow(this.from, this.c1, this.c2, this.to);

  final Offset from, c1, c2, to;

  Path get path => Path()
    ..moveTo(from.dx, from.dy)
    ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, to.dx, to.dy);

  /// Its middle.
  Offset get middle => (from + (c1 + c2) * 3 + to) / 8;

  /// The same line from its other end.
  Bow get back => Bow(to, c2, c1, from);

  static Bow lerp(Bow a, Bow b, double t) => Bow(
    Offset.lerp(a.from, b.from, t)!,
    Offset.lerp(a.c1, b.c1, t)!,
    Offset.lerp(a.c2, b.c2, t)!,
    Offset.lerp(a.to, b.to, t)!,
  );
}

/// The two lines a rule is drawn with, from the boxes of the words they join.
abstract final class RuleLines {
  /// Between a word and the line that starts under it.
  static const gap = 3.0;

  /// How far a line dips under the words.
  static const dip = 13.0;

  /// From under [from] to under [to]: a shallow curve below the words; to a
  /// word on another line, a soft S between the two, [clear] of both words.
  /// [deeper]: so much lower than one alone, for a second one beside it.
  static Path link(
    Rect from,
    Rect to, {
    required bool sameLine,
    double deeper = 0,
    double clear = 1,
  }) => bow(from, to, sameLine: sameLine, deeper: deeper, clear: clear).path;

  /// The same as a curve.
  static Bow bow(
    Rect from,
    Rect to, {
    required bool sameLine,
    double deeper = 0,
    double clear = 1,
  }) {
    if (!sameLine) {
      final down = to.top > from.top;
      final a = down ? from.bottomCenter : from.topCenter;
      final b = down ? to.topCenter : to.bottomCenter;
      final middle = (a.dy + b.dy) / 2;
      return Bow(
        Offset(a.dx, a.dy + (down ? clear : -clear)),
        Offset(a.dx, middle + (down ? 6 : -6)),
        Offset(b.dx, middle - (down ? 6 : -6)),
        Offset(b.dx, b.dy - (down ? clear : -clear)),
      );
    }
    final a = from.bottomCenter + const Offset(0, gap);
    final b = to.bottomCenter + const Offset(0, gap);
    // One open curve, a little deeper the farther it goes.
    final way = b.dx - a.dx;
    final deep = (7 + way.abs() * 0.07).clamp(9.0, dip) * 4 / 3 + deeper;
    return Bow(
      a,
      Offset(a.dx + way * 0.22, a.dy + deep),
      Offset(b.dx - way * 0.22, b.dy + deep),
      b,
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
    // (Level, though one of the two may stand on a tile and reach lower.)
    final level = math.max(p.dy, q.dy) + drop;
    final pOn = sameLine ? level : p.dy + drop;
    final qOn = sameLine ? level : q.dy + drop;
    final path = Path()
      ..moveTo(p.dx, p.dy)
      ..lineTo(p.dx, pOn - corner)
      ..quadraticBezierTo(p.dx, pOn, p.dx + corner, pOn);
    if (sameLine) {
      path.lineTo(q.dx - corner, qOn);
    } else {
      path
        ..lineTo(math.max(p.dx + corner, right), pOn)
        ..moveTo(math.min(left, q.dx - corner), qOn)
        ..lineTo(q.dx - corner, qOn);
    }
    return path
      ..quadraticBezierTo(q.dx, qOn, q.dx, qOn - corner)
      ..lineTo(q.dx, q.dy);
  }
}
