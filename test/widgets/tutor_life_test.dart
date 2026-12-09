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

    group('calm (login and intro)', () {
      test('single blinks only, 3 to 6 s apart, at random', () {
        final blinks = TutorBlinks(random: math.Random(7))..calm = true;
        final at = <Duration>[];
        for (var t = Duration.zero; t < const Duration(hours: 1); t += _frame) {
          final b = blinks.advance(_frame);
          if (b == null) continue;
          expect(b.twice, isFalse);
          expect(b.half, isFalse);
          at.add(t);
        }
        final gaps = [for (var i = 1; i < at.length; i++) at[i] - at[i - 1]];
        expect(gaps.length, greaterThan(500));
        for (final gap in gaps) {
          expect(gap, greaterThanOrEqualTo(TutorBlinks.calmMinGap - _frame));
          expect(gap, lessThanOrEqualTo(TutorBlinks.calmMaxGap + _frame * 2));
        }
        // Spread over the whole range, not in a rhythm.
        final seconds = gaps.map((g) => g.inMilliseconds ~/ 500).toSet();
        expect(seconds, containsAll([6, 7, 8, 9, 10, 11]));
      });

      test('one that comes due while held waits, and comes a moment after '
          'the hold ends', () {
        for (final seed in [8, 9, 10, 11]) {
          final blinks = TutorBlinks(random: math.Random(seed))..calm = true;
          blinks.played();
          // Held past its turn or nearly (he speaks, say), short of overdue...
          for (
            var t = Duration.zero;
            t < const Duration(milliseconds: 4900);
            t += _frame
          ) {
            expect(blinks.advance(_frame, hold: true), isNull);
          }
          expect(
            blinks.sinceLast,
            greaterThan(const Duration(milliseconds: 4800)),
          );
          // ...it comes 0.1 to 0.3 s after he stops.
          var after = Duration.zero;
          while (blinks.advance(_frame) == null) {
            after += _frame;
            expect(after, lessThan(const Duration(seconds: 1)));
          }
          expect(
            after,
            greaterThanOrEqualTo(TutorBlinks.calmAfterHold.$1 - _frame),
          );
          expect(
            after,
            lessThanOrEqualTo(TutorBlinks.calmAfterHold.$2 + _frame),
          );
          expect(blinks.sinceLast, Duration.zero);
        }
      });

      test(
        'as a hold ends (his line, a gesture), a blink is owed 2.5 s or '
        'more after the last, and comes 0.1 to 0.3 s later, before its turn',
        () {
          for (final seed in [3, 4, 5]) {
            final blinks = TutorBlinks(random: math.Random(seed))..calm = true;
            blinks.played();
            // Held from 1 s to 2.7 s after the last blink (a nod, say): its
            // end is soon after the last blink, so nothing is owed yet...
            var t = Duration.zero;
            for (; t < const Duration(seconds: 1); t += _frame) {
              blinks.advance(_frame);
            }
            for (; t < const Duration(milliseconds: 2400); t += _frame) {
              expect(blinks.advance(_frame, hold: true), isNull);
            }
            for (var i = 0; i < 20; i++) {
              expect(blinks.advance(_frame), isNull);
              t += _frame;
            }
            // ...then held again (he speaks) until 2.8 s after the last: owed.
            for (; t < const Duration(milliseconds: 2800); t += _frame) {
              blinks.advance(_frame, hold: true);
            }
            final released = t;
            while (blinks.advance(_frame) == null) {
              t += _frame;
              expect(
                t - released,
                lessThanOrEqualTo(TutorBlinks.calmAfterHold.$2 + _frame),
                reason: '$seed',
              );
            }
            expect(
              t - released,
              lessThanOrEqualTo(TutorBlinks.calmAfterHold.$2 + _frame),
            );
          }
        },
      );

      test('one held 5 s or more after the last comes on the first free '
          'frame', () {
        for (final seed in [21, 22, 23]) {
          final blinks = TutorBlinks(random: math.Random(seed))..calm = true;
          blinks.played();
          for (var i = 0; i < 350; i++) {
            blinks.advance(_frame, hold: true); // 5.6 s (a nod, his line)
          }
          expect(blinks.advance(_frame), isNotNull, reason: '$seed');
        }
      });

      test('handed on (calm ends) with a blink owed in a hold, it comes 0.8 '
          'to 1 s later, not the full wait', () {
        for (var seed = 31; seed < 61; seed++) {
          final blinks = TutorBlinks(random: math.Random(seed))..calm = true;
          blinks.played();
          for (var i = 0; i < 180; i++) {
            blinks.advance(_frame, hold: true); // 2.9 s: owed
          }
          blinks.calm = false;
          var t = Duration.zero;
          ({bool twice, bool half})? blink;
          while ((blink = blinks.advance(_frame)) == null) {
            t += _frame;
            expect(t, lessThan(const Duration(seconds: 2)), reason: '$seed');
          }
          // A single one, as calm's are.
          expect(blink, (twice: false, half: false), reason: '$seed');
          expect(
            t,
            greaterThanOrEqualTo(TutorBlinks.afterHandOver.$1 - _frame),
            reason: '$seed',
          );
          expect(
            t,
            lessThanOrEqualTo(TutorBlinks.afterHandOver.$2 + _frame),
            reason: '$seed',
          );
        }
      });

      test('handed on with nothing owed, the next waits its full turn', () {
        for (final seed in [41, 42, 43]) {
          final blinks = TutorBlinks(random: math.Random(seed))..calm = true;
          blinks.played();
          for (var i = 0; i < 60; i++) {
            blinks.advance(_frame, hold: true); // 1 s: not owed yet
          }
          blinks.calm = false;
          var t = Duration.zero;
          while (blinks.advance(_frame) == null) {
            t += _frame;
          }
          expect(t, greaterThanOrEqualTo(TutorBlinks.minGap - _frame));
        }
      });

      test('nothing is owed after a hold within 2.5 s of the last blink', () {
        final blinks = TutorBlinks(random: math.Random(13))..calm = true;
        blinks.played();
        for (var i = 0; i < 100; i++) {
          blinks.advance(_frame, hold: true); // 1.6 s
        }
        // Its own turn (3 to 6 s after the last), not before.
        var t = const Duration(milliseconds: 1600);
        while (blinks.advance(_frame) == null) {
          t += _frame;
        }
        expect(t, greaterThanOrEqualTo(TutorBlinks.calmMinGap - _frame));
      });

      test('held again before it comes, it waits again', () {
        final blinks = TutorBlinks(random: math.Random(12))..calm = true;
        blinks.played();
        for (var i = 0; i < 280; i++) {
          blinks.advance(_frame, hold: true); // 4.5 s: owed, not overdue
        }
        expect(blinks.advance(_frame), isNull); // the moment after starts
        for (var i = 0; i < 300; i++) {
          expect(blinks.advance(_frame, hold: true), isNull);
        }
        var n = 0;
        while (blinks.advance(_frame) == null) {
          n++;
          expect(n, lessThan(60));
        }
      });

      test('a blink played by someone else restarts the 3 to 6 s wait', () {
        final blinks = TutorBlinks(random: math.Random(9))..calm = true;
        for (
          var t = Duration.zero;
          t < const Duration(minutes: 1);
          t += _frame
        ) {
          if (t.inMilliseconds % 2900 < 16) blinks.played();
          expect(blinks.advance(_frame), isNull);
        }
      });

      test('the warm smile no longer counts as a blink', () {
        final blinks = TutorBlinks(random: math.Random(10))..calm = true;
        blinks.played();
        for (var i = 0; i < 100; i++) {
          blinks.advance(_frame);
        }
        blinks.took(TutorMood.welcome);
        expect(blinks.sinceLast, _frame * 100);
      });

      test('back out of calm, the lesson blinks are as before', () {
        final blinks = TutorBlinks(random: math.Random(6))
          ..calm = true
          ..calm = false;
        var all = 0, other = 0;
        for (var t = Duration.zero; t < const Duration(hours: 1); t += _frame) {
          final b = blinks.advance(_frame);
          if (b == null) continue;
          all++;
          if (b.twice || b.half) other++;
        }
        expect(
          other / all,
          closeTo(TutorBlinks.doubleShare + TutorBlinks.halfShare, 0.06),
        );
      });
    });
  });

  group('TutorGestureLength', () {
    test("each gesture's length is its Rive animation's (60 fps)", () {
      int frames(TutorGesture g) =>
          (g.length.inMicroseconds * 60 / 1e6).round();
      expect(frames(TutorGesture.nod), 78);
      expect(frames(TutorGesture.browFlash), 31);
      expect(frames(TutorGesture.tilt), 84);
      expect(frames(TutorGesture.bounce), 126);
      expect(frames(TutorGesture.blink), 9);
      expect(frames(TutorGesture.doubleBlink), 27);
      expect(frames(TutorGesture.wink), 18);
      expect(frames(TutorGesture.halfBlink), 15);
    });
  });

  group('GestureTurns', () {
    test('one gesture that moves him at a time', () {
      var now = Duration.zero;
      final turns = GestureTurns(() => now);
      expect(turns.busy, isFalse);
      expect(turns.allows(TutorGesture.nod), isTrue);
      turns.played(TutorGesture.nod);
      expect(turns.busy, isTrue);
      for (final g in [
        TutorGesture.nod,
        TutorGesture.browFlash,
        TutorGesture.tilt,
        TutorGesture.bounce,
      ]) {
        expect(turns.allows(g), isFalse, reason: g.name);
      }
      // A blink isn't a gesture that moves him: it may come (its own rules
      // keep it out of a nod, see TutorCharacter).
      expect(turns.allows(TutorGesture.blink), isTrue);
      now = const Duration(milliseconds: 1299);
      expect(turns.allows(TutorGesture.browFlash), isFalse);
      now = const Duration(milliseconds: 1300);
      expect(turns.busy, isFalse);
      expect(turns.allows(TutorGesture.browFlash), isTrue);
      turns.played(TutorGesture.browFlash);
      now += const Duration(milliseconds: 516);
      expect(turns.allows(TutorGesture.nod), isFalse);
      now += const Duration(milliseconds: 1);
      expect(turns.allows(TutorGesture.nod), isTrue);
    });

    test('never a wink, a double or partial blink, or a flare', () {
      final turns = GestureTurns(() => Duration.zero);
      for (final g in GestureTurns.banned) {
        expect(turns.allows(g), isFalse, reason: g.name);
      }
      expect(GestureTurns.banned, {
        TutorGesture.wink,
        TutorGesture.doubleBlink,
        TutorGesture.halfBlink,
        TutorGesture.flare,
      });
    });

    test('a blink played leaves the turns alone', () {
      final turns = GestureTurns(() => Duration.zero)
        ..played(TutorGesture.blink);
      expect(turns.busy, isFalse);
      expect(turns.sinceStart, greaterThan(const Duration(hours: 1)));
    });

    test('a reaction to a tap waits 1.5 s from the last gesture\'s start; '
        'one timed to his words only for it to end', () {
      var now = Duration.zero;
      final turns = GestureTurns(() => now)..played(TutorGesture.browFlash);
      now = const Duration(milliseconds: 600);
      expect(turns.allows(TutorGesture.nod), isTrue);
      expect(turns.allowsReaction(TutorGesture.nod), isFalse);
      now = GestureTurns.reactionGap;
      expect(turns.allowsReaction(TutorGesture.nod), isTrue);
      expect(turns.sinceStart, GestureTurns.reactionGap);
    });
  });

  group('VoiceActivity', () {
    test('from a voice about to speak, for a second at most, and from his '
        'mouth moving until a second after it last moved', () {
      final lips = TutorLipSync();
      final voice = VoiceActivity();
      expect(voice.speaking(lips), isFalse);
      lips.expect();
      voice.changed(lips);
      expect(voice.speaking(lips), isTrue);
      voice.advance(const Duration(milliseconds: 999));
      expect(voice.speaking(lips), isTrue);
      voice.advance(const Duration(milliseconds: 1));
      expect(voice.speaking(lips), isFalse, reason: 'a voice that never came');
      lips.set(viseme: TutorViseme.open, level: 0.5);
      voice.changed(lips);
      expect(voice.speaking(lips), isTrue);
      // A pause inside his line (0.75 s at the longest): closed lips, then
      // his smile (rest).
      voice.advance(const Duration(milliseconds: 300));
      lips.set(viseme: TutorViseme.rest, level: 0);
      voice.changed(lips);
      voice.advance(const Duration(milliseconds: 450));
      expect(voice.speaking(lips), isTrue);
      lips.set(viseme: TutorViseme.wide, level: 0.4);
      voice.changed(lips);
      // The line ends.
      lips.stop();
      voice.changed(lips);
      voice.advance(VoiceActivity.tail - const Duration(milliseconds: 1));
      expect(voice.speaking(lips), isTrue);
      voice.advance(const Duration(milliseconds: 2));
      expect(voice.speaking(lips), isFalse);
    });

    test('a voice that stalls (its shape held, nothing moving) stops '
        'counting', () {
      final lips = TutorLipSync()..set(viseme: TutorViseme.round, level: 0.3);
      final voice = VoiceActivity()..changed(lips);
      voice.advance(const Duration(seconds: 2));
      expect(lips.viseme, TutorViseme.round);
      expect(voice.speaking(lips), isFalse);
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

  group('MoodGestures', () {
    test('skips a nod while Proud nods by itself, then lets nods through', () {
      final moods = MoodGestures()..moodChanged(TutorMood.proud);
      expect(moods.skips(TutorGesture.nod), isTrue);
      moods.advance(MoodGestures.proudOwn - _frame);
      expect(moods.skips(TutorGesture.nod), isTrue);
      moods.advance(_frame);
      expect(moods.skips(TutorGesture.nod), isFalse);
    });

    test("Reassuring's own slow nod: a nod with it is skipped, a later one "
        'plays', () {
      final moods = MoodGestures()..moodChanged(TutorMood.reassuring);
      expect(moods.skips(TutorGesture.nod), isTrue);
      moods.advance(MoodGestures.reassuringOwn);
      expect(moods.skips(TutorGesture.nod), isFalse);
    });

    test(
      'Asking holds its own head tilt: a tilt is skipped while it lasts',
      () {
        final moods = MoodGestures()..moodChanged(TutorMood.asking);
        expect(moods.skips(TutorGesture.tilt), isTrue);
        moods.advance(const Duration(seconds: 10));
        expect(moods.skips(TutorGesture.tilt), isTrue);
        expect(moods.skips(TutorGesture.nod), isFalse);
        moods.moodChanged(TutorMood.neutral);
        expect(moods.skips(TutorGesture.tilt), isFalse);
      },
    );

    test('never skips the other gestures, nor in the other moods', () {
      const own = {TutorMood.proud, TutorMood.reassuring, TutorMood.asking};
      for (final mood in TutorMood.values) {
        final moods = MoodGestures()..moodChanged(mood);
        for (final gesture in TutorGesture.values) {
          final skipped = moods.skips(gesture);
          if (!own.contains(mood) ||
              (gesture != TutorGesture.nod && gesture != TutorGesture.tilt)) {
            expect(skipped, isFalse, reason: '${mood.name} ${gesture.name}');
          }
        }
      }
    });

    test("Proud's own sequence holds the random blinks, then lets them go", () {
      final moods = MoodGestures()..moodChanged(TutorMood.proud);
      expect(moods.ownSequence, isTrue);
      moods.advance(MoodGestures.proudOwn);
      expect(moods.ownSequence, isFalse);
      moods.moodChanged(TutorMood.thinking);
      expect(moods.ownSequence, isFalse);
    });

    test('leaving a mood early lets its gesture through at once', () {
      final moods = MoodGestures()..moodChanged(TutorMood.proud);
      moods.advance(const Duration(milliseconds: 800));
      moods.moodChanged(TutorMood.welcome);
      expect(moods.skips(TutorGesture.nod), isFalse);
    });

    test('taking Proud on again starts its own nod again', () {
      final moods = MoodGestures()..moodChanged(TutorMood.proud);
      moods.advance(MoodGestures.proudOwn);
      expect(moods.skips(TutorGesture.nod), isFalse);
      moods
        ..moodChanged(TutorMood.attentive)
        ..moodChanged(TutorMood.proud);
      expect(moods.skips(TutorGesture.nod), isTrue);
    });
  });

  group('MoodLids', () {
    List<double> run(MoodLids lids, Duration total) => [
      for (var t = Duration.zero; t < total; t += _frame)
        (lids..advance(_frame)).dy,
    ];

    test('Reassuring lowers the lids a touch, eased in over its blend', () {
      final lids = MoodLids()..moodChanged(TutorMood.reassuring);
      expect(lids.dy, 0);
      expect(lids.target, MoodLids.lowered[TutorMood.reassuring]);
      final dys = run(lids, const Duration(milliseconds: 400));
      expect(dys.last, closeTo(MoodLids.lowered[TutorMood.reassuring]!, 1e-9));
      // Eased in and out: small steps at both ends, the largest in between.
      final steps = [for (var i = 1; i < dys.length; i++) dys[i] - dys[i - 1]];
      expect(steps.first.abs(), lessThan(steps[steps.length ~/ 3].abs()));
      expect(dys.every((d) => d <= 0 && d >= -0.68), isTrue);
    });

    test('back to neutral over the slow neutral blend, smoothly', () {
      final lids = MoodLids()..moodChanged(TutorMood.reassuring);
      run(lids, const Duration(milliseconds: 400));
      lids.moodChanged(TutorMood.neutral);
      expect(lids.dy, closeTo(-0.68, 1e-9), reason: 'no jump');
      run(lids, const Duration(milliseconds: 600));
      expect(lids.dy, inExclusiveRange(-0.68, 0));
      run(lids, const Duration(milliseconds: 700));
      expect(lids.dy, 0);
    });

    test('the other moods keep the lids where they are', () {
      for (final mood in TutorMood.values) {
        if (mood == TutorMood.reassuring) continue;
        final lids = MoodLids()..moodChanged(mood);
        run(lids, const Duration(seconds: 2));
        expect(lids.dy, 0, reason: mood.name);
        expect(lids.target, 0, reason: mood.name);
      }
    });
  });
}
