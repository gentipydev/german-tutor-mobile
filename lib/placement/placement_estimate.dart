import 'dart:math' as math;

import '../learner/learner_profile.dart';
import 'placement_items.dart';

/// How a card went.
enum PlacementOutcome {
  right,
  wrong,

  /// The "Weiß nicht" card.
  unsure;

  String get wire => name;
}

/// Nico's estimate of the learner's level from the placement check's cards:
/// a small adaptive test (2026-12-10).
///
/// His belief is a distribution over an ability scale from 0 to 5, a band
/// per level (A0 below 1 … B2 from 4), starting around the level the learner
/// gave him in onboarding. Each answer reweighs it by how likely that answer
/// is at each ability (a three-parameter logistic model: guessing, a slip
/// now and then). The next card is the unused one nearest just below his
/// current guess, so about six in ten land: a check that feels doable, not
/// a run of misses.
///
/// Seven cards, the first a warm-up a band below their own level; a
/// beginner may stop after five (his belief that they are new to German is
/// at least [beginnerSure]), and three "Weiß nicht" in a row end it too. At
/// most one card of a family (cards that teach each other, since a wrong
/// answer shows the right one), and no kind twice in a row when another fits
/// nearly as well.
///
/// Deterministic: ties are broken by a fixed draw per card from [random],
/// so [peek] can say what would come next after each possible answer (the
/// page loads those clips ahead).
///
/// The simulation in `test/placement/placement_estimate_test.dart` holds it
/// to its accuracy: within one band ≥ 97 % (B2 ≥ 92 %) and the exact band
/// about six times in ten, which is what ten-odd cards can tell.
class PlacementEstimate {
  PlacementEstimate({
    required CefrLevel self,
    List<PlacementItem> bank = PlacementItems.all,
    math.Random? random,
  }) : self = _clampSelf(self),
       _bank = List.unmodifiable(bank) {
    final draw = random ?? math.Random();
    for (final item in _bank) {
      _tie[item.id] = draw.nextDouble();
    }
    final mu = _bandIndex(this.self) + 0.5;
    _belief = [
      for (final t in grid) math.exp(-0.5 * math.pow((t - mu) / priorSd, 2)),
    ];
    _normalise(_belief);
  }

  /// The level the learner gave in onboarding (A0–B1; anything above is
  /// treated as B1, though the check is only offered up to B1).
  final CefrLevel self;
  final List<PlacementItem> _bank;

  /// The ability scale, 0 to 5 in steps of 0.05.
  static final grid = List<double>.generate(101, (i) => i * 0.05);

  static const length = 7;
  static const earliestEnd = 5;
  static const beginnerSure = 0.85;
  static const unsureRunEnds = 3;

  /// The answer model and the prior's spread.
  static const discrimination = 1.8;
  static const upper = 0.95;
  static const priorSd = 1.1;

  /// Cards are picked this far below the current guess.
  static const aimBelow = 0.25;

  /// What another card of the same kind as the last one costs in the pick.
  static const sameKindCost = 0.6;

  static const levels = [
    CefrLevel.a0,
    CefrLevel.a1,
    CefrLevel.a2,
    CefrLevel.b1,
    CefrLevel.b2,
  ];

  late List<double> _belief;
  final _tie = <String, double>{};
  final _used = <String>{};
  final _families = <String>{};
  final _answers = <({PlacementItem item, PlacementOutcome outcome, int ms})>[];
  PlacementKind? _lastKind;
  int _unsureRun = 0;

  /// The cards answered so far, in order.
  List<({PlacementItem item, PlacementOutcome outcome, int ms})> get answers =>
      List.unmodifiable(_answers);

  int get answered => _answers.length;

  /// No card left to give: the check is over.
  bool get done => _over(_belief, answered, _unsureRun, _used, _families);

  /// The next card is the last one (its number is [length]).
  bool get nextIsLast => !done && answered == length - 1;

  /// Ended before [length] cards (a beginner, or "Weiß nicht" in a row).
  bool get endedEarly => done && answered < length;

  /// The card to show now; null once [done].
  PlacementItem? next() =>
      done ? null : _pick(_belief, _used, _families, _lastKind, answered);

  /// What would come after [item] if it were answered [outcome] (null: the
  /// check would end), without answering it.
  PlacementItem? peek(PlacementItem item, PlacementOutcome outcome) {
    final belief = _updated(_belief, item, outcome);
    final count = answered + 1;
    final run = outcome == PlacementOutcome.unsure ? _unsureRun + 1 : 0;
    final used = {..._used, item.id};
    final families = {..._families, ?item.family};
    if (_over(belief, count, run, used, families)) return null;
    return _pick(belief, used, families, item.kind, count);
  }

  /// [item] was answered [outcome], after [ms].
  void answer(PlacementItem item, PlacementOutcome outcome, {int ms = 0}) {
    assert(!_used.contains(item.id), '${item.id} was answered already');
    _belief = _updated(_belief, item, outcome);
    _used.add(item.id);
    if (item.family case final family?) _families.add(family);
    _lastKind = item.kind;
    _unsureRun = outcome == PlacementOutcome.unsure ? _unsureRun + 1 : 0;
    _answers.add((item: item, outcome: outcome, ms: ms));
  }

  /// His estimate: the band his belief weighs most.
  CefrLevel get estimate {
    final mass = List<double>.filled(levels.length, 0);
    for (var i = 0; i < grid.length; i++) {
      mass[_bandOf(grid[i])] += _belief[i];
    }
    var best = 0;
    for (var b = 1; b < mass.length; b++) {
      if (mass[b] > mass[best]) best = b;
    }
    return levels[best];
  }

  /// His current guess on the ability scale (the belief's mean).
  double get mean => _mean(_belief);

  /// How sure he is that they are new to German (ability below 1).
  double get beginner => _below(_belief, 1);

  // ---- The model ----------------------------------------------------------

  /// How likely a right answer to [item] is at ability [theta].
  static double chanceRight(PlacementItem item, double theta) =>
      item.guess + (upper - item.guess) * _knows(item, theta);

  static double _knows(PlacementItem item, double theta) =>
      1 / (1 + math.exp(-discrimination * (theta - item.band.b)));

  static double _likelihood(
    PlacementItem item,
    PlacementOutcome outcome,
    double theta,
  ) => switch (outcome) {
    PlacementOutcome.right => chanceRight(item, theta),
    PlacementOutcome.wrong => 1 - chanceRight(item, theta),
    // "Weiß nicht": they didn't know it, and didn't guess.
    PlacementOutcome.unsure => 1 - upper * _knows(item, theta),
  };

  static List<double> _updated(
    List<double> belief,
    PlacementItem item,
    PlacementOutcome outcome,
  ) {
    final next = [
      for (var i = 0; i < grid.length; i++)
        belief[i] * _likelihood(item, outcome, grid[i]),
    ];
    _normalise(next);
    return next;
  }

  bool _over(
    List<double> belief,
    int count,
    int unsureRun,
    Set<String> used,
    Set<String> families,
  ) {
    if (count >= length) return true;
    if (count >= earliestEnd && _below(belief, 1) >= beginnerSure) return true;
    if (unsureRun >= unsureRunEnds) return true;
    // No card left to give (only with a bank smaller than the check).
    return !_bank.any((i) => _free(i, used, families));
  }

  PlacementItem? _pick(
    List<double> belief,
    Set<String> used,
    Set<String> families,
    PlacementKind? lastKind,
    int count,
  ) {
    final target = count == 0 ? _warmUp.b : _mean(belief) - aimBelow;
    PlacementItem? best;
    var bestScore = double.infinity;
    for (final item in _bank) {
      if (!_free(item, used, families)) continue;
      var score = (item.band.b - target).abs();
      if (item.kind == lastKind) score += sameKindCost;
      score += _tie[item.id]! * 1e-6;
      if (score < bestScore) {
        bestScore = score;
        best = item;
      }
    }
    return best;
  }

  static bool _free(
    PlacementItem item,
    Set<String> used,
    Set<String> families,
  ) =>
      !used.contains(item.id) &&
      (item.family == null || !families.contains(item.family));

  /// The first card: a band below their own level, so it lands.
  PlacementBand get _warmUp => switch (self) {
    CefrLevel.a0 || CefrLevel.a1 => PlacementBand.start,
    CefrLevel.a2 => PlacementBand.a1,
    _ => PlacementBand.a2,
  };

  static CefrLevel _clampSelf(CefrLevel level) => switch (level) {
    CefrLevel.b2 || CefrLevel.c1 => CefrLevel.b1,
    _ => level,
  };

  static int _bandIndex(CefrLevel level) => levels.indexOf(level);

  static int _bandOf(double theta) =>
      math.min(theta.floor(), levels.length - 1);

  static double _mean(List<double> belief) {
    var m = 0.0;
    for (var i = 0; i < grid.length; i++) {
      m += grid[i] * belief[i];
    }
    return m;
  }

  static double _below(List<double> belief, double theta) {
    var p = 0.0;
    for (var i = 0; i < grid.length; i++) {
      if (grid[i] < theta) p += belief[i];
    }
    return p;
  }

  static void _normalise(List<double> values) {
    final total = values.fold(0.0, (a, b) => a + b);
    for (var i = 0; i < values.length; i++) {
      values[i] /= total;
    }
  }
}
