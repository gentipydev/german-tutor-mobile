import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/painting.dart';

import '../../../grammar/word_change.dart';
import 'stage_layout.dart';
import 'stage_pose.dart';
import 'stage_timing.dart';
import 'word_flight.dart';

/// A sentence caught on its way: its words where they are now, those that
/// are leaving too, and of its signs what shows by now.
class CaughtFrame extends PlacedFrame {
  CaughtFrame(List<PlacedWord> words, this.trail) : super(words, null);

  /// What belongs to no word that stays: lines, tags, single letters on their
  /// way out. They go where they are.
  final StagePose trail;
}

/// One change of the stage (2026-12-23): from a sentence as it stands, or was
/// caught on its way, to another. It is planned once, then asked how it looks
/// at every moment.
///
/// What was, goes. The words get to their places so that none runs into
/// another ([FlightPlan]), their letters roll over, new words come in. Once
/// they stand, the new sentence's sign draws itself.
class StageChange {
  /// Without [from] the sentence stands already, and only its sign comes in.
  /// [carry], [room]: as in [FlightPlan.of]. [pace]: how long its words take, all in
  /// all.
  factory StageChange(
    PlacedFrame? from,
    PlacedFrame to,
    StageMeasure measure, {
    Set<String> carry = const {},
    double room = double.infinity,
    Duration pace = StageTiming.change,
  }) {
    if (from == null) {
      return StageChange._(
        from: null,
        to: to,
        measure: measure,
        plan: null,
        ways: [for (final w in to.words) _Way(to: w)],
        alone: false,
        stands: 0,
        pace: pace,
        duration: StageTiming.sign,
      );
    }
    final plan = FlightPlan.of(from, to, measure, carry: carry, room: room);
    final flight = plan.flights.isNotEmpty;
    final ways = <_Way>[
      for (final w in to.words) _wayOf(from[w.id], w, from, plan, measure),
      for (final w in from.words)
        if (to[w.id] == null) _Way(from: w),
    ];
    final alone =
        !flight &&
        from is! CaughtFrame &&
        from.show == null &&
        ways.every((w) => w.travels && w.change == null);

    // When the words stand, and when they have come to rest.
    var stands = alone ? 0.0 : 0.2, rests = stands;
    void until(double stand, double rest) {
      stands = math.max(stands, stand);
      rests = math.max(rests, rest);
    }

    for (final way in ways) {
      final _Way(:from, :to, :change) = way;
      if (to == null) continue;
      if (!way.travels) {
        until(
          StageTiming.came(flight: flight),
          StageTiming.comeRests(flight: flight),
        );
        continue;
      }
      if (way.flight != null) {
        until(StageTiming.landed, StageTiming.landed);
      } else if (from!.letters != null ||
          (from.rect.topLeft - to.rect.topLeft).distance > 0.5) {
        until(
          StageTiming.slid(flight: flight, alone: alone),
          StageTiming.slideRests(flight: flight, alone: alone),
        );
      }
      if (change != null) {
        until(
          StageTiming.lettersCame(way.lettersFrom),
          StageTiming.lettersRest(way.lettersFrom),
        );
      }
    }
    final words = pace * rests;
    final sign = pace * stands + StageTiming.draw;
    return StageChange._(
      from: from,
      to: to,
      measure: measure,
      plan: plan,
      ways: ways,
      alone: alone,
      stands: stands,
      pace: pace,
      duration: to.show != null && sign > words ? sign : words,
    );
  }

  StageChange._({
    required this.from,
    required this.to,
    required this.measure,
    required this.plan,
    required this.stands,
    required this.pace,
    required this.duration,
    required this._ways,
    required this._alone,
  }) : _then = from == null || from is CaughtFrame
           ? null
           : PlacedSign(from, measure),
       _now = PlacedSign(to, measure);

  final PlacedFrame? from;
  final PlacedFrame to;
  final StageMeasure measure;

  /// How its words get to their places; null: they stand already.
  final FlightPlan? plan;

  /// How long the words take: every share of [StageTiming] is one of this.
  final Duration pace;

  /// From when on the words stand and the sign draws itself, as a share of
  /// [pace]; and how long after it began that is.
  final double stands;
  Duration get standsAfter => pace * stands;

  /// All of it, the sign too.
  final Duration duration;

  final List<_Way> _ways;

  /// Whether the words only close up: nothing goes, comes or turns.
  final bool _alone;

  /// The sign that stood, and the one that comes.
  final PlacedSign? _then;
  final PlacedSign _now;

  bool get _flight => plan?.flights.isNotEmpty ?? false;

  static _Way _wayOf(
    PlacedWord? from,
    PlacedWord to,
    PlacedFrame a,
    FlightPlan plan,
    StageMeasure measure,
  ) {
    if (from == null) return _Way(to: to);
    if (plan.fading.contains(to.id)) {
      return _Way(from: from, to: to, fades: true);
    }
    final flight = plan[to.id];
    final change = from.text == to.text
        ? null
        : WordChange.of(from.text, to.text);
    return _Way(
      from: from,
      to: to,
      flight: flight,
      change: change,
      lettersFrom: change == null
          ? 0
          : StageTiming.lettersFrom(
              room: _needsRoom(change, from, to, a, measure, flight != null),
              flight: plan.flights.isNotEmpty,
              air: flight != null,
            ),
    );
  }

  /// Whether something stands where new letters will: letters of the word
  /// that stay, or on its line the word after it.
  static bool _needsRoom(
    WordChange change,
    PlacedWord from,
    PlacedWord to,
    PlacedFrame a,
    StageMeasure measure,
    bool air,
  ) {
    if (change.come.isEmpty) return false;
    final little = measure.space / 2;
    for (final k in change.kept) {
      final shift =
          measure.before(to.text, k.to) - measure.before(from.text, k.from);
      if (shift > little) return true;
    }
    if (air) return to.rect.width - from.rect.width > little;
    final right = to.rect.left + measure.before(to.text, change.come.last.to);
    return a.words.any(
      (w) =>
          w.id != from.id &&
          w.line == from.line &&
          w.up == 0 &&
          w.rect.left > from.rect.left &&
          w.rect.left < right + 1,
    );
  }

  /// The share of [pace] that has passed at [t] of [duration].
  double _wordsAt(double t) =>
      from == null ? 1 : t * duration.inMicroseconds / pace.inMicroseconds;

  /// The sign's own time at [t] of [duration].
  double _signAt(double t) => from == null
      ? t
      : ((_wordsAt(t) - stands) *
                pace.inMicroseconds /
                StageTiming.draw.inMicroseconds)
            .clamp(0.0, 1.0);

  /// How the stage looks at [t] (0–1) of [duration].
  StagePose poseAt(double t) {
    if (from != null && t >= 1) return StageChange(null, to, measure).poseAt(1);
    final lift = FlightPlan.liftOf(measure);
    final letters = <PosedLetters>[], marks = <PosedMark>[];
    final air = <Object, List<_Seen>>{};
    for (final way in _ways) {
      for (final seen in _seenAt(way, t)) {
        if (seen.up == 0) {
          letters.addAll(_runsOf(seen, seen.at));
          marks.addAll(_marksOf(seen, seen.at));
        } else {
          (air[plan?.tileOf(seen.word.id) ?? way] ??= []).add(seen);
        }
      }
    }
    final sign = _signAt(t);
    final go = StageTiming.go(_wordsAt(t));
    final left = switch (from) {
      _ when from == null || go >= 1 => null,
      CaughtFrame(:final trail) => trail,
      _ => StagePose(lines: _then!.linesAt(1), tags: _then.tagsAt(1)),
    };
    return StagePose(
      letters: [
        if (left != null)
          for (final l in left.letters)
            (
              word: l.word,
              text: l.text,
              at: l.at,
              opacity: l.opacity * (1 - go),
              lit: l.lit,
              article: l.article,
            ),
        ...letters,
      ],
      marks: StagePose.joined(marks),
      lines: [
        if (left != null)
          for (final l in left.lines)
            (
              path: l.path,
              drawn: l.drawn,
              opacity: l.opacity * (1 - go),
              end: l.end,
              back: l.back,
            ),
        ..._now.linesAt(sign),
      ],
      tags: [
        if (left != null)
          for (final tag in left.tags)
            (text: tag.text, at: tag.at, opacity: tag.opacity * (1 - go)),
        ..._now.tagsAt(sign),
      ],
      flying: [
        for (final seen in air.values)
          () {
            final first = seen.first, last = seen.last;
            final its = plan?[first.word.id]?.lift ?? lift;
            final up = Offset(0, first.up * its);
            final pad = FlightPlan.padOf(measure);
            return (
              tile: Rect.fromLTRB(
                first.at.dx - pad,
                first.at.dy + up.dy,
                last.at.dx + last.width + pad,
                first.at.dy + up.dy + measure.height,
              ),
              solid: first.up.abs() * first.shows,
              marks: StagePose.joined([
                for (final s in seen)
                  ..._marksOf(s, s.at + up, rim: _rim * first.up.abs()),
              ]),
              letters: [for (final s in seen) ..._runsOf(s, s.at + up)],
            );
          }(),
      ],
    );
  }

  /// [to] as it stands at [t]: what a change that comes in the middle of this
  /// one starts from.
  PlacedFrame caughtAt(double t) {
    if (t >= 1) return to;
    final words = <PlacedWord>[], trail = <PosedLetters>[];
    final lift = Offset(0, FlightPlan.liftOf(measure));
    for (final way in _ways) {
      for (final seen in _seenAt(way, t)) {
        if (seen.stray) {
          trail.addAll(_runsOf(seen, seen.at + lift * seen.up));
        } else {
          words.add(
            PlacedWord(
              seen.word.word,
              seen.at & Size(seen.width, measure.height),
              seen.line,
              up: seen.up,
              letters: [for (final l in seen.letters) l!],
              marks: [
                for (final m in seen.marks)
                  (
                    left: m.left,
                    right: m.right,
                    strength: m.strength,
                    // (Between two articles' colours: the nearer one.)
                    article: m.turn < 0.5 ? m.before : m.article,
                  ),
              ],
            ),
          );
        }
      }
    }
    final pose = poseAt(t);
    return CaughtFrame(
      words,
      StagePose(
        letters: [
          ...trail,
          if (from case CaughtFrame(trail: final before))
            for (final l in pose.letters.take(before.letters.length)) l,
        ],
        lines: pose.lines,
        tags: pose.tags,
      ),
    );
  }

  // ---- A word at one moment -------------------------------------------------

  /// What shows of a word at [t] of [duration]: itself; or as it leaves and
  /// comes in elsewhere, its old self and its new one; and its letters that
  /// go.
  Iterable<_Seen> _seenAt(_Way way, double t) sync* {
    final w = _wordsAt(t), sign = _signAt(t);
    final a = way.from, b = way.to;
    if (!way.travels) {
      if (a != null) {
        final stays = 1 - StageTiming.go(w);
        if (stays > 0) yield _oldOf(a, stays);
      }
      if (b != null) {
        final come = from == null ? 1.0 : StageTiming.come(w, flight: _flight);
        if (come > 0) yield _newOf(b, come, sign);
      }
      return;
    }
    yield* _onItsWay(way, a!, b!, w, sign);
  }

  /// A word of the old sentence as it was, [shows] of it left.
  _Seen _oldOf(PlacedWord a, double shows) => _Seen(
    a,
    at: a.rect.topLeft,
    up: a.up,
    line: a.line,
    width: a.rect.width,
    shows: shows,
    article: _oldArticle(a),
    letters: [
      for (var i = 0; i < a.text.length; i++) _fade(_oldLetter(a, i), shows),
    ],
    marks: [for (final m in _oldMarks(a)) _still(m, shows)],
  );

  /// A word of the new sentence at its place, [come] of it there, and its
  /// sign as far as it is at [sign].
  _Seen _newOf(PlacedWord b, double come, double sign) {
    final lit = _now.litAt(b.id, sign);
    return _Seen(
      b,
      at: b.rect.topLeft,
      line: b.line,
      width: b.rect.width,
      shows: come,
      article: _now.articleOf(b.id),
      letters: [
        for (var j = 0; j < b.text.length; j++)
          (
            at: Offset((b.own ?? measure).before(b.text, j), 0),
            seen: come,
            lit: _now.lights(b.id, j) ? lit : 0.0,
          ),
      ],
      marks: [
        if (lit > 0)
          for (final m in _now.marksOf(b.id)) _still(m, lit),
      ],
    );
  }

  /// A word that slides, or flies, from where it was to where it will be.
  Iterable<_Seen> _onItsWay(
    _Way way,
    PlacedWord a,
    PlacedWord b,
    double w,
    double sign,
  ) sync* {
    final flight = way.flight;
    final go = StageTiming.go(w);
    // How far it has got, and how far its letters have made room.
    final p = flight != null
        ? StageTiming.inner(w)
        : StageTiming.slide(w, flight: _flight, alone: _alone);
    final at = flight != null
        ? FlightPlan.placeAt(b.id, w, from!, to)
        : Offset.lerp(a.rect.topLeft, b.rect.topLeft, p)!;
    final up = flight == null ? 0.0 : FlightPlan.upAt(flight, w, from!);
    final line = flight == null || StageTiming.along(w) > 0.5 ? b.line : a.line;
    final width = lerpDouble(a.rect.width, b.rect.width, p)!;

    // Marked before and after in the same way: its mark stays with it.
    final was = _oldMarks(a), will = _now.marksOf(b.id);
    final keeps = was.isNotEmpty && was.length == will.length;
    final lit = keeps ? 1.0 : _now.litAt(b.id, sign);

    final letters = List<StageLetter?>.filled(b.text.length, null);
    final strays = List<StageLetter?>.filled(a.text.length, null);
    final change = way.change ?? WordChange.of(a.text, b.text);
    // (Of a word that keeps its letters, some may have been caught half in.)
    final come = way.change == null
        ? go
        : StageTiming.letters(w, way.lettersFrom);
    final roll = measure.height * StageTiming.roll;
    for (final run in change.kept) {
      for (var n = 0; n < run.length; n++) {
        final i = run.from + n, j = run.to + n;
        final old = _oldLetter(a, i);
        final place = Offset.lerp(
          old.at,
          Offset(measure.before(b.text, j), 0),
          p,
        )!;
        // A capital that comes or goes ("heute", "Heute"): the one letter
        // turns into the other where it stands.
        final turns = a.text[i] != b.text[j];
        letters[j] = (
          at: place,
          seen: turns ? come : lerpDouble(old.seen, 1, come)!,
          lit: keeps
              ? lerpDouble(old.lit, _now.lights(b.id, j) ? 1 : 0, p)!
              : math.max(old.lit * (1 - go), _now.lights(b.id, j) ? lit : 0),
        );
        if (turns && come < 1) {
          strays[i] = (at: place, seen: old.seen * (1 - come), lit: old.lit);
        }
      }
    }
    for (final run in change.come) {
      for (var j = run.from; j < run.to; j++) {
        letters[j] = (
          at: Offset(measure.before(b.text, j), roll * (1 - come)),
          seen: come,
          lit: _now.lights(b.id, j) ? lit : 0,
        );
      }
    }
    if (go < 1) {
      for (final run in change.gone) {
        for (var i = run.from; i < run.to; i++) {
          final old = _oldLetter(a, i);
          strays[i] = (
            at: old.at - Offset(0, roll * go),
            seen: old.seen * (1 - go),
            lit: old.lit,
          );
        }
      }
    }

    yield _Seen(
      b,
      at: at,
      up: up,
      line: line,
      width: width,
      article: _now.articleOf(b.id) ?? _oldArticle(a),
      letters: letters,
      marks: [
        if (keeps)
          for (final (i, m) in will.indexed)
            (
              left: lerpDouble(was[i].left, m.left, p)!,
              right: lerpDouble(was[i].right, m.right, p)!,
              strength: lerpDouble(was[i].strength, m.strength, p)!,
              article: m.article,
              before: was[i].article,
              turn: p,
            )
        else ...[
          if (go < 1)
            for (final m in was) _still(m, 1 - go),
          if (lit > 0)
            for (final m in will) _still(m, lit),
        ],
      ],
    );
    if (strays.any((s) => s != null)) {
      yield _Seen(
        a,
        at: at,
        up: up,
        line: line,
        width: width,
        article: _oldArticle(a),
        letters: strays,
        marks: const [],
        stray: true,
      );
    }
  }

  // ---- How a word was -------------------------------------------------------

  StageLetter _oldLetter(PlacedWord a, int i) =>
      a.letters?[i] ??
      (
        at: Offset(measure.before(a.text, i), 0),
        seen: 1,
        lit: (_then?.lights(a.id, i) ?? false) ? 1 : 0,
      );

  List<StageMark> _oldMarks(PlacedWord a) =>
      a.marks ?? _then?.marksOf(a.id) ?? const [];

  String? _oldArticle(PlacedWord a) => _oldMarks(a).firstOrNull?.article;

  static StageLetter _fade(StageLetter l, double shows) =>
      (at: l.at, seen: l.seen * shows, lit: l.lit);

  static _SeenMark _still(StageMark m, double shows) => (
    left: m.left,
    right: m.right,
    strength: m.strength * shows,
    article: m.article,
    before: m.article,
    turn: 1,
  );

  // ---- What the painter gets ------------------------------------------------

  /// The letters of [seen], the word being at [at], as runs: neighbours that
  /// keep their distance and look the same are painted as one.
  Iterable<PosedLetters> _runsOf(_Seen seen, Offset at) sync* {
    final text = seen.word.text, letters = seen.letters;
    final measure = seen.word.own ?? this.measure;
    var start = 0;
    while (start < text.length) {
      final first = letters[start];
      if (first == null) {
        start++;
        continue;
      }
      final from = measure.before(text, start);
      var end = start + 1;
      for (; end < text.length; end++) {
        final next = letters[end];
        if (next == null ||
            (next.seen - first.seen).abs() > 0.01 ||
            (next.lit - first.lit).abs() > 0.01 ||
            (next.at.dy - first.at.dy).abs() > 0.2 ||
            (next.at.dx - first.at.dx - measure.before(text, end) + from)
                    .abs() >
                0.2) {
          break;
        }
      }
      if (first.seen > 0) {
        yield (
          word: seen.word.id,
          text: text.substring(start, end),
          at: at + first.at,
          opacity: first.seen,
          lit: first.lit,
          article: seen.article,
        );
      }
      start = end;
    }
  }

  /// How much of its tile a mark leaves free above and below.
  static const _rim = 3.0;

  Iterable<PosedMark> _marksOf(_Seen seen, Offset at, {double rim = 0}) => [
    for (final m in seen.marks)
      if (m.strength > 0)
        (
          rect: Rect.fromLTRB(
            at.dx + m.left,
            at.dy + rim,
            at.dx + m.right,
            at.dy + measure.height - rim,
          ),
          strength: m.strength,
          article: m.article,
          before: m.turn >= 1 ? null : m.before,
          turn: m.turn,
        ),
  ];
}

/// What becomes of one word.
class _Way {
  const _Way({
    this.from,
    this.to,
    this.fades = false,
    this.flight,
    this.change,
    this.lettersFrom = 0,
  });

  /// Where it was (null: it is new here), and where it will be (null: it
  /// goes).
  final PlacedWord? from, to;

  /// It leaves, and comes in at its new place.
  final bool fades;
  final Flight? flight;

  /// What changes in it, and when its new letters begin to roll in; null: it
  /// stays as it is written.
  final WordChange? change;
  final double lettersFrom;

  /// Whether it is seen all the way.
  bool get travels => from != null && to != null && !fades;
}

typedef _SeenMark = ({
  double left,
  double right,
  double strength,
  String? article,
  String? before,
  double turn,
});

/// A word at one moment.
class _Seen {
  const _Seen(
    this.word, {
    required this.at,
    this.up = 0,
    required this.line,
    required this.width,
    this.shows = 1,
    required this.article,
    required this.letters,
    required this.marks,
    this.stray = false,
  });

  /// The word as it is written.
  final PlacedWord word;

  /// Its place along its way, how high over (or under) it, as a share of the
  /// lift, and the line that is nearest.
  final Offset at;
  final double up;
  final int line;

  /// How wide it is by now, and how much of it shows.
  final double width, shows;
  final String? article;

  /// Its letters; null for those that aren't here (any more).
  final List<StageLetter?> letters;
  final List<_SeenMark> marks;

  /// Not the word itself: only letters it loses.
  final bool stray;
}
