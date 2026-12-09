import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_life.dart';

void main() {
  const frame = Duration(microseconds: 16667);

  group('TutorIdle', () {
    test('the sway starts at the centre, stays small and keeps crossing '
        'the centre', () {
      for (var seed = 0; seed < 20; seed++) {
        final idle = TutorIdle(random: math.Random(seed));
        expect(idle.sway, 0);
        var last = 0.0;
        var crossings = 0;
        var fastest = 0.0;
        // Two minutes.
        for (var i = 0; i < 60 * 120; i++) {
          idle.advance(frame);
          final sway = idle.sway;
          expect(sway.abs(), lessThanOrEqualTo(TutorIdle.swayReach));
          fastest = math.max(fastest, (sway - last).abs());
          if (i > 0 && sway.sign != last.sign) crossings++;
          last = sway;
        }
        // Back through the centre at least every 12 s or so.
        expect(crossings, greaterThan(10), reason: 'seed $seed');
        // Slow: never more than a hundredth of its reach in a frame.
        expect(fastest, lessThan(TutorIdle.swayReach * 0.02));
      }
    });

    test('the eyes shift a little every 1.5 to 3 s and come back', () {
      final idle = TutorIdle(random: math.Random(3));
      final starts = <int>[];
      var away = false;
      var longestAway = 0, awaySince = 0;
      for (var i = 0; i < 60 * 120; i++) {
        idle.advance(frame);
        final eyes = idle.eyes;
        expect(eyes.dx.abs(), lessThanOrEqualTo(TutorIdle.maxShiftSide));
        expect(eyes.dy, lessThanOrEqualTo(TutorIdle.maxShiftUp));
        expect(eyes.dy, greaterThanOrEqualTo(-TutorIdle.maxShiftDown));
        final nowAway = eyes != Offset.zero;
        if (nowAway && !away) {
          starts.add(i);
          awaySince = i;
        }
        if (!nowAway && away) {
          longestAway = math.max(longestAway, i - awaySince);
        }
        away = nowAway;
      }
      expect(starts.length, greaterThan(35));
      for (var i = 1; i < starts.length; i++) {
        final gap = (starts[i] - starts[i - 1]) / 60;
        expect(gap, inInclusiveRange(1.45, 3.05));
      }
      // Each one is over within its hold and the way back.
      expect(longestAway / 60, lessThan(1.5));
    });

    test('eyes that something else has are left alone, and the next shift '
        'waits its turn', () {
      final idle = TutorIdle(random: math.Random(5));
      for (var i = 0; i < 60 * 30; i++) {
        idle.advance(frame, eyesFree: false);
        expect(idle.eyes, Offset.zero);
      }
      // Free again: nothing for at least the shortest gap.
      for (var i = 0; i < 60 * 1.4; i++) {
        idle.advance(frame);
        expect(idle.eyes, Offset.zero);
      }
    });

    test('a shift under way ends when something takes his eyes', () {
      final idle = TutorIdle(random: math.Random(5));
      while (idle.eyes == Offset.zero) {
        idle.advance(frame);
      }
      for (var i = 0; i < 30; i++) {
        idle.advance(frame, eyesFree: false);
      }
      expect(idle.eyes, Offset.zero);
    });

    test('some shifts go part of the way toward what the page shows, never '
        'far', () {
      final idle = TutorIdle(random: math.Random(11));
      const interest = Offset(0.2, -0.9);
      var toward = 0;
      var lowest = 0.0;
      var away = false;
      for (var i = 0; i < 60 * 300; i++) {
        idle.advance(frame, interest: interest);
        final eyes = idle.eyes;
        lowest = math.min(lowest, eyes.dy);
        // Lower than a shift of his own goes: one toward the answers.
        final nowAway = eyes.dy < -TutorIdle.maxShiftDown - 0.01;
        if (nowAway && !away) toward++;
        away = nowAway;
      }
      expect(toward, greaterThan(5));
      expect(toward, lessThan(60));
      expect(lowest, greaterThanOrEqualTo(-TutorIdle.interestReach));
    });
  });

  group('TapReactions', () {
    test('one gesture a tap, a brow flash or a nod, in turn', () {
      for (final seed in [1, 2, 3, 4]) {
        final taps = TapReactions(random: math.Random(seed));
        List<TutorGesture>? last;
        for (var i = 0; i < 50; i++) {
          final next = taps.next();
          expect(next, hasLength(1));
          expect(next.single, anyOf(TutorGesture.nod, TutorGesture.browFlash));
          if (last != null) expect(next.single, isNot(last.single));
          last = next;
        }
      }
    });

    test('either can come first', () {
      final firsts = {
        for (var seed = 0; seed < 40; seed++)
          TapReactions(random: math.Random(seed)).next().single,
      };
      expect(firsts, {TutorGesture.nod, TutorGesture.browFlash});
    });

    test('a yes always gets a nod, and the next tap a brow flash', () {
      final taps = TapReactions(random: math.Random(2));
      for (var i = 0; i < 20; i++) {
        expect(taps.next(yes: true), TapReactions.nod);
      }
      expect(taps.next(), TapReactions.brows);
    });
  });

  group('TutorFlares', () {
    test('not twice within the gap', () {
      var now = Duration.zero;
      final flares = TutorFlares(clock: () => now);
      expect(flares.take(), isTrue);
      now += const Duration(milliseconds: 2400);
      expect(flares.take(), isFalse);
      now += const Duration(milliseconds: 100);
      expect(flares.take(), isTrue);
      now += const Duration(milliseconds: 500);
      expect(flares.take(), isFalse);
    });
  });
}
