import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/app_tokens.dart';

/// How a card lies, or hangs in the air, at one moment.
@immutable
class WordPose {
  const WordPose({
    required this.centre,
    this.turn = 0,
    this.scale = 1,
    this.shown = 1,
    this.tint = 1,
    this.lift = 0,
  });

  /// Where its middle is, in the field's measure.
  final Offset centre;

  /// How far it is turned (radians), and how large it is of its own size.
  final double turn, scale;

  /// How much of it is there, how much of its article's colour it has, and
  /// how far off the page it is (0: it lies on it).
  final double shown, tint, lift;

  /// [t] of the way from [a] to [b], in a straight line.
  static WordPose lerp(WordPose a, WordPose b, double t) => WordPose(
    centre: Offset.lerp(a.centre, b.centre, t)!,
    turn: a.turn + (b.turn - a.turn) * t,
    scale: a.scale + (b.scale - a.scale) * t,
    shown: a.shown + (b.shown - a.shown) * t,
    tint: a.tint + (b.tint - a.tint) * t,
    lift: a.lift + (b.lift - a.lift) * t,
  );
}

/// How a card lies in the pile: before anything is in order.
typedef PiledCard = ({Offset centre, double turn, double scale});

/// When what happens as a topic's words come ([WordSort]), in milliseconds
/// since they began. It hangs on how many there are in which group, and on
/// nothing else.
class SortTimes {
  SortTimes(this.groups) {
    final inGroup = <int, int>{};
    for (final g in groups) {
      _places.add(inGroup.update(g, (n) => n + 1, ifAbsent: () => 0));
    }
  }

  /// Which group each card is of, the groups one after the other.
  final List<int> groups;
  final _places = <int>[];

  /// A card comes over [come], [comeEach] after the one before.
  static const come = 480.0, comeEach = 45.0;

  /// All of them lie there this long, to be seen, before the first group is
  /// called.
  static const lies = 620.0;

  /// The groups are called one after the other, [groupEach] apart. Its head
  /// comes over [headIn], its light over [lightIn]; a beat later its words turn
  /// its colour over [colour], and set off [setsOff] after the call, [flyEach]
  /// apart, each on its way for [fly].
  static const groupEach = 300.0;
  static const headIn = 460.0, lightIn = 700.0;
  static const colourAfter = 70.0, colour = 240.0;
  static const setsOff = 260.0, flyEach = 70.0, fly = 900.0;

  /// A card has as good as landed after this much of its way's time.
  static const lands = 0.42;

  /// A finger touches the page: whatever is still on its way is home after this.
  static const home = Duration(milliseconds: 320);

  /// All of them have been seen, and the first group is called.
  double get sorts =>
      come + comeEach * math.max(0, groups.length - 1) * 0.6 + lies;

  /// Group [g] is called.
  double called(int g) => sorts + g * groupEach;

  /// Card [i] sets off for its place.
  double off(int i) => called(groups[i]) + setsOff + _places[i] * flyEach;

  /// Group [g]'s last card lands.
  double landsAt(int g) {
    var last = called(g);
    for (var i = 0; i < groups.length; i++) {
      if (groups[i] == g) last = math.max(last, off(i) + fly * lands);
    }
    return last;
  }

  /// The last of them has as good as landed: what else is on the page comes.
  double get landed => {...groups}.map(landsAt).fold(0, math.max);

  /// All of it.
  double get total => landed + fly * (1 - lands);
  Duration get length => Duration(milliseconds: total.ceil());

  static double part(double ms, double from, double over) =>
      ((ms - from) / over).clamp(0.0, 1.0);

  static double settled(double ms, double from, double over) =>
      AppMotion.settle.transform(part(ms, from, over));

  /// The cards from the lowest to the topmost, [ms] after they began: one that
  /// has set off passes over all that lies there.
  List<int> stackedAt(double ms) {
    double level(int i) => ms < off(i) ? 0 : off(i);
    return [for (var i = 0; i < groups.length; i++) i]..sort((a, b) {
      final higher = level(a).compareTo(level(b));
      return higher != 0 ? higher : a.compareTo(b);
    });
  }

  /// How much of group [g]'s head is there [ms] after they began.
  double headOf(int g, double ms) => settled(ms, called(g), headIn);

  /// How bright its light is: it comes up with the head, and answers once as
  /// its last word lands.
  double lightOf(int g, double ms) {
    final up = Curves.easeOut.transform(part(ms, called(g), lightIn));
    final answer = math.sin(math.pi * part(ms, landsAt(g) - 80, 760));
    return up + 0.45 * answer;
  }
}

/// A topic's words as they come (2026-12-27): scattered in the middle of the
/// page, turned this way and that, no group to be seen; then der, die and das
/// light up one after the other. The words of each turn its colour where they
/// lie, and glide to it.
///
/// First the colour, then the way: the learner sees which words belong
/// together before they go. Pure functions of the time since they began
/// ([poseOf], [SortTimes]), so that every moment can be looked at.
class WordSort {
  /// [window]: where they may lie before that.
  WordSort({
    required this.times,
    required this.homes,
    required Rect window,
    required int seed,
  }) : middle = _middleOf(window),
       pile = _pile(homes, times.groups, window, seed) {
    // They come from the middle of the pile outwards.
    final near = [for (var i = 0; i < homes.length; i++) i]
      ..sort(
        (a, b) => (pile[a].centre - middle).distance.compareTo(
          (pile[b].centre - middle).distance,
        ),
      );
    _comes = List.filled(homes.length, 0);
    for (final (n, i) in near.indexed) {
      _comes[i] = n;
    }
  }

  final SortTimes times;

  /// Where each card rests in the end.
  final List<Rect> homes;

  /// Where they come from.
  final Offset middle;

  /// How they lie before they are sorted.
  final List<PiledCard> pile;
  late final List<int> _comes;

  /// The same scatter for the same words, whenever they are opened.
  static int seedOf(Iterable<String> words) => words
      .expand((word) => word.codeUnits)
      .fold(17, (a, b) => (a * 31 + b) & 0x3fffffff);

  /// Card [i] at home.
  WordPose homeOf(int i) => WordPose(centre: homes[i].center);

  /// How card [i] is [ms] after they began.
  WordPose poseOf(int i, double ms) {
    final came = SortTimes.part(
      ms,
      _comes[i] * SortTimes.comeEach,
      SortTimes.come,
    );
    final there = AppMotion.settle.transform(came);
    final way = SortTimes.settled(ms, times.off(i), SortTimes.fly);
    final lying = pile[i], home = homes[i].center;

    // Out of the middle to where it lies, and never quite still there.
    final from =
        Offset.lerp(middle, lying.centre, 0.25 + 0.75 * there)! +
        _drift(i, ms) * (there * (1 - way));
    // From there to its place in a low bow.
    final bow =
        Offset.lerp(from, home, 0.5)! -
        Offset(0, (home - from).distance * 0.14);
    final centre =
        from * ((1 - way) * (1 - way)) +
        bow * (2 * way * (1 - way)) +
        home * (way * way);
    final small = 0.72 + (lying.scale - 0.72) * there;
    return WordPose(
      centre: centre,
      turn:
          (lying.turn * (0.4 + 0.6 * there) +
              0.012 * math.sin(ms / 620 + i) * there) *
          (1 - way),
      scale: small + (1 - small) * way,
      shown: Curves.easeOut.transform(math.min(1, came * 2.6)),
      tint: Curves.easeInOut.transform(
        SortTimes.part(
          ms,
          times.called(times.groups[i]) + SortTimes.colourAfter,
          SortTimes.colour,
        ),
      ),
      lift: 1 - way,
    );
  }

  static Offset _drift(int i, double ms) => Offset(
    2.4 * math.sin(ms / 540 + 1.7 * i),
    2.8 * math.cos(ms / 610 + 2.3 * i),
  );

  // ---- The pile ----------------------------------------------------------------

  static Offset _middleOf(Rect window) =>
      window.topLeft + Offset(window.width / 2, window.height * 0.46);

  static const _tries = 28, _rounds = 90;

  /// Between two cards that lie there: they may just touch, and every word can
  /// be read.
  static const _apart = 3.0;

  /// Loosely about the middle of [window], the groups mixed: of a few ways the
  /// one in which a word's neighbours are of other groups.
  static List<PiledCard> _pile(
    List<Rect> homes,
    List<int> groups,
    Rect window,
    int seed,
  ) {
    final n = homes.length;
    if (n == 0) return const [];
    final random = math.Random(seed);
    final middle = _middleOf(window);
    // As large as the middle of the page has room for.
    final reach = Size(
      math.min(window.width, 520) * 0.45,
      math.min(window.height * 0.40, 240),
    );
    final area = homes.fold(0.0, (a, r) => a + r.width * r.height);
    final room = math.pi * reach.width * reach.height * 0.62;
    final fits = math.sqrt(room / area).clamp(0.6, 0.96);
    final scales = [
      for (var i = 0; i < n; i++) fits * (0.86 + 0.16 * random.nextDouble()),
    ];
    // (Every other one to the left; a long one less.)
    final leans = [for (var i = 0; i < n; i++) i.isEven ? 1.0 : -1.0]
      ..shuffle(random);
    final turns = [
      for (final (i, home) in homes.indexed)
        leans[i] *
            (0.06 + 0.16 * random.nextDouble()) *
            math.min(1, 120 / home.width),
    ];
    List<Offset>? best;
    var score = double.negativeInfinity;
    for (var t = 0; t < _tries; t++) {
      final order = [for (var i = 0; i < n; i++) i]..shuffle(random);
      final start = random.nextDouble() * 2 * math.pi;
      final at = List.filled(n, Offset.zero);
      for (final (k, i) in order.indexed) {
        final out = math.sqrt((k + 0.6) / n), angle = start + k * 2.39996;
        at[i] =
            middle +
            Offset(
              reach.width * out * math.cos(angle) + 10 * random.nextDouble(),
              reach.height * out * math.sin(angle) + 10 * random.nextDouble(),
            );
      }
      _loosen(
        at,
        [
          for (final (i, home) in homes.indexed)
            _turned(home.size * scales[i], turns[i]),
        ],
        middle,
        window,
      );
      final mixed = _mixed(at, groups);
      if (mixed > score) {
        score = mixed;
        best = at;
      }
    }
    return [
      for (var i = 0; i < n; i++)
        (centre: best![i], turn: turns[i], scale: scales[i]),
    ];
  }

  /// The room a card of [size] takes that is [turn]ed.
  static Size _turned(Size size, double turn) {
    final s = math.sin(turn).abs(), c = math.cos(turn);
    return Size(
      size.width * c + size.height * s,
      size.width * s + size.height * c,
    );
  }

  /// Pushes cards apart that lie over each other, and keeps them in the window.
  static void _loosen(
    List<Offset> at,
    List<Size> sizes,
    Offset middle,
    Rect window,
  ) {
    for (var round = 0; round < _rounds; round++) {
      for (var a = 0; a < at.length; a++) {
        for (var b = a + 1; b < at.length; b++) {
          final sa = sizes[a], sb = sizes[b], way = at[b] - at[a];
          final x = (sa.width + sb.width) / 2 + _apart - way.dx.abs();
          final y = (sa.height + sb.height) / 2 + _apart - way.dy.abs();
          if (x <= 0 || y <= 0) continue;
          final push = x < y
              ? Offset((way.dx < 0 ? -1 : 1) * x, 0)
              : Offset(0, (way.dy < 0 ? -1 : 1) * y);
          at[a] -= push * 0.4;
          at[b] += push * 0.4;
        }
      }
      for (var i = 0; i < at.length; i++) {
        final size = sizes[i];
        final p = Offset.lerp(at[i], middle, 0.006)!;
        final dx = math.min(window.width / 2, size.width / 2 + 8);
        final dy = math.min(window.height / 2, size.height / 2 + 12);
        at[i] = Offset(
          p.dx.clamp(window.left + dx, window.right - dx),
          p.dy.clamp(window.top + dy, window.bottom - dy),
        );
      }
    }
  }

  /// How well the groups are mixed: a word whose nearest neighbour is of
  /// another group counts most, then how far a group's own are apart.
  static double _mixed(List<Offset> at, List<int> groups) {
    var score = 0.0;
    for (var a = 0; a < at.length; a++) {
      var near = double.infinity;
      int? nearest;
      for (var b = 0; b < at.length; b++) {
        if (a == b) continue;
        final far = (at[a] - at[b]).distance;
        if (far < near) {
          near = far;
          nearest = groups[b];
        }
        if (groups[a] == groups[b]) score += far / 400;
      }
      if (nearest != groups[a]) score += 1;
    }
    return score;
  }
}
