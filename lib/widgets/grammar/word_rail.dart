import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/scheduler.dart';

import '../../grammar/loose_word.dart';
import '../../grammar/scene.dart';
import '../../theme/app_tokens.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/in_hand.dart';
import 'stage/stage_layout.dart';

/// Where the loose word can stand, as it is seen: behind the last word of a
/// line and before the first one of the next it is the same [place], but not
/// the same spot.
@immutable
class RailSpot {
  const RailSpot(
    this.place,
    this.line, {
    required this.opens,
    required this.ends,
    required this.docks,
  });

  /// See [LooseWord.places].
  final int place, line;

  /// Before the first word of its line; behind the last.
  final bool opens, ends;

  /// Whether a dock shows here: each place has one.
  final bool docks;
}

/// Where everything stands: the other words, and after them the mark that ends
/// their clause ([lefts]); and the middle of each spot, where the loose word
/// has its own ([middles]).
typedef RailSet = ({List<double> lefts, List<double> middles});

/// A word of the sentence as it was before ([LooseWord.before]). [other]: which
/// of the others it is; null: the loose one.
typedef RailWord = ({String text, double left, int line, int? other});

/// The words of a sentence with a loose one on their lines (2026-12-23),
/// whichever of its places is open.
///
/// The lines are broken once, with the room for the loose word's tile on each
/// of them, wherever it goes, and for a dock at every place of a line, far
/// enough from each other for a finger. So no word ever changes its line. The
/// clause it belongs to has lines of its own where that takes no more of them.
@immutable
class WordRail {
  WordRail._(
    this.ask,
    this.measure,
    this.tags,
    this.size,
    this.width,
    this._starts,
  ) {
    for (final (line, a) in _starts.indexed) {
      spots.addAll(_spotsOn(ask, line, a, _endOf(line)));
    }
    closed = lay();
    final docked = lay(docks: true);
    docks = {
      for (final (s, spot) in spots.indexed)
        if (spot.docks)
          spot.place: Offset(docked.middles[s], railOf(spot.line)),
    };
    places = [
      for (final (s, spot) in spots.indexed)
        () {
          // (Half way to the next one on its line; the outer ones reach as far
          // as the paper does.)
          double until(int other, double edge) =>
              other >= 0 &&
                  other < spots.length &&
                  spots[other].line == spot.line
              ? (closed.middles[s] + closed.middles[other]) / 2
              : edge;
          final y = middleOf(spot.line);
          return Rect.fromLTRB(
            until(s - 1, -ExerciseMetrics.inset),
            y,
            until(s + 1, width + ExerciseMetrics.inset),
            y,
          );
        }(),
    ];
  }

  /// The largest of [sizes] at which it needs at most [ExerciseMetrics.lines]
  /// lines, or is no taller than [most] ([tall]); the last one, whatever it
  /// needs then.
  factory WordRail.of(
    LooseWord ask, {
    required TextStyle Function(double size) style,
    required TextStyle tags,
    required TextScaler scaler,
    required double width,
    List<double> sizes = ExerciseMetrics.sentence,
    double Function(WordRail rail)? tall,
    double most = double.infinity,
  }) {
    late WordRail rail;
    for (final size in [...sizes, 18.0, 16.0, 14.0, 12.0, 11.0, 10.0, _least]) {
      if (size > sizes.first) continue;
      final measure = StageMeasure(style: style(size), scaler: scaler);
      final last = size <= sizes.last;
      final lines = _linesOf(ask, measure, size, width, last: last);
      // (Only a word that is wider than the paper, with large text on a small
      // phone, makes a sentence smaller than the least.)
      if (lines == null && size > _least) continue;
      rail = WordRail._(ask, measure, tags, size, width, lines ?? const [0]);
      if (last ||
          (tall != null
              ? tall(rail) <= most
              : rail.lines <= ExerciseMetrics.lines)) {
        break;
      }
    }
    return rail;
  }

  final LooseWord ask;
  final StageMeasure measure;

  /// What stands under a word of the rule: how it is written.
  final TextStyle tags;

  /// How big its words are, and how wide its lines.
  final double size, width;

  /// The other word each line begins with.
  final List<int> _starts;

  /// All spots, line by line.
  final spots = <RailSpot>[];

  /// The others alone, closed up; each spot's middle is where the tile's would
  /// be if it were the one that is open.
  late final RailSet closed;

  /// The middle of each place's dock, on the rail.
  late final Map<int, Offset> docks;

  /// How far each spot reaches along the middle of its line ([Magnet]).
  late final List<Rect> places;

  // ---- Its measures ------------------------------------------------------------

  /// Over and under its line a seated tile reaches this far; the rail is right
  /// under it, and a tag right under that.
  static const seat = 4.0, rail = 5.0, tag = 3.0;

  /// A dock, and what a finger finds of it; between the two words beside it
  /// there is at least [_dock].
  static const dot = 20.0, touch = 44.0, _dock = 24.0;

  /// The smallest its letters get, so that a very long word still has its line.
  static const _least = 9.0;

  /// Beside the loose word on its tile.
  static double _padAt(double size) =>
      size < ExerciseMetrics.sentence.last ? 12 : 16;

  /// With small letters a line may reach this far into the paper's edge, as long
  /// as a tile or docks are on it.
  static double _spillAt(double size) =>
      size <= ExerciseMetrics.sentence.last ? 12 : 0;
  double get pad => _padAt(size);

  static double _wide(LooseWord ask, StageMeasure measure) => math.max(
    measure.width(ask.word),
    measure.width(LooseWord.opening(ask.word)),
  );

  /// The tile among the answers, and as it is seated.
  late final Size tile = Size(
    (_wide(ask, measure) + 2 * pad).ceilToDouble(),
    math
        .max(ExerciseMetrics.pill, measure.height + 2 * seat + Space.xs)
        .ceilToDouble(),
  );
  late final Size seated = Size(tile.width, measure.height + 2 * seat);

  /// The loose word as it is written at [place], and how wide it is.
  String looseAt(int place) =>
      place == 0 ? LooseWord.opening(ask.word) : ask.word;
  double bareAt(int place) => measure.width(looseAt(place));

  static double _dockIn(LooseWord ask, StageMeasure measure) => [
    _dock,
    for (var i = ask.from; i < ask.to; i++)
      touch - measure.width(ask.others[i]),
  ].reduce(math.max);

  int get lines => _starts.length;
  int _endOf(int line) =>
      line + 1 < _starts.length ? _starts[line + 1] : ask.others.length;

  /// The line of the other word at [i].
  int lineOf(int i) => _starts.lastIndexWhere((start) => start <= i);

  /// So high the loose word is lifted: clear of the letters under it.
  double get lift => 0.73 * measure.height + seat;

  /// Under each line: for the rail, with a bracket or a tag under it; and where
  /// there are more lines, for a tile that is lifted between two of them, clear
  /// of the letters over it, too.
  double get _under => math.max(
    ask.show?.sign == RuleSign.place
        ? rail + tag + measure.scaler.scale(tags.fontSize! * tags.height!) + 2
        : 20,
    lines > 1 ? lift + seat - 2 : 0,
  );
  double get _pitch => measure.height + _under;
  double get height => (lines * _pitch).ceilToDouble();
  double topOf(int line) => line * _pitch;
  double middleOf(int line) => topOf(line) + measure.height / 2;
  double railOf(int line) => topOf(line) + measure.height + rail;

  /// The other word at [i] as it is written with the loose one at [place].
  String otherAt(int i, int? place) => i == 0 && place != 0
      ? LooseWord.opening(ask.others.first)
      : ask.others[i];

  // ---- Its lines ---------------------------------------------------------------

  static Iterable<RailSpot> _spotsOn(
    LooseWord ask,
    int line,
    int a,
    int b,
  ) sync* {
    final LooseWord(:from, :to) = ask;
    for (var p = math.max(a, from); p <= math.min(b, to); p++) {
      // (The clause ends with the line before; or begins with the next one.)
      if (p == a && p == to || p == b && p == from) continue;
      yield RailSpot(
        p,
        line,
        opens: p == a,
        ends: p == b,
        docks: p != a || p == from,
      );
    }
  }

  /// The word each line begins with; null: one is too wide for a line. [last]:
  /// there is no smaller size to try.
  static List<int>? _linesOf(
    LooseWord ask,
    StageMeasure measure,
    double size,
    double width, {
    required bool last,
  }) {
    final space = measure.space, dock = _dockIn(ask, measure);
    final tile = (_wide(ask, measure) + 2 * _padAt(size)).ceilToDouble();
    final bare = _wide(ask, measure), spill = _spillAt(size);
    // Whether those from [a] to [b] have room on one line, wherever the loose
    // word is.
    bool fits(int a, int b) {
      var words = space * (b - a - 1);
      for (var i = a; i < b; i++) {
        final word = ask.others[i];
        words += i > 0
            ? measure.width(word)
            : math.max(
                measure.width(word),
                measure.width(LooseWord.opening(word)),
              );
      }
      if (ask.to > a && ask.to <= b) words += measure.width(ask.mark);
      var docks = 0.0, any = false;
      for (final spot in _spotsOn(ask, 0, a, b)) {
        any = true;
        if (spot.docks) docks += dock - (spot.opens || spot.ends ? 0 : space);
      }
      if (!any) return words <= width + 0.01;
      return words + space + bare <= width + 0.01 &&
          words + math.max(tile + space, docks) <= width + spill + 0.01;
    }

    List<int>? lines({required bool clauses}) {
      final starts = [0];
      for (var i = 0; i < ask.others.length; i++) {
        final begins = clauses && (i == ask.from || i == ask.to);
        if (i > starts.last && (begins || !fits(starts.last, i + 1))) {
          starts.add(i);
        }
        if (!fits(starts.last, i + 1)) return null;
      }
      return starts;
    }

    final own = lines(clauses: true), close = lines(clauses: false);
    if (own == null || close == null) return own ?? close;
    final most = last ? ExerciseMetrics.mostLines : ExerciseMetrics.lines;
    return own.length <= math.max(most, close.length) ? own : close;
  }

  /// Everything on its line. [open]: the spot that is, [gap] wide; null: none.
  /// [docks]: each place is, as wide as its dock needs.
  RailSet lay({int? open, double gap = 0, bool docks = false}) {
    final n = ask.others.length, space = measure.space;
    final lefts = List.filled(n + 1, 0.0);
    final middles = List.filled(spots.length, 0.0);
    final place = open == null ? null : spots[open].place;
    final mark = measure.width(ask.mark), dock = _dockIn(ask, measure);
    for (final (line, a) in _starts.indexed) {
      final b = _endOf(line);
      var x = 0.0;
      // What is before the word at [i], if anything; a line's end is before the
      // word that isn't on it any more.
      void before(int i) {
        final s = spots.indexWhere((s) => s.place == i && s.line == line);
        if (s < 0) return;
        final outer = i == a;
        if (s == open) {
          middles[s] = x + gap / 2;
          x += gap;
          if (i == ask.to) {
            lefts[n] = x;
            x += mark;
          }
          x += space;
        } else if (docks && spots[s].docks) {
          final from = outer ? x : x - space;
          middles[s] = from + dock / 2;
          x = from + dock;
        } else {
          // (The mark that stands there now would go behind it.)
          middles[s] = x - (i == ask.to ? mark : 0) + tile.width / 2;
        }
      }

      for (var i = a; i < b; i++) {
        before(i);
        lefts[i] = x;
        x += measure.width(otherAt(i, place));
        if (i == ask.to - 1 && place != ask.to) {
          lefts[n] = x;
          x += mark;
        }
        x += space;
      }
      before(b);
    }
    return (lefts: lefts, middles: middles);
  }

  /// The spot at which the loose word belongs: as it is read, behind the last
  /// word of a line rather than before the first one of the next.
  late final int right = spots.indexWhere((s) => s.place == ask.at);

  /// The seat of a tile at spot [s], and the loose word there without it.
  Rect seatAt(int s) => Rect.fromCenter(
    center: Offset(closed.middles[s], middleOf(spots[s].line)),
    width: seated.width,
    height: seated.height,
  );
  Rect bareRectAt(int s) => Rect.fromCenter(
    center: Offset(
      closed.middles[s] - (tile.width - bareAt(spots[s].place)) / 2,
      middleOf(spots[s].line),
    ),
    width: bareAt(spots[s].place),
    height: measure.height,
  );

  // ---- The sentence ------------------------------------------------------------

  /// The id of a word in a [frame]: the other one at a place, the loose one,
  /// and the mark.
  static String idOf(int other) => 'word-$other';
  static const loose = 'loose', mark = 'mark';

  /// The sentence as its words stand at [lefts], with the loose one at [place]
  /// in [bare]; null: without it.
  PlacedFrame frame(
    List<double> lefts, {
    int? place,
    Rect? bare,
    RuleShow? show,
  }) {
    final words = <PlacedWord>[], whole = <List<int>>[];
    void add(String id, String text, Rect rect, int line, {bool part = false}) {
      if (part) {
        whole.last.add(words.length);
      } else {
        whole.add([words.length]);
      }
      words.add(PlacedWord(SceneWord(id, text), rect, line));
    }

    Rect at(double left, int line, String text) =>
        Rect.fromLTWH(left, topOf(line), measure.width(text), measure.height);
    final ends = lineOf(ask.to - 1);
    void marked() => ask.mark.isEmpty
        ? null
        : add(mark, ask.mark, at(lefts.last, ends, ask.mark), ends, part: true);
    for (var i = 0; i <= ask.others.length; i++) {
      if (i == place) {
        add(loose, looseAt(i), bare!, _lineAt(bare));
        if (i == ask.to) marked();
      }
      if (i == ask.others.length) break;
      final text = otherAt(i, place), line = lineOf(i);
      add(idOf(i), text, at(lefts[i], line, text), line);
      if (i == ask.to - 1 && place != ask.to) marked();
    }
    return PlacedFrame(words, show, whole: whole);
  }

  int _lineAt(Rect rect) => ((rect.center.dy - measure.height / 2) / _pitch)
      .round()
      .clamp(0, lines - 1);

  /// The finished sentence, the loose word at the spot [s].
  PlacedFrame finished(int s) => frame(
    lay(open: s, gap: bareAt(spots[s].place)).lefts,
    place: spots[s].place,
    bare: bareRectAt(s),
    show: ask.show,
  );

  /// The sentence as it is read with the loose word at [place]; null: without.
  String textAt(int? place) => place == null
      ? [
          for (var i = 0; i < ask.others.length; i++)
            otherAt(i, null) + (i == ask.to - 1 ? ask.mark : ''),
        ].join(' ')
      : ask.wordsAt(place).join(' ');

  // ---- Before ------------------------------------------------------------------

  /// The sentence as it was, on the same lines; and the mark, if it was there
  /// already. Null: it is asked right away.
  late final ({List<RailWord> words, double? mark})? was = _wasOf(ask.before);

  ({List<RailWord> words, double? mark})? _wasOf(RailBefore? before) {
    if (before == null) return null;
    final old = before.words, space = measure.space;
    final at = old.indexWhere((w) => w.other == null);
    // What ends the clause moves on its own: behind whichever word it is.
    final ends = old.lastIndexWhere(
      (w) =>
          ask.mark.isNotEmpty &&
          w.text.endsWith(ask.mark) &&
          (w.other == null || w.other == ask.to - 1),
    );
    String plain(int k) => k == ends
        ? old[k].text.substring(0, old[k].text.length - ask.mark.length)
        : old[k].text;
    int? lineAt(int k) =>
        k < 0 || k >= old.length ? null : lineOf(old[k].other!);
    ({List<RailWord> words, double? mark}) on(int loose) {
      final next = List.filled(lines, 0.0), words = <RailWord>[];
      double? mark;
      for (var k = 0; k < old.length; k++) {
        final line = k == at ? loose : lineAt(k)!, text = plain(k);
        words.add((
          text: text,
          left: next[line],
          line: line,
          other: old[k].other,
        ));
        next[line] += measure.width(text);
        if (k == ends) {
          mark = next[line];
          next[line] += measure.width(ask.mark);
        }
        next[line] += space;
      }
      return (words: words, mark: mark);
    }

    // The loose word stood behind the one before it; or, where the next line
    // begins, there, if that line has no room for it.
    final behind = lineAt(at - 1), ahead = lineAt(at + 1);
    final first = on(behind ?? ahead!);
    if (behind == null || ahead == null || ahead == behind) return first;
    final stood = first.words[at];
    return stood.left + measure.width(stood.text) > width ? on(ahead) : first;
  }
}

/// A row of things that slide along their line, each from where it is and as
/// fast as it is, on the app's one spring.
class SlidingRow extends ChangeNotifier {
  SlidingRow(TickerProvider vsync) {
    _ticker = vsync.createTicker(_tick);
  }

  late final Ticker _ticker;
  Duration _last = Duration.zero;
  List<double> _to = const [];
  var _now = <Sprung>[];

  /// Where each of them is.
  List<double> get lefts => [for (final one in _now) one.at.dx];
  bool get moving => _ticker.isActive;

  /// They are at [lefts] at once.
  void stand(List<double> lefts) {
    _ticker.stop();
    _to = lefts;
    _now = [for (final left in lefts) Sprung()..stand(Offset(left, 0))];
    notifyListeners();
  }

  /// They set off to [lefts].
  void go(List<double> lefts) {
    if (listEquals(lefts, _to)) return;
    assert(lefts.length == _now.length);
    _to = lefts;
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = now;
    if (dt <= 0) return;
    var stands = true;
    for (final (i, one) in _now.indexed) {
      final to = Offset(_to[i], 0);
      one.goOn(dt, to);
      stands = stands && one.standsAt(to);
    }
    if (stands) return stand(_to);
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
