import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../../grammar/scene.dart';
import 'stage_layout.dart';
import 'stage_timing.dart';

/// Words that fly together on one tile, on one [side] of the line.
@immutable
class Flight {
  const Flight(this.words, this.side, this.lift);

  /// Their ids, as they stand in the new sentence.
  final List<String> words;

  /// −1: over the line; 1: under it.
  final int side;

  /// How far they are lifted off it at the most.
  final double lift;
}

/// How the words of a sentence get to their places in the next one, so that
/// none ever runs into another (2026-12-23): planned once for each change.
///
/// - The heaviest run of words that keeps its order stays on the line, and
///   its words only make room; the pinned word counts half as much again, one
///   that shall rather be carried a little less.
/// - The others fly: each is lifted, carried and set down on a small solid
///   tile. Words that stand together in both sentences ("ins Kino") belong
///   together and share one.
/// - They get their way in turn: the words the new sign is about first, then
///   the shortest way. Each takes the way over the line; if it would touch
///   one that has its way already, the one under it. If it would touch there
///   too, it doesn't fly: it leaves, and comes in at its new place.
/// - So does a word that keeps its order but has to change its line.
/// - A word caught in the air by another change flies on, before all others
///   and on its side of the line. Until it is down the pinned word doesn't
///   move, whatever has to pass it.
@immutable
class FlightPlan {
  const FlightPlan._(this.flights, this.fading, this._flightOf, this._groupOf);

  /// The plan for going from [a], as it stands now, to [b]. [carry]: the words
  /// (their ids) that shall rather be carried than stay, where as many others
  /// could go instead. [room]: so much of it there is over the first line; what is
  /// carried over that is lifted no further.
  factory FlightPlan.of(
    PlacedFrame a,
    PlacedFrame b,
    StageMeasure measure, {
    Set<String> carry = const {},
    double room = double.infinity,
  }) {
    final plan = FlightPlan._plan(a, b, measure, const {}, room);
    if (carry.isEmpty) return plan;
    // (Not where another word would only leave and come in again for it.)
    final other = FlightPlan._plan(a, b, measure, carry, room);
    return other.flights.isEmpty || other.fading.length > plan.fading.length
        ? plan
        : other;
  }

  factory FlightPlan._plan(
    PlacedFrame a,
    PlacedFrame b,
    StageMeasure measure,
    Set<String> carry,
    double room,
  ) {
    // (By where they stand: a sentence caught on its way isn't in order.)
    final standing = [...a.words]
      ..sort(
        (x, y) => x.line != y.line
            ? x.line.compareTo(y.line)
            : x.rect.left.compareTo(y.rect.left),
      );
    final before = {for (final (i, w) in standing.indexed) w.id: i};
    final kept = [
      for (final w in b.words)
        if (before.containsKey(w.id)) w.id,
    ];
    bool keepsLine(String id) => a[id]!.line == b[id]!.line;

    // Who stays. (What is in the air already flies on.)
    final grounded = [
      for (final id in kept)
        if (a[id]!.up == 0) id,
    ];
    final pinned = grounded.length == kept.length ? 0.5 : kept.length;
    final run = heaviestRun(
      grounded,
      placeOf: (id) => before[id]!,
      weightOf: (id) =>
          1 +
          (id == b.pin ? pinned : 0) -
          (carry.contains(id) ? 0.3 : 0) +
          0.001 * b[id]!.rect.width,
    );
    final fading = {...run.where((id) => !keepsLine(id))};
    final stays = {...run.where(keepsLine)};
    // Where words of the run change their line, one that they left no room
    // for may well keep its own.
    if (fading.isNotEmpty) {
      for (final id in grounded) {
        if (run.contains(id) || !keepsLine(id)) continue;
        final passes = stays.any(
          (s) =>
              a[s]!.line == a[id]!.line &&
              (before[s]! < before[id]!) != (b.indexOf(s) < b.indexOf(id)),
        );
        if (!passes) stays.add(id);
      }
    }

    // Who flies, and with whom.
    final groups = <List<String>>[];
    for (final id in kept) {
      if (stays.contains(id) || fading.contains(id)) continue;
      final last = groups.lastOrNull?.last;
      // (By where they are: of words that are in the air already, another
      // one may be between them in the order.)
      final together =
          last != null &&
          b.indexOf(id) == b.indexOf(last) + 1 &&
          b[id]!.line == b[last]!.line &&
          a[id]!.line == a[last]!.line &&
          a[id]!.up == a[last]!.up &&
          a[id]!.rect.left > a[last]!.rect.left &&
          a[id]!.rect.left - a[last]!.rect.right < 2 * padOf(measure);
      together ? groups.last.add(id) : groups.add([id]);
    }

    // In turn: who is in the air already, the sign's words, the shortest way.
    final signed = b.signed;
    int turnOf(List<String> group) => a[group.first]!.up != 0
        ? 0
        : group.any(signed.contains)
        ? 1
        : 2;
    double wayOf(List<String> group) {
      final from = a[group.first]!, to = b[group.first]!;
      return (to.rect.left - from.rect.left).abs() +
          200 * (to.line - from.line).abs();
    }

    groups.sort((x, y) {
      final turn = turnOf(x).compareTo(turnOf(y));
      return turn != 0 ? turn : wayOf(x).compareTo(wayOf(y));
    });
    final flights = <Flight>[], lift = liftOf(measure);
    for (final group in groups) {
      final PlacedWord(:up, :line) = a[group.first]!;
      final first = math.min(line, b[group.first]!.line) == 0;
      final flight = [
        // (One that is in the air already stays on its side of the line.)
        if (up <= 0) Flight(group, -1, first ? math.min(lift, room) : lift),
        if (up > 0 || (up == 0 && flights.isNotEmpty)) Flight(group, 1, lift),
      ].where((way) => !flights.any((f) => _touch(way, f, a, b, measure)));
      flight.isEmpty ? fading.addAll(group) : flights.add(flight.first);
    }
    return FlightPlan._(
      List.unmodifiable(flights),
      Set.unmodifiable(fading),
      {
        for (final flight in flights)
          for (final id in flight.words) id: flight,
      },
      {
        for (final group in groups)
          for (final id in group) id: group,
      },
    );
  }

  /// The states of a scene laid out for their words to travel: what follows a
  /// comma on a line of its own, and where words fly, the room for it. Under a
  /// line, for one that passes below it or between two; and over the first
  /// one, where the paper has only [head] by itself.
  static StageLayout layOut(
    List<SceneFrame> frames, {
    required StageMeasure measure,
    required double maxWidth,
    required double head,
    String? pin,
  }) {
    StageLayout lay({double above = 0, double? below}) => StageLayout.of(
      frames,
      measure: measure,
      maxWidth: maxWidth,
      pin: pin,
      above: above,
      below: below,
      clauses: true,
    );

    final layout = lay();
    final (:above, :below) = roomFor(
      [
        for (final a in layout.frames)
          for (final b in layout.frames)
            if (!identical(a, b)) (a, b),
      ],
      measure: measure,
      head: head,
    );
    if (above == 0 && below == null) return layout;
    return lay(above: above, below: below);
  }

  /// The room words need that fly from one sentence to another ([changes]):
  /// [above] the first line, where the paper has only [head] by itself; and
  /// [below] each line, for one that passes below it or between two. Null:
  /// what there is does.
  static ({double above, double? below}) roomFor(
    Iterable<(PlacedFrame, PlacedFrame)> changes, {
    required StageMeasure measure,
    required double head,
    Set<String> carry = const {},
  }) {
    var over = false, between = false;
    for (final (a, b) in changes) {
      for (final flight in FlightPlan.of(a, b, measure, carry: carry).flights) {
        final id = flight.words.first;
        final line = math.min(a[id]!.line, b[id]!.line);
        if (flight.side < 0 && line == 0) over = true;
        if (flight.side > 0 || line > 0) between = true;
      }
    }
    return (
      // (Letters larger than [lift] rise further; but they stand only on a tall
      // page, and its sheet has that room by itself.)
      above: over ? math.max(0, measure.scaler.scale(lift + 4) - head) : 0,
      below: between ? StageLayout.underLine : null,
    );
  }

  /// The words that fly, those that got their way first at the front.
  final List<Flight> flights;

  /// The words that leave and come in at their new place.
  final Set<String> fading;
  final Map<String, Flight> _flightOf;
  final Map<String, List<String>> _groupOf;

  /// The flight of word [id]; null: it doesn't fly.
  Flight? operator [](String id) => _flightOf[id];

  /// The words that share a tile with word [id] while it is in the air.
  List<String>? tileOf(String id) => _groupOf[id];

  /// How high a word is lifted, before the text's scale: this much at least,
  /// and as much as its letters are large ([liftOf]).
  static const lift = 26.0;

  /// A tile reaches this far past its words, on either side.
  static const pad = 7.0;

  /// How far apart two words stay that are about to fly.
  static const _apart = 3.0;

  /// Where word [id] of a flight is along its way at [t], as if it weren't
  /// lifted.
  static Offset placeAt(String id, double t, PlacedFrame a, PlacedFrame b) =>
      Offset.lerp(
        a[id]!.rect.topLeft,
        b[id]!.rect.topLeft,
        StageTiming.along(t),
      )!;

  /// How high [flight] is at [t], as a share of its lift: negative over the line,
  /// positive under it.
  static double upAt(Flight flight, double t, PlacedFrame a) =>
      flight.side * StageTiming.upFrom(a[flight.words.first]!.up.abs(), t);

  /// The whole lift, and a tile's reach, as the text is scaled. (A tile that is
  /// lifted by the size of its letters passes clear of those that stay. By less,
  /// and it hides them: at 32 points, lifted by 26, almost a third of the verb it
  /// passes, which is the word the rule is about; 2026-12-29.)
  static double liftOf(StageMeasure measure) =>
      measure.scaler.scale(math.max(lift, measure.style.fontSize ?? lift));
  static double padOf(StageMeasure measure) => measure.scaler.scale(pad);

  /// Whether two flights would come too close: their letters, or once their
  /// tiles are solid, these.
  static bool _touch(
    Flight x,
    Flight y,
    PlacedFrame a,
    PlacedFrame b,
    StageMeasure measure,
  ) {
    // (Of a line's height, its letters fill the middle.)
    Rect boxOf(Flight f, double t, double reach) {
      final first = placeAt(f.words.first, t, a, b), last = f.words.last;
      final top = first.dy + upAt(f, t, a) * f.lift;
      return Rect.fromLTRB(
        first.dx - reach,
        top + 0.1 * measure.height,
        placeAt(last, t, a, b).dx + widthAt(last, t, a, b) + reach,
        top + 0.92 * measure.height,
      );
    }

    for (var i = 0; i <= 60; i++) {
      final t = StageTiming.landed * i / 60;
      final solid = math.max(upAt(x, t, a).abs(), upAt(y, t, a).abs()) > 0.5;
      final reach = solid ? padOf(measure) : _apart / 2;
      if (boxOf(x, t, reach).overlaps(boxOf(y, t, reach))) return true;
    }
    return false;
  }

  /// How wide a word that flies is at [t]: its own letters make room for new
  /// ones on the way.
  static double widthAt(String id, double t, PlacedFrame a, PlacedFrame b) {
    final from = a[id]!.rect.width, to = b[id]!.rect.width;
    return from + (to - from) * StageTiming.inner(t);
  }

  /// Of [ids], as they stand in the new sentence, the heaviest run that keeps
  /// its order from the old one ([placeOf]).
  static Set<String> heaviestRun(
    List<String> ids, {
    required int Function(String id) placeOf,
    required double Function(String id) weightOf,
  }) {
    // (A sentence has at most a dozen words: looking at every pair is quick.)
    final weights = <double>[], from = <int>[];
    var best = -1;
    for (final (i, id) in ids.indexed) {
      var most = 0.0, last = -1;
      for (var j = 0; j < i; j++) {
        if (placeOf(ids[j]) < placeOf(id) && weights[j] > most) {
          most = weights[j];
          last = j;
        }
      }
      weights.add(most + weightOf(id));
      from.add(last);
      if (best < 0 || weights[i] > weights[best]) best = i;
    }
    return {for (var i = best; i >= 0; i = from[i]) ids[i]};
  }
}
