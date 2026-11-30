import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_life.dart';

const _frame = Duration(milliseconds: 16);

void main() {
  group('TutorBlinks', () {
    List<Duration> times(TutorBlinks blinks, {bool talking = false}) {
      final out = <Duration>[];
      for (var t = Duration.zero; t < const Duration(minutes: 5); t += _frame) {
        if (blinks.advance(_frame, talking: talking) != null) out.add(t);
      }
      return out;
    }

    test('waits between minGap and maxGap, never in a fixed rhythm', () {
      final at = times(TutorBlinks(random: math.Random(1)));
      final gaps = [for (var i = 1; i < at.length; i++) at[i] - at[i - 1]];
      expect(gaps, isNotEmpty);
      for (final gap in gaps) {
        expect(gap, greaterThanOrEqualTo(TutorBlinks.minGap - _frame));
        expect(gap, lessThanOrEqualTo(TutorBlinks.maxGap + _frame * 2));
      }
      expect(
        gaps.map((g) => g.inMilliseconds ~/ 100).toSet().length,
        greaterThan(10),
      );
    });

    test('blinks more often while talking', () {
      final quiet = times(TutorBlinks(random: math.Random(2)));
      final talking = times(TutorBlinks(random: math.Random(2)), talking: true);
      expect(talking.length, greaterThan(quiet.length));
    });

    test('a blink played by someone else restarts the wait', () {
      final blinks = TutorBlinks(random: math.Random(3));
      for (var t = Duration.zero; t < const Duration(minutes: 1); t += _frame) {
        if (t.inMilliseconds % 2000 < 16) blinks.played();
        expect(blinks.advance(_frame), isNull);
      }
    });

    test('taking on the warm smile, which blinks as it comes, restarts the '
        'wait; other moods don\'t', () {
      final blinks = TutorBlinks(random: math.Random(3));
      for (var t = Duration.zero; t < const Duration(minutes: 1); t += _frame) {
        if (t.inMilliseconds % 2000 < 16) blinks.took(TutorMood.welcome);
        expect(blinks.advance(_frame), isNull);
      }
      for (final mood in TutorMood.values) {
        if (mood == TutorMood.welcome) continue;
        final seen = TutorBlinks(random: math.Random(3));
        final left = TutorBlinks(random: math.Random(3));
        for (
          var t = Duration.zero;
          t < const Duration(seconds: 20);
          t += _frame
        ) {
          if (t.inMilliseconds % 2000 < 16) seen.took(mood);
          expect(seen.advance(_frame), left.advance(_frame), reason: mood.name);
        }
      }
    });

    test('a mood that blinks by itself holds them back', () {
      final blinks = TutorBlinks(random: math.Random(4));
      for (var t = Duration.zero; t < const Duration(minutes: 1); t += _frame) {
        expect(blinks.advance(_frame, hold: true), isNull);
      }
    });
  });

  group('speakingSmile', () {
    test('never widens a rounded shape or a mouth handed back', () {
      for (final mood in TutorMood.values) {
        for (final v in [TutorViseme.round, TutorViseme.sh, TutorViseme.rest]) {
          expect(speakingSmile(mood, v), 0, reason: '$mood $v');
        }
      }
    });

    test('warm moods smile, calm and choreographed ones keep their shape', () {
      expect(
        speakingSmile(TutorMood.happy, TutorViseme.open),
        greaterThan(0.4),
      );
      for (final mood in [
        TutorMood.neutral,
        TutorMood.thinking,
        TutorMood.attentive,
        TutorMood.hello,
        TutorMood.welcome,
      ]) {
        for (final v in TutorViseme.values) {
          expect(speakingSmile(mood, v), 0);
        }
      }
    });

    test('stays a mouthWide value', () {
      for (final mood in TutorMood.values) {
        for (final v in TutorViseme.values) {
          expect(speakingSmile(mood, v), inInclusiveRange(0, 1));
        }
      }
    });

    test('eases in, lets go faster, and settles exactly', () {
      final up = easeSmile(0, 0.5, _frame);
      final down = easeSmile(0.5, 0, _frame);
      expect(up, inExclusiveRange(0, 0.5));
      expect(0.5 - down, greaterThan(up));
      var s = 0.0;
      for (var i = 0; i < 200; i++) {
        s = easeSmile(s, 0.5, _frame);
      }
      expect(s, 0.5);
    });
  });
}
