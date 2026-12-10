import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/placement/placement_estimate.dart';
import 'package:german_tutor_mobile/placement/placement_items.dart';

/// A learner for the simulation, deliberately not the estimate's own model:
/// a flatter curve, more slips, each card harder or easier for them than its
/// band says, "Weiß nicht" now and then when they don't know, and a build
/// card's tiles partly known.
class _Learner {
  _Learner(this.theta, this.random)
    : _offset = {
        for (final item in PlacementItems.all) item.id: _gauss(random) * 0.4,
      };

  final double theta;
  final math.Random random;
  final Map<String, double> _offset;

  PlacementOutcome answer(PlacementItem item) {
    final b = item.band.b + _offset[item.id]!;
    final knows = 1 / (1 + math.exp(-1.6 * (theta - b)));
    if (random.nextDouble() < knows * (1 - 0.08)) return PlacementOutcome.right;
    if (random.nextDouble() < 0.15) return PlacementOutcome.unsure;
    final guess = item.kind == PlacementKind.build ? 0.3 : item.guess;
    return random.nextDouble() < guess
        ? PlacementOutcome.right
        : PlacementOutcome.wrong;
  }

  static double _gauss(math.Random r) =>
      math.sqrt(-2 * math.log(1 - r.nextDouble())) *
      math.cos(2 * math.pi * r.nextDouble());
}

/// What a learner of [band] (0 = A0 … 4 = B2) said they were: mostly
/// right, sometimes a band off, rarely two. A B2 never sees the check unless
/// they said B1 or A2.
CefrLevel _said(int band, math.Random r) {
  if (band == 4) return r.nextDouble() < 0.75 ? CefrLevel.b1 : CefrLevel.a2;
  final x = r.nextDouble();
  final off = x < 0.5
      ? 0
      : x < 0.7
      ? -1
      : x < 0.95
      ? 1
      : (r.nextBool() ? 2 : -2);
  return PlacementEstimate.levels[(band + off).clamp(0, 3)];
}

({CefrLevel estimate, int cards}) _run(
  _Learner learner,
  CefrLevel said,
  math.Random r,
) {
  final check = PlacementEstimate(self: said, random: r);
  for (var item = check.next(); item != null; item = check.next()) {
    check.answer(item, learner.answer(item));
  }
  return (estimate: check.estimate, cards: check.answered);
}

void main() {
  group('the simulation', () {
    for (final seed in [1, 2, 3]) {
      test(
        'seed $seed: within a band almost always, the band itself often',
        () {
          final r = math.Random(seed);
          const n = 2000;
          for (var band = 0; band < 5; band++) {
            var exact = 0, near = 0, cards = 0, error = 0;
            for (var i = 0; i < n; i++) {
              final theta = band + 0.02 + 0.96 * r.nextDouble();
              final result = _run(_Learner(theta, r), _said(band, r), r);
              final got = PlacementEstimate.levels.indexOf(result.estimate);
              if (got == band) exact++;
              if ((got - band).abs() <= 1) near++;
              cards += result.cards;
              error += got - band;
            }
            final name = PlacementEstimate.levels[band].code;
            final within = near / n, hit = exact / n, bias = error / n;
            final length = cards / n;
            expect(
              within,
              greaterThanOrEqualTo(band == 4 ? 0.92 : 0.97),
              reason: '$name within one band: $within',
            );
            final least = switch (band) {
              0 => 0.70,
              4 => 0.45,
              _ => 0.50,
            };
            expect(
              hit,
              greaterThanOrEqualTo(least),
              reason: '$name exact: $hit',
            );
            if (band < 4) {
              expect(
                bias.abs(),
                lessThanOrEqualTo(0.35),
                reason: '$name mean error: $bias',
              );
            }
            expect(
              length,
              lessThanOrEqualTo(PlacementEstimate.length),
              reason: '$name cards: $length',
            );
          }
        },
      );
    }
  });

  group('the belief', () {
    test('starts at the level they gave, higher for a higher one', () {
      var last = -1.0;
      for (final level in PlacementEstimate.levels.take(4)) {
        final check = PlacementEstimate(self: level, random: math.Random(1));
        expect(check.estimate, level);
        expect(check.mean, greaterThan(last), reason: level.code);
        last = check.mean;
      }
    });

    test('above B1 counts as B1 (the check is only offered up to it)', () {
      expect(PlacementEstimate(self: CefrLevel.c1).self, CefrLevel.b1);
    });

    test('a right answer raises it, a wrong one lowers it, '
        '"Weiß nicht" a little more', () {
      final item = PlacementItems.byId('g_bin');
      double after(PlacementOutcome outcome) {
        final check = PlacementEstimate(
          self: CefrLevel.a2,
          random: math.Random(1),
        );
        final before = check.mean;
        check.answer(item, outcome);
        return check.mean - before;
      }

      expect(after(PlacementOutcome.right), greaterThan(0));
      expect(after(PlacementOutcome.wrong), lessThan(0));
      expect(
        after(PlacementOutcome.unsure),
        lessThan(after(PlacementOutcome.wrong)),
      );
    });

    test('the estimate is the band it weighs most, A0 to B2', () {
      final check = PlacementEstimate(
        self: CefrLevel.b1,
        random: math.Random(2),
      );
      for (final id in ['g_der', 'g_kaum', 'g_deren', 't_ausgefallen']) {
        check.answer(PlacementItems.byId(id), PlacementOutcome.right);
      }
      expect(check.estimate, CefrLevel.b2);
      final beginner = PlacementEstimate(
        self: CefrLevel.a1,
        random: math.Random(2),
      );
      for (final id in ['p_kaffee', 'p_hund', 'p_banane', 't_hallo']) {
        beginner.answer(PlacementItems.byId(id), PlacementOutcome.unsure);
      }
      expect(beginner.estimate, CefrLevel.a0);
    });
  });

  group('the cards', () {
    test('the first is a warm-up a band below their level', () {
      PlacementBand first(CefrLevel level) =>
          PlacementEstimate(self: level, random: math.Random(3)).next()!.band;
      expect(first(CefrLevel.a0), PlacementBand.start);
      expect(first(CefrLevel.a1), PlacementBand.start);
      expect(first(CefrLevel.a2), PlacementBand.a1);
      expect(first(CefrLevel.b1), PlacementBand.a2);
    });

    test('seven, never one twice, at most one per family', () {
      final r = math.Random(4);
      for (var run = 0; run < 300; run++) {
        final learner = _Learner(4.9 * r.nextDouble(), r);
        final check = PlacementEstimate(self: _said(2, r), random: r);
        final seen = <String>{}, families = <String>{};
        for (var item = check.next(); item != null; item = check.next()) {
          expect(seen.add(item.id), isTrue, reason: '${item.id} twice');
          if (item.family case final family?) {
            expect(families.add(family), isTrue, reason: 'two of $family');
          }
          check.answer(item, learner.answer(item));
        }
        expect(check.answered, lessThanOrEqualTo(PlacementEstimate.length));
        expect(check.done, isTrue);
      }
    });

    test('the kinds take turns', () {
      final r = math.Random(5);
      var pairs = 0, same = 0;
      for (var run = 0; run < 300; run++) {
        final learner = _Learner(4.9 * r.nextDouble(), r);
        final check = PlacementEstimate(self: _said(1, r), random: r);
        PlacementKind? last;
        for (var item = check.next(); item != null; item = check.next()) {
          if (last != null) {
            pairs++;
            if (item.kind == last) same++;
          }
          last = item.kind;
          check.answer(item, learner.answer(item));
        }
      }
      expect(same / pairs, lessThan(0.1));
    });

    test('a beginner who knows none of it stops after five', () {
      final check = PlacementEstimate(
        self: CefrLevel.a0,
        random: math.Random(6),
      );
      for (var item = check.next(); item != null; item = check.next()) {
        check.answer(item, PlacementOutcome.wrong);
      }
      expect(check.answered, PlacementEstimate.earliestEnd);
      expect(check.endedEarly, isTrue);
      expect(check.estimate, CefrLevel.a0);
    });

    test('three "Weiß nicht" in a row end it', () {
      final check = PlacementEstimate(
        self: CefrLevel.b1,
        random: math.Random(7),
      );
      check.answer(check.next()!, PlacementOutcome.right);
      for (var i = 0; i < 3; i++) {
        check.answer(check.next()!, PlacementOutcome.unsure);
      }
      expect(check.done, isTrue);
      expect(check.answered, 4);
    });

    test('the last card is known before it comes', () {
      final check = PlacementEstimate(
        self: CefrLevel.a2,
        random: math.Random(8),
      );
      for (var i = 0; i < PlacementEstimate.length - 1; i++) {
        expect(check.nextIsLast, isFalse);
        check.answer(check.next()!, PlacementOutcome.right);
      }
      expect(check.nextIsLast, isTrue);
      check.answer(check.next()!, PlacementOutcome.wrong);
      expect(check.done, isTrue);
      expect(check.nextIsLast, isFalse);
    });

    test('peek says what comes after each answer, without answering', () {
      final r = math.Random(9);
      for (var run = 0; run < 100; run++) {
        final seed = r.nextInt(1 << 30);
        final said = _said(r.nextInt(4), r);
        final learner = _Learner(4.9 * r.nextDouble(), r);
        final check = PlacementEstimate(self: said, random: math.Random(seed));
        for (var item = check.next(); item != null; item = check.next()) {
          final outcome = learner.answer(item);
          final peeked = {
            for (final o in PlacementOutcome.values) o: check.peek(item, o),
          };
          expect(check.next(), item, reason: 'peek changed nothing');
          check.answer(item, outcome);
          expect(check.next(), peeked[outcome]);
        }
      }
    });

    test('the same draw gives the same cards', () {
      List<String> cards(int seed) {
        final check = PlacementEstimate(
          self: CefrLevel.a1,
          random: math.Random(seed),
        );
        final ids = <String>[];
        var i = 0;
        for (var item = check.next(); item != null; item = check.next()) {
          ids.add(item.id);
          check.answer(
            item,
            (i++).isEven ? PlacementOutcome.right : PlacementOutcome.wrong,
          );
        }
        return ids;
      }

      expect(cards(11), cards(11));
    });
  });
}
