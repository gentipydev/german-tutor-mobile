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

    test('some blinks come as pairs, some stop half way, never both', () {
      final blinks = TutorBlinks(random: math.Random(6));
      var all = 0, pairs = 0, halves = 0;
      for (var t = Duration.zero; t < const Duration(hours: 1); t += _frame) {
        final b = blinks.advance(_frame);
        if (b == null) continue;
        all++;
        if (b.twice) pairs++;
        if (b.half) halves++;
        expect(b.twice && b.half, isFalse);
      }
      expect(pairs / all, closeTo(TutorBlinks.doubleShare, 0.05));
      expect(halves / all, closeTo(TutorBlinks.halfShare, 0.05));
    });

    test('knows how long ago the last blink was, its own or a played one', () {
      final blinks = TutorBlinks(random: math.Random(5));
      expect(blinks.sinceLast, greaterThan(const Duration(minutes: 1)));
      blinks.played();
      expect(blinks.sinceLast, Duration.zero);
      for (var i = 0; i < 10; i++) {
        blinks.advance(_frame);
      }
      expect(blinks.sinceLast, _frame * 10);
      var t = Duration.zero;
      while (blinks.advance(_frame) == null) {
        t += _frame;
        expect(t, lessThan(TutorBlinks.maxGap * 2));
      }
      expect(blinks.sinceLast, Duration.zero);
      // A held one (a mood that blinks by itself) is no blink.
      final held = TutorBlinks(random: math.Random(5))..played();
      for (var i = 0; i < 1000; i++) {
        held.advance(_frame, hold: true);
      }
      expect(held.sinceLast, _frame * 1000);
    });
  });

  group('NodGaze', () {
    List<double> run(NodGaze gaze, Duration total) => [
      for (var t = Duration.zero; t < total; t += _frame)
        (gaze..advance(_frame)).dy,
    ];

    test('dips the eyes with the nod and brings them back, eased', () {
      final gaze = NodGaze();
      expect(gaze.dy, 0);
      expect(gaze.start(), isTrue);
      final dys = run(gaze, NodGaze.length + _frame * 3);
      final low = dys.reduce(math.min);
      expect(low, closeTo(-NodGaze.depth, 0.002));
      // Lowest when the head is (the delay plus the way down).
      final lowAt = _frame * (dys.indexOf(low) + 1);
      expect(
        (lowAt - NodGaze.delay - NodGaze.down).inMilliseconds.abs(),
        lessThanOrEqualTo(_frame.inMilliseconds),
      );
      // Down, then back up: no wobble on either side.
      final i = dys.indexOf(low);
      for (var k = 1; k <= i; k++) {
        expect(dys[k], lessThanOrEqualTo(dys[k - 1] + 1e-12));
      }
      for (var k = i + 1; k < dys.length; k++) {
        expect(dys[k], greaterThanOrEqualTo(dys[k - 1] - 1e-12));
      }
      // Soft: no frame moves the eyes by much, and it ends at rest.
      for (var k = 1; k < dys.length; k++) {
        expect((dys[k] - dys[k - 1]).abs(), lessThan(0.012));
      }
      expect(dys.last, 0);
      expect(gaze.playing, isFalse);
    });

    test('a nod while one plays is ignored; after it, one starts again', () {
      final gaze = NodGaze()..start();
      run(gaze, const Duration(milliseconds: 300));
      final before = gaze.dy;
      expect(gaze.start(), isFalse);
      expect(gaze.dy, before);
      run(gaze, NodGaze.length);
      expect(gaze.playing, isFalse);
      expect(gaze.start(), isTrue);
    });

    test('reset puts the eyes back at once', () {
      final gaze = NodGaze()..start();
      run(gaze, const Duration(milliseconds: 500));
      expect(gaze.dy, lessThan(0));
      gaze.reset();
      expect(gaze.dy, 0);
      expect(gaze.playing, isFalse);
    });
  });

  group('ProudNod', () {
    test('skips a nod while Proud nods by itself, then lets nods through', () {
      final proud = ProudNod()..moodChanged(TutorMood.proud);
      expect(proud.skips(TutorGesture.nod), isTrue);
      proud.advance(ProudNod.own - _frame);
      expect(proud.skips(TutorGesture.nod), isTrue);
      proud.advance(_frame);
      expect(proud.skips(TutorGesture.nod), isFalse);
    });

    test('never skips another gesture, nor a nod in another mood', () {
      final proud = ProudNod()..moodChanged(TutorMood.proud);
      for (final gesture in TutorGesture.values) {
        if (gesture == TutorGesture.nod) continue;
        expect(proud.skips(gesture), isFalse, reason: gesture.name);
      }
      for (final mood in TutorMood.values) {
        if (mood == TutorMood.proud) continue;
        final other = ProudNod()..moodChanged(mood);
        expect(other.skips(TutorGesture.nod), isFalse, reason: mood.name);
      }
    });

    test('leaving Proud early lets nods through at once', () {
      final proud = ProudNod()..moodChanged(TutorMood.proud);
      proud.advance(const Duration(milliseconds: 800));
      proud.moodChanged(TutorMood.welcome);
      expect(proud.skips(TutorGesture.nod), isFalse);
    });

    test('taking Proud on again starts its own nod again', () {
      final proud = ProudNod()..moodChanged(TutorMood.proud);
      proud.advance(ProudNod.own);
      expect(proud.skips(TutorGesture.nod), isFalse);
      proud
        ..moodChanged(TutorMood.attentive)
        ..moodChanged(TutorMood.proud);
      expect(proud.skips(TutorGesture.nod), isTrue);
    });
  });
}
