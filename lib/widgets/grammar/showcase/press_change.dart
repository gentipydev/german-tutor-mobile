import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../../grammar/showcase.dart';
import '../../../grammar/word_change.dart';
import '../../exercise/tile_flight.dart';
import '../stage/stage_layout.dart';
import '../stage/stage_pose.dart';
import '../stage/stage_timing.dart';
import '../stage/word_flight.dart';
import 'press_timing.dart';
import 'sentence_layout.dart';

/// Where a word stands on its key, seen from the sentence: its line's top
/// left corner, and its size as a share of the sentence's.
typedef LabelPlace = ({Offset at, double scale});

/// The tile round words that came from the key. [deep]: how much of a shadow
/// it still has under it (0–1).
typedef PosedTile = ({Rect box, double opacity, double deep});

/// A thin ring running off a tile that has just landed.
typedef PosedRing = ({Rect box, double radius, double opacity});

/// Words on their way from the key, over everything: their tile, how [solid]
/// it is, how large they are by now ([scale]), and how far it all leans about
/// its middle ([turn]).
typedef PosedAir = ({
  Rect tile,
  double solid,
  double scale,
  double turn,
  List<({String text, Offset at, double opacity})> letters,
});

/// Everything of the sentence at one moment of a press: pure geometry, for
/// the painters to draw and the tests to read.
@immutable
class PressPose {
  const PressPose({
    this.tiles = const [],
    this.marks = const [],
    this.lines = const [],
    this.tags = const [],
    this.rings = const [],
    this.letters = const [],
    this.lifted = const [],
    this.air = const [],
  });

  final List<PosedTile> tiles;
  final List<PosedMark> marks;
  final List<PosedLine> lines;
  final List<PosedTag> tags;
  final List<PosedRing> rings;

  /// What stands on its line, or only makes room there.
  final List<PosedLetters> letters;

  /// Words that change places, each lifted off the line on a small tile.
  final List<PosedFlight> lifted;

  /// Words from the key.
  final List<PosedAir> air;
}

/// What happens as a key is pressed (2026-12-23): its word flies into the
/// sentence, and the sentence answers. Planned once, then asked how it looks
/// at every moment.
///
/// - The word flies in on a small tile and lands. The others make room, and
///   where something will change a soft empty gap opens. A wrong form is never
///   to be seen: what no longer fits has gone by then.
/// - Then a line runs from the word that decides to what it decides, and that
///   drops in ("st"). Letters two words share stay ([WordChange.byPieces]).
/// - Where the word's own change is the rule it lands as it stands on the key
///   and turns there ([StateCast.turnsThere]).
/// - A word of the sentence that has to change its place is lifted off the
///   line, carried and set down; if its place follows from the pressed word, it
///   waits over the line until that has arrived. A word of the key that is in
///   the sentence already only moves.
///
/// [from] == [to]: the state as it stands.
class PressChange {
  PressChange(
    this.layout,
    this.cast, {
    required this.from,
    required this.to,
    List<LabelPlace> labels = const [],
  }) : _a = layout.states[from],
       _b = layout.states[to],
       _state = cast.states[to] {
    _plan(labels);
  }

  final SentenceLayout layout;
  final RuleCast cast;
  final int from, to;

  final StandingSentence _a, _b;
  final StateCast _state;

  late final PressTiming timing;

  final _ways = <_Way>[];
  final _landed = <_Landed>[];
  final _air = <List<_InAir>>[];
  late final _then = _Signs(_a, cast.states[from], layout, cast.plainTiles);
  late final _now = _Signs(_b, _state, layout, cast.plainTiles);

  StageMeasure get _measure => layout.measure;
  double get _line => _measure.height;

  /// Whether a word flies in from the key.
  bool get flies => _landed.isNotEmpty;

  /// The word from the key has landed: until then it is drawn on its way.
  double get landed => timing.land - 0.004;

  /// The places (as [StateCast.give] counts them) of the words that fly.
  List<int> get flown => [for (final l in _landed) l.given];

  static String _plain(String text) =>
      text.substring(0, bareLength(text)).toLowerCase();

  // ---- The plan --------------------------------------------------------------

  void _plan(List<LabelPlace> labels) {
    final same = from == to;
    final flown = [
      if (!same)
        for (final (n, g) in _state.give.indexed)
          if (!_sits(g)) (n, g),
    ];
    timing = same || flown.isNotEmpty ? PressTiming.flies : PressTiming.named;
    final fromKey = {
      for (final (_, g) in flown)
        for (final at in g.at) ..._b.words[at].parts,
    };
    for (final (n, g) in flown) {
      _give(n, g, n < labels.length ? labels[n] : null);
    }

    // Who stays on the line, who has to be lifted off it. (A scene may let one
    // word stand for another: "Wann" for "heute". With no letter in common
    // they are two: the one leaves, the other comes in.)
    final kept = [
      for (final part in _b.parts)
        if (!fromKey.contains(part.id))
          if (_a[part.id] case final was?)
            if (same || _alike(was.text, part.text)) part.id,
    ];
    final order = [for (final part in _a.parts) part.id];
    final stays = same
        ? kept.toSet()
        : FlightPlan.heaviestRun(
            kept,
            placeOf: order.indexOf,
            weightOf: (id) =>
                1 + (id == layout.pin ? 0.5 : 0) + 0.001 * _b[id]!.box.width,
          );
    final sides = _sidesOf([
      for (final id in kept)
        if (!stays.contains(id)) id,
    ]);

    final decides = {for (final line in _state.lines) line.cause};
    final all = {...order, for (final part in _b.parts) part.id};
    for (final (a, b) in [
      for (final id in all)
        if (kept.contains(id))
          (_a[id], _b[id])
        else ...[
          if (_a[id] case final was?) (was, null),
          if (_b[id] case final comes? when !fromKey.contains(id))
            (null, comes),
        ],
    ]) {
      final id = (a ?? b)!.id;
      final follows = b != null && b.lit && !b.given;
      _ways.add(
        _Way(
          a: a,
          b: b,
          side: sides[id],
          jumps:
              a != null &&
              b != null &&
              !sides.containsKey(id) &&
              (a.word.line != b.word.line || !stays.contains(id)),
          waits: sides.containsKey(id) && follows,
          follows: follows,
          apart:
              b != null &&
              !b.word.shown &&
              !b.given &&
              !decides.contains(b.word.at),
          runs: _runs(
            _Text(a?.text ?? '', _measure, gap: a?.gap ?? 0),
            _Text(b?.text ?? '', _measure, gap: b?.gap ?? 0),
            litBefore: a?.lights,
            litAfter: b?.lights,
          ),
        ),
      );
    }
  }

  /// Whether [after] is the word [before], maybe in another form: "bleibe"
  /// and "bleibt", "lerne" and "gelernt", but not "hier" and "spazieren".
  static bool _alike(String before, String after) {
    final a = _plain(before), b = _plain(after);
    if (a == b) return true;
    final kept = WordChange.byPieces(a, b).kept;
    if (kept.isEmpty) return false;
    return (kept.first.from == 0 && kept.first.to == 0) ||
        2 * kept.fold(0, (n, k) => n + k.length) >=
            math.max(a.length, b.length);
  }

  /// Whether the words of [given] stand in the sentence already: as they are,
  /// or as the same thing in another form.
  bool _sits(GivenWord given) {
    final stays = _state.keep[from] ?? const <int>[];
    if (given.at.every(
      (at) => stays.contains(at) && _a[_b.words[at].parts.first] != null,
    )) {
      return true;
    }
    return [for (final at in given.at) ..._b.words[at].parts].every(
      (id) => _a[id] != null && _plain(_a[id]!.text) == _plain(_b[id]!.text),
    );
  }

  /// The way of a word from its key, and how it stands once it has landed.
  void _give(int n, GivenWord given, LabelPlace? label) {
    final words = [for (final at in given.at) _b.words[at]];
    final first = words.first, last = words.last;
    final text = words.map((w) => w.text).join(' ');
    final core = text.substring(0, bareLength(text));
    final turns =
        _state.turnsThere && given.word.toLowerCase() != core.toLowerCase();
    // (At the front of the sentence it has its capital when it lands.)
    final capital = first.at == 0 && text[0] != text[0].toLowerCase();
    final lands = !turns
        ? core
        : capital
        ? given.word[0].toUpperCase() + given.word.substring(1)
        : given.word;
    bool lights(int letter) {
      var i = letter;
      for (final w in words) {
        if (i < w.text.length) return w.lit.any((r) => i >= r.from && i < r.to);
        i -= w.text.length + 1;
      }
      return false;
    }

    _landed.add(
      _Landed(
        given: n,
        words: words,
        turns: turns,
        was: _Text(lands, _measure).width,
        runs: _runs(
          _Text(lands, _measure),
          _Text(text, _measure, gap: last.gap),
          litBefore: turns ? null : lights,
          litAfter: lights,
        ),
      ),
    );
    final key = _Text(given.word, _measure), here = _Text(lands, _measure);
    final way = _InAir(
      first: first.at,
      last: last.at,
      flight: TileFlight(
        from: label?.at ?? first.box.topLeft + const Offset(0, 90),
        to: first.box.topLeft,
        scale: label?.scale ?? 0.6,
      ),
      was: key.width,
      now: here.width,
      runs: _runs(key, here),
    );
    // Neighbours travel on one tile.
    if (_air.isNotEmpty && _air.last.last.last == way.first - 1) {
      _air.last.add(way);
    } else {
      _air.add([way]);
    }
  }

  // ---- Words that change their places ------------------------------------------

  /// On which side of the line each of [ids] flies: over it (−1) if there is
  /// room, else under it (1). One that has room on neither isn't in it: it
  /// leaves, and comes in at its new place.
  Map<String, int> _sidesOf(List<String> ids) {
    // (What follows from the pressed word has its way first, then the shortest
    // way.)
    double farOf(String id) {
      final a = _a[id]!, b = _b[id]!;
      return (b.box.left - a.box.left).abs() +
          200 * (b.word.line - a.word.line).abs() -
          (b.lit ? 1e4 : 0);
    }

    double wideOf(String id) => math.max(_a[id]!.box.width, _b[id]!.box.width);
    final out = <String, int>{};
    for (final id in [...ids]..sort((x, y) => farOf(x).compareTo(farOf(y)))) {
      bool touches(int side) => out.entries.any((other) {
        for (var i = 0; i <= 60; i++) {
          final x = _flyAt(id, i / 60, side).at;
          final y = _flyAt(other.key, i / 60, other.value).at;
          if (x.dx - 3 < y.dx + wideOf(other.key) &&
              y.dx - 3 < x.dx + wideOf(id) &&
              (x.dy - y.dy).abs() < 0.7 * _line) {
            return true;
          }
        }
        return false;
      });
      final side = [
        -1,
        if (out.isNotEmpty) 1,
      ].where((side) => !touches(side)).firstOrNull;
      if (side != null) out[id] = side;
    }
    return out;
  }

  /// The tile on [line] that word would stand under if it stayed where it is.
  Rect? _tileOver(StandingPart part) => _b.tiles
      .where((t) => _b.words[t.words.first].line == part.word.line)
      .map((t) => t.box)
      .where((t) => t.left - 4 < part.box.right && part.box.left < t.right + 4)
      .firstOrNull;

  /// How high a word is lifted over the second line, of a line's height:
  /// there is only the room between the two.
  static const _low = 0.82;

  /// When a word that waits over the second line steps out of the way.
  static const _steps = (0.02, 0.12);

  /// How far to the side [part] waits, over the second line: clear of the
  /// [tile] that lands there, and of the way of the word from the key, which
  /// comes up from below.
  double _aside(StandingPart part, Rect? tile) => _asides[part.id] ??= () {
    final waits = Rect.fromLTWH(
      part.box.left - _tilePad,
      part.box.top - _low * _line,
      _measure.before(part.text, bareLength(part.text)) + 2 * _tilePad,
      _line,
    );
    var right = tile == null ? 0.0 : tile.right + 8 - part.box.left;
    var left = 0.0;
    for (var i = 0; i <= 40; i++) {
      for (final air in _airAt(i / 40 * landed)) {
        final box = air.tile.inflate(2);
        if (box.bottom <= waits.top || box.top >= waits.bottom) continue;
        right = math.max(right, box.right - waits.left);
        left = math.max(left, waits.right - box.left);
      }
    }
    // (Both ways only matter if it stands in the way where it is.)
    if (right <= 0 || left <= 0 && tile == null) return 0.0;
    final room = layout.width + 2 * _tilePad;
    return waits.right + right <= room || waits.left - left < -_tilePad
        ? right
        : -left;
  }();
  final _asides = <String, double>{};

  /// A lifted word's tile reaches this far past it.
  static const _tilePad = 6.0;

  /// Where word [id] is at [p] as it flies on [side] of the line, and how far
  /// it is lifted.
  ({Offset at, double lift}) _flyAt(String id, double p, int side) {
    final a = _a[id]!, b = _b[id]!;
    final waits = b.lit && !b.given && timing == PressTiming.flies;
    final span = waits ? timing.act : timing.fly;
    final (begin, end) = span;
    // (Over the second line there is only the room between the two.)
    final tile = waits ? _tileOver(a) : null;
    final upper = a.word.line == 0;
    final high = switch ((side, waits)) {
      (1, _) => 0.86,
      (_, true) when tile != null && upper => 1.06,
      (_, true) => upper ? 0.98 : _low,
      _ => math.min(a.word.line, b.word.line) > 0 ? _low : 0.98,
    };
    final aside = waits && !upper ? _aside(a, tile) : 0.0;
    final along = waits
        ? (begin, begin + 0.72 * span.length).at(p)
        : (begin, end - 0.02).at(p);
    final down = waits ? (begin + 0.42 * span.length, end).at(p) : along;
    final lift = waits
        ? const (0.02, 0.12).at(p) *
              (1 - (begin + 0.5 * span.length, end).at(p))
        : (begin, begin + 0.1).at(p) * (1 - (end - 0.12, end).at(p));
    return (
      at: Offset(
        lerpDouble(a.box.left + aside * _steps.at(p), b.box.left, along)!,
        lerpDouble(a.box.top, b.box.top, down)! + side * high * _line * lift,
      ),
      lift: lift,
    );
  }

  // ---- The letters ---------------------------------------------------------------

  static List<_Run> _runs(
    _Text before,
    _Text after, {
    bool Function(int letter)? litBefore,
    bool Function(int letter)? litAfter,
  }) {
    final change = WordChange.byPieces(before.text, after.text);
    final out = <_Run>[];
    bool litA(int i) => litBefore?.call(i) ?? false;
    bool litB(int i) => litAfter?.call(i) ?? false;

    // What the letters after it move by because a letter gets or loses its
    // capital: the old and the new one's widths are not the same.
    final capitals = <(int, double)>[
      for (final k in change.kept)
        for (var n = 0; n < k.length; n++)
          if (before.text[k.from + n] != after.text[k.to + n])
            (
              k.to + n,
              after.before(k.to + n + 1) -
                  after.before(k.to + n) -
                  before.before(k.from + n + 1) +
                  before.before(k.from + n),
            ),
    ];
    double casedBefore(int letter) => [
      for (final (at, by) in capitals)
        if (at < letter) by,
    ].fold(0, (a, b) => a + b);

    void piece(String text, int from, int to, _Turn turn) {
      // (Its punctuation stands apart, where a tile's edge runs between.)
      final old = turn == _Turn.goes;
      final line = old ? before : after;
      // What goes is pushed along by the letters before it, that make room:
      // "mach" never slides over the "en" of "machen".
      final pushes = old
          ? change.kept.where((k) => k.from + k.length <= from).lastOrNull
          : null;
      final pushed = pushes == null
          ? 0.0
          : after.before(pushes.to + pushes.length) -
                before.before(pushes.from + pushes.length);
      bool lit(int i) => old ? litA(i) : litB(i);
      var start = from;
      for (var i = from + 1; i <= to; i++) {
        if (i < to && i != line.bare && lit(i) == lit(start)) continue;
        out.add(
          _Run(
            text.substring(start, i),
            turn,
            before: line.before(start),
            after: line.before(start) + pushed,
            litBefore: old && lit(start),
            litAfter: !old && lit(start),
            ends: start >= line.bare,
          ),
        );
        start = i;
      }
    }

    for (final k in change.kept) {
      var start = 0;
      void add(int to) {
        final i = k.from + start, j = k.to + start;
        final a = before.text.substring(i, k.from + to);
        final b = after.text.substring(j, k.to + to);
        for (final (text, turn) in [
          if (a == b)
            (a, _Turn.stays)
          else ...[
            (a, _Turn.wasCase),
            (b, _Turn.newCase),
          ],
        ]) {
          out.add(
            _Run(
              text,
              turn,
              before: before.before(i),
              after: after.before(j),
              cased: casedBefore(j),
              litBefore: litA(i),
              litAfter: litB(j),
              ends: j >= after.bare,
            ),
          );
        }
        start = to;
      }

      bool alike(int n) => before.text[k.from + n] == after.text[k.to + n];
      for (var n = 1; n <= k.length; n++) {
        final parts =
            n == k.length ||
            !alike(n) ||
            !alike(n - 1) ||
            k.from + n == before.bare ||
            k.to + n == after.bare ||
            litA(k.from + n) != litA(k.from + n - 1) ||
            litB(k.to + n) != litB(k.to + n - 1);
        if (parts) add(n);
      }
    }
    for (final r in change.gone) {
      piece(before.text, r.from, r.to, _Turn.goes);
    }
    for (final r in change.come) {
      piece(after.text, r.from, r.to, _Turn.comes);
    }
    return out;
  }

  // ---- A moment ------------------------------------------------------------------

  double? _posedAt;
  late PressPose _posed;

  /// How the sentence looks at [p] (0–1) of the press.
  PressPose poseAt(double p) {
    if (_posedAt == p) return _posed;
    _posedAt = p;
    return _posed = _poseAt(p);
  }

  PressPose _poseAt(double p) {
    final same = from == to;
    final out = same ? 1.0 : timing.out.at(p);
    final apart = same
        ? 1.0
        : 1 - stepBack * timing.dim.at(p) * (1 - timing.back.at(p));
    final letters = <PosedLetters>[];
    final lifted = <PosedFlight>[];

    // The marks first: letters take the ink that is read on them.
    final marks = <PosedMark>[];
    final strengths = <int, double>{};
    if (!same) {
      for (final m in _then.marks) {
        if (_now.has(m)) continue;
        marks.add(_mark(m.box, 1 - out, m.word.article));
      }
    }
    final comes = (timing.act.$2 - 0.07, timing.act.$2 + 0.05).at(p);
    final opens = 0.5 * (timing.land - 0.06, timing.land + 0.05).at(p);
    for (final m in _now.marks) {
      final stood = same || _then.has(m);
      final decides =
          _now.causes.contains(m.word.at) &&
          !m.word.given &&
          !_ways.any((w) => w.waits && w.b!.word.at == m.word.at);
      final strength = stood
          ? 1.0
          : decides
          ? (timing.line.$1 - 0.04, timing.line.$1 + 0.05).at(p)
          : lerpDouble(opens, 1, comes)!;
      strengths[m.word.at] = strength;
      var box = m.box;
      if (!stood && !decides) {
        // (It settles round what has just come in.)
        final settles = (timing.act.$2 - 0.07, timing.act.$2 + 0.09).at(p);
        if (settles > 0) box = box.inflate(6 * (1 - settles));
      }
      marks.add(_mark(box, strength, m.word.article));
    }
    double litOf(_Run run, StandingWord? a, StandingWord? b) => math.max(
      run.litBefore ? (a != null && _keeps(a, b) ? 1 : 1 - out) : 0,
      run.litAfter ? strengths[b?.at] ?? 0 : 0,
    );

    for (final way in _ways) {
      final (:a, :b, :side) = way.places;
      final box = (b ?? a)!.box;
      var at = box.topLeft;
      var shows = 1.0, lift = 0.0;
      if (a != null && b != null) {
        if (side != null) {
          (:at, :lift) = _flyAt(b.id, p, side);
        } else if (way.jumps) {
          final early = p < 0.3 && !same;
          at = (early ? a : b).box.topLeft;
          shows = same
              ? 1
              : early
              ? 1 - out
              : (way.follows ? timing.act : timing.come).at(p);
        } else {
          at = Offset.lerp(
            a.box.topLeft,
            b.box.topLeft,
            same ? 1 : timing.slide.at(p),
          )!;
        }
      }
      if (way.apart) shows *= apart;
      final posed = <PosedLetters>[];
      for (final run in way.runs) {
        final (:x, :y, :shows) = same
            ? (x: run.after, y: 0.0, shows: run.isNew ? 1.0 : 0.0)
            : _letterAt(run, way, p, out);
        if (shows <= 0) continue;
        posed.add((
          word: (b ?? a)!.id,
          text: run.text,
          at: at + Offset(x, y * _line),
          opacity: shows,
          lit: litOf(run, a?.word, b?.word),
          article: run.litAfter ? b?.word.article : a?.word.article,
        ));
      }
      for (final (i, l) in posed.indexed) {
        posed[i] = (
          word: l.word,
          text: l.text,
          at: l.at,
          opacity: l.opacity * shows,
          lit: l.lit,
          article: l.article,
        );
      }
      if (side == null || lift <= 0) {
        letters.addAll(posed);
      } else {
        final wide = lerpDouble(
          _measure.before(a!.text, bareLength(a.text)),
          _measure.before(b!.text, bareLength(b.text)),
          timing.act.at(p),
        )!;
        lifted.add((
          tile: Rect.fromLTWH(
            at.dx - _tilePad,
            at.dy,
            wide + 2 * _tilePad,
            _line,
          ),
          solid: StageTiming.smooth(2.2 * lift),
          marks: const [],
          letters: posed,
        ));
      }
    }

    // What came from the key, once it has landed.
    if (p >= landed) {
      for (final word in _landed) {
        for (final run in word.runs) {
          final (:x, :y, :shows) = _landedAt(run, word, p);
          if (shows <= 0) continue;
          letters.add((
            word: word.words.first.parts.first,
            text: run.text,
            at: word.words.first.box.topLeft + Offset(x, y * _line),
            opacity: shows,
            lit: run.litAfter
                ? strengths[word.words.first.at] ?? _litIn(word, strengths)
                : 0,
            article: word.words.first.article,
          ));
        }
      }
    }

    return PressPose(
      tiles: [
        if (!same)
          for (final t in _a.tiles) (box: t.box, opacity: 1 - out, deep: 0),
        for (final t in _b.tiles) ?_tileAt(t, p, same: same),
      ],
      marks: [
        for (final m in marks)
          if (m.strength > 0) m,
      ],
      lines: [
        if (!same)
          for (final l in _then.lines)
            if (out < 1) _then.pose(l, 1, 1 - out),
        for (final l in _now.lines)
          if (same || timing.line.at(p) > 0)
            _now.pose(l, same ? 1 : timing.line.at(p), 1),
      ],
      tags: [
        if (!same)
          for (final t in _then.tags)
            if (!_now.tags.contains(t))
              (text: t.text, at: t.at, opacity: 1 - out),
        for (final t in _now.tags)
          () {
            final shows = same || _then.tags.contains(t)
                ? 1.0
                : timing.tag.at(p);
            return (
              text: t.text,
              at: t.at + Offset(0, 5 * (1 - shows)),
              opacity: shows,
            );
          }(),
      ],
      rings: _ringsAt(p),
      letters: letters,
      lifted: lifted,
      air: p >= landed || same ? const [] : _airAt(p),
    );
  }

  /// How far words that have no part in it step back.
  static const stepBack = 0.45;

  static PosedMark _mark(Rect box, double strength, String? article) =>
      (rect: box, strength: strength, article: article, before: null, turn: 1);

  /// Whether the mark of [a] stays as it is.
  bool _keeps(StandingWord a, StandingWord? b) =>
      b != null && _then.marks.any((m) => m.word == a && _now.has(m));

  static double _litIn(_Landed word, Map<int, double> strengths) =>
      [for (final w in word.words) strengths[w.at] ?? 0.0].reduce(math.max);

  /// Where letters of a word of the sentence are (from its corner, down in
  /// lines), and how much of them shows.
  ({double x, double y, double shows}) _letterAt(
    _Run run,
    _Way way,
    double p,
    double out,
  ) {
    final span = way.follows ? timing.act : timing.come;
    double within(double from, double to) => span.within(from, to).at(p);
    final makesRoom = way.waits ? span.within(0.3, 1) : timing.slide;
    final cased = makesRoom.within(0.25, 0.75).at(p);
    final x = run.at(makesRoom.at(p), cased);
    switch (run.turn) {
      case _Turn.stays:
        return (x: x, y: 0, shows: 1);
      case _Turn.goes:
        // (Letters of a word that waits over the line go as it is carried;
        // only its punctuation belongs to the old sentence.)
        final gone = way.waits && flies
            ? math.max(within(0.2, 0.6), run.ends ? out : 0.0)
            : out;
        return (x: x, y: -_rollsOut * gone, shows: 1 - gone);
      case _Turn.comes:
        final come = way.waits ? within(0.45, 1) : span.at(p);
        return (x: x, y: _rollsIn * (1 - come), shows: come);
      case _Turn.wasCase || _Turn.newCase:
        return (x: x, y: 0, shows: run.capitalAt(cased));
    }
  }

  /// The same for a word that has landed.
  ({double x, double y, double shows}) _landedAt(
    _Run run,
    _Landed word,
    double p,
  ) {
    double within(double from, double to) =>
        word.turns ? timing.act.within(from, to).at(p) : 1;
    // (First what goes, then room is made, then what is new.)
    final moves = within(0.08, 0.62);
    final x = run.at(moves, moves);
    switch (run.turn) {
      case _Turn.stays:
        return (x: x, y: 0, shows: 1);
      case _Turn.goes:
        final gone = within(0, 0.34);
        return (x: x, y: -_rollsOut * gone, shows: 1 - gone);
      case _Turn.comes:
        final come = word.turns ? within(0.4, 1) : timing.come.at(p);
        return (x: x, y: _rollsIn * (1 - come), shows: come);
      case _Turn.wasCase || _Turn.newCase:
        return (x: x, y: 0, shows: run.capitalAt(moves));
    }
  }

  /// How far letters roll as they go and as they come, of a line's height.
  static const _rollsOut = 0.40, _rollsIn = 0.45;

  PosedTile? _tileAt(GivenTile tile, double p, {required bool same}) {
    if (same) return (box: tile.box, opacity: 1, deep: 0);
    final mine = [
      for (final l in _landed)
        if (tile.words.contains(l.words.first.at)) l,
    ];
    final shows = mine.isEmpty
        ? (timing.land - 0.05, timing.land + 0.02).at(p)
        : p >= landed
        ? 1.0
        : 0.0;
    if (shows <= 0) return null;
    var box = tile.box;
    if (mine.length == 1 &&
        mine.single.turns &&
        mine.single.words.length == tile.words.length) {
      // (It grows with its word.)
      final turned = (timing.act.$1, timing.act.$2 - 0.05).at(p);
      box = Rect.fromLTWH(
        box.left,
        box.top,
        lerpDouble(
          mine.single.was + 2 * SentenceLayout.pad,
          box.width,
          turned,
        )!,
        box.height,
      );
    }
    return (
      box: box,
      opacity: shows,
      deep: p >= landed ? 1 - timing.back.at(p) : 0,
    );
  }

  /// A thin ring runs off each tile as it lands.
  List<PosedRing> _ringsAt(double p) {
    final t = (p - timing.land) / 0.13;
    if (from == to || p < landed || t >= 1) return const [];
    final gone = 1 - math.pow(1 - t.clamp(0.0, 1.0), 3).toDouble();
    return [
      for (final tile in _b.tiles)
        if (_landed.any((l) => tile.words.contains(l.words.first.at)))
          (
            box: (_tileAt(tile, p, same: false)?.box ?? tile.box).inflate(
              9 * gone,
            ),
            radius: tileRadius + 9 * gone,
            opacity: 0.55 * (1 - t.clamp(0.0, 1.0)),
          ),
    ];
  }

  /// The corners of a tile in the sentence.
  static const tileRadius = 10.0;

  /// The words on their way from the key. (Two that go to different places
  /// leave one after the other, so their ways don't cross.)
  List<PosedAir> _airAt(double p) {
    return [
      for (final (n, words) in _air.indexed)
        () {
          final late = _after * n;
          final t = ((p / timing.land - late) / (1 - late)).clamp(0.0, 1.0);
          final turned = StageTiming.smooth((t - 0.3) / 0.4);
          // (On the key the words stand closer than two tiles can.)
          final pad = SentenceLayout.pad * StageTiming.smooth(t / 0.2);
          final letters = <({String text, Offset at, double opacity})>[];
          Rect? tile;
          var scale = 1.0, turn = 0.0;
          for (final word in words) {
            final pose = word.flight.poseAt(t);
            scale = pose.scale;
            turn = words.length > 1 ? 0 : pose.turn;
            for (final run in word.runs) {
              final shows = switch (run.turn) {
                _Turn.stays => 1.0,
                _Turn.goes => 1 - StageTiming.smooth(2 * turned),
                _Turn.comes => StageTiming.smooth(2 * turned - 1),
                _Turn.newCase || _Turn.wasCase => run.capitalAt(turned),
              };
              if (shows <= 0) continue;
              final x = run.at(turned, turned);
              letters.add((
                text: run.text,
                at: pose.at + Offset(x * scale, 0),
                // (Off the key it comes as its label there steps back.)
                opacity: shows * StageTiming.smooth(t / 0.06),
              ));
            }
            final wide = lerpDouble(word.was, word.now, turned)! * scale;
            final box = Rect.fromLTRB(
              pose.at.dx - pad * scale,
              pose.at.dy - SentenceLayout.padOver * scale,
              pose.at.dx + wide + pad * scale,
              pose.at.dy + (_line + SentenceLayout.padOver) * scale,
            );
            tile = tile?.expandToInclude(box) ?? box;
          }
          return (
            tile: tile!,
            solid: StageTiming.smooth(t / 0.06),
            scale: scale,
            turn: turn,
            letters: letters,
          );
        }(),
    ];
  }

  /// How much later the second one leaves, of the way's time.
  static const _after = 0.12;
}

/// A line of text by where its letters stand: a word, or the words of a tile,
/// a [gap] before the punctuation at its end.
class _Text {
  _Text(this.text, this.measure, {this.gap = 0}) : bare = bareLength(text);

  final String text;
  final StageMeasure measure;
  final double gap;
  final int bare;

  /// Where letter [i] starts.
  double before(int i) {
    var spaces = 0;
    for (var n = 0; n < i; n++) {
      if (text[n] == ' ') spaces++;
    }
    return measure.before(text, i) +
        spaces * (SentenceLayout.spaceOf(measure) - measure.space) +
        (i >= bare ? gap : 0);
  }

  double get width => before(text.length);
}

/// What becomes of letters as their word turns into another.
enum _Turn {
  stays,
  goes,
  comes,

  /// The same letter, that gets or loses its capital.
  wasCase,
  newCase,
}

/// Letters that move together: from [before] to [after], from their word's
/// left edge.
class _Run {
  const _Run(
    this.text,
    this.turn, {
    required this.before,
    required this.after,
    this.cased = 0,
    this.litBefore = false,
    this.litAfter = false,
    this.ends = false,
  });

  final String text;
  final _Turn turn;
  final double before, after;

  /// How much of that way is due to a letter before it that gets or loses its
  /// capital: it makes that part as the letter changes, not sooner.
  final double cased;
  final bool litBefore, litAfter;

  /// Where it is, once the word has made room so far ([moves]) and its
  /// capital has changed so far ([capital]). (Room is made before a wider
  /// letter comes, and closed after it went.)
  double at(double moves, double capital) =>
      lerpDouble(before, after - cased, moves)! +
      cased *
          (cased > 0
              ? StageTiming.smooth(2 * capital)
              : StageTiming.smooth(2 * capital - 1));

  /// How much shows of a letter that only gets or loses its capital: the old
  /// one goes as the new one comes, never both to be read.
  double capitalAt(double turned) => turn == _Turn.newCase
      ? StageTiming.smooth((turned - 0.25) / 0.75)
      : 1 - StageTiming.smooth(turned / 0.75);

  /// The punctuation at the word's end.
  final bool ends;

  /// Whether it is there in the end.
  bool get isNew => turn != _Turn.goes && turn != _Turn.wasCase;
}

/// How a word of the sentence gets from where it was to where it will be.
class _Way {
  const _Way({
    required this.a,
    required this.b,
    required this.side,
    required this.jumps,
    required this.waits,
    required this.follows,
    required this.apart,
    required this.runs,
  });

  final StandingPart? a, b;

  /// It flies over (−1) or under (1) the line; null: it stays on it.
  final int? side;

  /// It leaves, and comes in at its new place.
  final bool jumps;

  /// Its place follows from the pressed word: it waits over the line for it.
  final bool waits;

  /// What it turns into follows from the pressed word.
  final bool follows;

  /// It has no part in what happens.
  final bool apart;
  final List<_Run> runs;

  ({StandingPart? a, StandingPart? b, int? side}) get places =>
      (a: a, b: b, side: side);
}

/// Words that came from the key, where they stand.
class _Landed {
  const _Landed({
    required this.given,
    required this.words,
    required this.turns,
    required this.was,
    required this.runs,
  });

  /// Which of the key's words it is.
  final int given;
  final List<StandingWord> words;

  /// It landed as it stands on the key, and turns here.
  final bool turns;

  /// How wide it was as it landed.
  final double was;
  final List<_Run> runs;
}

/// The same on their way.
class _InAir {
  const _InAir({
    required this.first,
    required this.last,
    required this.flight,
    required this.was,
    required this.now,
    required this.runs,
  });

  /// Its places in the sentence.
  final int first, last;
  final TileFlight flight;
  final double was, now;
  final List<_Run> runs;
}

typedef _Mark = ({StandingWord word, Rect box});
typedef _Tag = ({String text, Offset at});

/// What a rule draws round the words of a state: soft marks, lines, tags.
class _Signs {
  _Signs(this.sentence, this.state, this.layout, this.plainTiles);

  final StandingSentence sentence;
  final StateCast state;
  final SentenceLayout layout;
  final bool plainTiles;

  StageMeasure get _measure => layout.measure;

  /// The places that decide.
  late final causes = {for (final line in state.lines) line.cause};

  Rect _boxOf(StandingWord w, LetterRange r) => Rect.fromLTRB(
    w.box.left + _measure.before(w.text, r.from),
    w.box.top,
    w.box.left + _measure.before(w.text, r.to),
    w.box.bottom,
  );

  /// The soft marks. (On a tile whose words all light as a whole there are
  /// none: the tile says it.)
  late final List<_Mark> marks = () {
    final quiet = {
      for (final t in sentence.tiles)
        if (plainTiles || t.words.every((at) => sentence.words[at].litWhole))
          ...t.words,
    };
    return [
      for (final w in sentence.words)
        if (!quiet.contains(w.at))
          for (final r in w.lit) (word: w, box: _boxOf(w, r)),
    ];
  }();

  /// Whether the same mark stands here at the same place.
  bool has(_Mark mark) => marks.any(
    (m) =>
        m.word.text == mark.word.text &&
        m.word.article == mark.word.article &&
        (m.box.left - mark.box.left).abs() < 0.5 &&
        (m.box.right - mark.box.right).abs() < 0.5 &&
        m.word.line == mark.word.line,
  );

  /// The letters a line starts or ends at.
  Rect _ends(int at, {required bool first}) {
    final w = sentence.words[at];
    final box = _boxOf(
      w,
      w.lit.isEmpty
          ? (from: 0, to: bareLength(w.text))
          : first
          ? w.lit.first
          : w.lit.last,
    );
    return w.given
        ? Rect.fromLTRB(
            box.left,
            box.top - SentenceLayout.padOver,
            box.right,
            box.bottom + SentenceLayout.padOver,
          )
        : box;
  }

  late final List<(CastLine, Path)> lines = [
    for (final (n, line) in state.lines.indexed)
      () {
        final a = sentence.words[line.from], b = sentence.words[line.to];
        final from = _ends(line.from, first: false);
        final to = _ends(line.to, first: !line.bracket);
        final sameLine = a.line == b.line;
        return (
          line,
          line.bracket
              ? RuleLines.bracket(
                  from,
                  to,
                  sameLine: sameLine,
                  left: sentence.words.map((w) => w.box.left).reduce(math.min),
                  right: [
                    for (final w in sentence.words)
                      if (w.line == a.line) w.box.right,
                  ].reduce(math.max),
                )
              : RuleLines.link(
                  from,
                  to,
                  sameLine: sameLine,
                  deeper: 5.0 * n,
                  clear: RuleLines.gap + 1,
                ),
        );
      }(),
  ];

  PosedLine pose((CastLine, Path) line, double drawn, double opacity) => (
    path: line.$2,
    drawn: drawn,
    opacity: opacity,
    end: line.$1.end,
    back: line.$1.back,
  );

  late final List<_Tag> tags = [
    for (final w in sentence.words)
      if (w.tag case final tag?)
        (
          text: tag,
          at: Offset(
            w.box.left + _measure.before(w.text, bareLength(w.text)) / 2,
            w.box.bottom + SentenceLayout.tagOver,
          ),
        ),
  ];
}
