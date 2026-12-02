// The flex mouth, run over the real recordings and their hand-timed tracks
// exactly as the app does it: VoiceClip.follow at 60 frames a second, then
// the mouth once per frame.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_analyzer.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/screens/greetings.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_mouth.dart';

const _frame = Duration(microseconds: 16667);
const _dt = 1 / 60;

class _Moment {
  _Moment(this.ms, this.viseme, this.level, this.open, this.shape, this.relax);
  final double ms;
  final TutorViseme viseme;
  final double level;
  final double open;
  final double shape;
  final double relax;
}

/// The mouth over a whole clip and [tail] after it. Without [track] the
/// shapes are guessed from the sound, as in a live lesson.
List<_Moment> _play(
  String asset, {
  VisemeTrack? track,
  Duration tail = const Duration(milliseconds: 2400),
  double warmth = 0,
}) {
  final lipSync = TutorLipSync()..lead = MouthMixer.lead;
  final frames = VoiceClip.analyse(File('assets/$asset').readAsBytesSync());
  final clip = VoiceClip(asset, lipSync, track: track)..frames = frames;
  final length = VoiceAnalyzer.frame * frames.length;
  final mixer = MouthMixer();
  // Before the line he is at rest, his lips together.
  final out = <_Moment>[_Moment(-_dt * 1000, TutorViseme.rest, 0, 0, 0, 0)];
  for (var t = Duration.zero; t < length + tail; t += _frame) {
    if (t < length) {
      // ignore: invalid_use_of_visible_for_testing_member
      clip.follow(t, _frame);
    } else {
      lipSync.stop();
    }
    mixer.advance(
      _dt,
      lipSync.viseme,
      lipSync.opening,
      ahead: lipSync.ahead,
      timed: lipSync.ahead != null,
      warmth: warmth,
    );
    out.add(
      _Moment(
        t.inMicroseconds / 1000,
        lipSync.viseme,
        lipSync.opening,
        mixer.open,
        mixer.shape,
        mixer.relax,
      ),
    );
  }
  return out;
}

/// The turning points of [values] that stand out by at least [by] from the
/// turn before: how often something visibly moves there and back.
int _turns(Iterable<double> values, double by) {
  var count = 0;
  double? low, high;
  var rising = true;
  for (final v in values) {
    low ??= v;
    high ??= v;
    if (rising) {
      if (v > high) high = v;
      if (v < high - by) {
        count++;
        rising = false;
        low = v;
      }
    } else {
      if (v < low) low = v;
      if (v > low + by) {
        count++;
        rising = true;
        high = v;
      }
    }
  }
  return count;
}

void main() {
  final lines = <(String, String, VisemeTrack)>[
    for (final g in Greeting.all) (g.text, g.clip, g.mouth),
    ('Herzlich willkommen!', Welcome.clip, Welcome.mouth),
  ];

  for (final (text, asset, track) in lines) {
    group(text, () {
      late final moments = _play(asset, track: track);
      late final seconds =
          moments.where((m) => m.viseme != TutorViseme.rest).length * _dt;

      test('the lips meet on every m, b, p', () {
        for (final (ms, viseme) in track.keys) {
          if (viseme != TutorViseme.bmp) continue;
          final least = moments
              .where((m) => m.ms >= ms - 120 && m.ms <= ms + 160)
              .map((m) => m.open)
              .reduce((a, b) => a < b ? a : b);
          expect(
            least,
            lessThanOrEqualTo(0.012),
            reason: 'the m/b/p at $ms ms only closed to $least',
          );
        }
      });

      // A picture swap is the whole mouth changing in one frame. Here the
      // fastest things are a loud vowel opening from closed lips and the
      // lips closing from one for a b, which real lips do in about a tenth
      // of a second: no frame carries a quarter of the jaw's travel.
      test('nothing jumps: jaw and lips move a little each frame', () {
        for (var i = 1; i < moments.length; i++) {
          expect(
            (moments[i].open - moments[i - 1].open).abs(),
            lessThan(0.25),
            reason: 'jaw at ${moments[i].ms} ms',
          );
          expect(
            (moments[i].shape - moments[i - 1].shape).abs(),
            lessThan(0.25),
            reason: 'lips at ${moments[i].ms} ms',
          );
        }
      });

      // A mouth that only parts reads as a small mouth, mumbling: over the
      // voiced part of a line the jaw is a third open on average, or more.
      test('it opens clearly for the voice', () {
        final loud = moments.where((m) => m.level > 0.3);
        final mean =
            loud.map((m) => m.open).reduce((a, b) => a + b) / loud.length;
        expect(mean, greaterThan(0.3));
        expect(
          moments.map((m) => m.open).reduce((a, b) => a > b ? a : b),
          lessThanOrEqualTo(1.0),
        );
      });

      test('few lip shapes: at most four turns a second', () {
        expect(
          _turns(moments.map((m) => m.shape), 0.25) / seconds,
          lessThan(4),
        );
      });

      // Once for each stretch of speech: a pause long enough for the mood's
      // own mouth (a track's `rest` key) lets the smile start to come back.
      test('the smile lets go once and comes back at the end', () {
        var stretches = 0;
        var quiet = 1.0;
        for (final m in moments) {
          if (m.viseme == TutorViseme.rest) {
            quiet += _dt;
          } else {
            if (quiet > 0.5) stretches++;
            quiet = 0;
          }
        }
        expect(
          _turns(moments.map((m) => m.relax), 0.2),
          lessThanOrEqualTo(2 * stretches - 1),
        );
        expect(moments.last.open, 0);
        expect(moments.last.shape, 0);
        expect(moments.last.relax, 0);
      });

      test('report', () {
        final loud = moments.where((m) => m.level > 0.3);
        final mean =
            loud.map((m) => m.open).reduce((a, b) => a + b) / loud.length;
        // ignore: avoid_print
        print(
          '$text (${seconds.toStringAsFixed(1)} s): jaw mean '
          '${mean.toStringAsFixed(2)} while voiced, largest '
          '${moments.map((m) => m.open).reduce((a, b) => a > b ? a : b).toStringAsFixed(2)}; '
          'jaw turns ${(_turns(moments.map((m) => m.open), 0.08) / seconds).toStringAsFixed(1)}/s, '
          'lip turns ${(_turns(moments.map((m) => m.shape), 0.25) / seconds).toStringAsFixed(1)}/s; '
          'keys ${(track.keys.length / seconds).toStringAsFixed(1)}/s',
        );
      });
    });
  }

  group('Guten Abend! Ich bin Nico.', () {
    final g = Greeting.gutenAbend;
    late final moments = _play(g.clip, track: g.mouth);

    /// The most rounded (the lowest) or the most spread the lips get while
    /// the sound that starts at [ms] is heard.
    double roundest(int ms) => moments
        .where((m) => m.ms >= ms && m.ms <= ms + 150)
        .map((m) => m.shape)
        .reduce((a, b) => a < b ? a : b);
    double widest(int ms) => moments
        .where((m) => m.ms >= ms && m.ms <= ms + 150)
        .map((m) => m.shape)
        .reduce((a, b) => a > b ? a : b);

    test('rounds for "Gu-" and "-co", spreads for "Ich bin Ni-"', () {
      final rounds = [
        for (final (ms, v) in g.mouth.keys)
          if (v == TutorViseme.round) ms,
      ];
      // The first two are the greeting's; the invitation follows.
      expect(roundest(rounds[0]), lessThan(-0.35));
      expect(roundest(rounds[1]), lessThan(-0.6));
      final spreads = [
        for (final (ms, v) in g.mouth.keys)
          if (v == TutorViseme.ee) ms,
      ];
      expect(spreads, isNotEmpty);
      expect(widest(spreads.first), greaterThan(0.3));
    });

    test('a warm mood keeps more of the smile', () {
      final warm = _play(g.clip, track: g.mouth, warmth: 0.75);
      double most(List<_Moment> m) =>
          m.map((x) => x.relax).reduce((a, b) => a > b ? a : b);
      expect(most(moments), closeTo(MouthMixer.letGo, 0.02));
      expect(most(warm), lessThan(0.5));
    });

    test('guessed from the sound, lip shapes are weaker', () {
      final guessed = _play(g.clip);
      double strongest(List<_Moment> m) =>
          m.map((x) => x.shape.abs()).reduce((a, b) => a > b ? a : b);
      expect(strongest(guessed), lessThanOrEqualTo(0.61));
      expect(guessed.last.open, 0);
      expect(guessed.last.relax, 0);
    });
  });

  group('every onboarding line', () {
    for (final line in OnboardingLine.all) {
      test(line.clip, () {
        final moments = _play(line.clip, track: line.mouth);
        for (final (ms, viseme) in line.mouth.keys) {
          if (viseme != TutorViseme.bmp) continue;
          final least = moments
              .where((m) => m.ms >= ms - 120 && m.ms <= ms + 160)
              .map((m) => m.open)
              .reduce((a, b) => a < b ? a : b);
          expect(
            least,
            lessThanOrEqualTo(0.012),
            reason: 'the m/b/p at $ms ms only closed to $least',
          );
        }
        for (var i = 1; i < moments.length; i++) {
          expect((moments[i].open - moments[i - 1].open).abs(), lessThan(0.25));
          expect(
            (moments[i].shape - moments[i - 1].shape).abs(),
            lessThan(0.25),
          );
        }
        final seconds =
            moments.where((m) => m.viseme != TutorViseme.rest).length * _dt;
        expect(
          _turns(moments.map((m) => m.shape), 0.25) / seconds,
          lessThan(4),
        );
        expect(moments.last.open, 0);
        expect(moments.last.shape, 0);
        expect(moments.last.relax, 0);
      });
    }
  });

  group('MouthMixer', () {
    test('out of a grin the jaw closes gently, but meets at once for a b', () {
      MouthMixer after(TutorViseme first) {
        final mixer = MouthMixer()..startFrom(open: 0.35, shape: 1);
        for (var i = 0; i < 4; i++) {
          mixer.advance(_dt, first, 0.05);
        }
        return mixer;
      }

      expect(after(TutorViseme.tongue).open, greaterThan(0.25));
      expect(after(TutorViseme.bmp).open, lessThan(0.1));
    });

    test('a late frame is not caught up in one step', () {
      final mixer = MouthMixer();
      mixer.advance(_dt, TutorViseme.open, 1);
      final before = mixer.open;
      // The app stalled for 0.3 s, in which the jaw would have opened all
      // the way: it moves no further than in a frame at 30 a second.
      mixer.advance(0.3, TutorViseme.open, 1);
      expect(mixer.open - before, lessThan(0.5));
      for (var i = 0; i < 12; i++) {
        mixer.advance(_dt, TutorViseme.open, 1);
      }
      expect(mixer.open, greaterThan(0.9));
    });

    test('stays still until he speaks', () {
      final mixer = MouthMixer();
      for (var i = 0; i < 30; i++) {
        mixer.advance(_dt, TutorViseme.rest, 0);
      }
      expect(mixer.active, isFalse);
      expect(mixer.open, 0);
    });

    test('a short t between two vowels only dips the jaw', () {
      final mixer = MouthMixer();
      void run(TutorViseme v, int frames) {
        for (var i = 0; i < frames; i++) {
          mixer.advance(_dt, v, 0.7);
        }
      }

      run(TutorViseme.open, 12);
      final vowel = mixer.open;
      run(TutorViseme.tongue, 4);
      expect(mixer.open, greaterThan(0.25));
      expect(mixer.open, lessThan(vowel));
    });

    test('a shape shorter than its keep is passed over', () {
      final mixer = MouthMixer();
      void run(TutorViseme v, int frames) {
        for (var i = 0; i < frames; i++) {
          mixer.advance(_dt, v, 0.6);
        }
      }

      run(TutorViseme.ee, 12); // 200 ms: spread
      expect(mixer.shape, greaterThan(0.5));
      run(TutorViseme.round, 2); // takes over …
      run(TutorViseme.ee, 3); // … and is kept: the ee is too soon
      expect(mixer.shape, lessThan(0.5));
      run(TutorViseme.ee, 12);
      expect(mixer.shape, greaterThan(0.5));
    });

    test('a pause brings the lips back to neutral, the smile stays let go', () {
      final mixer = MouthMixer();
      for (var i = 0; i < 20; i++) {
        mixer.advance(_dt, TutorViseme.round, 0.6);
      }
      expect(mixer.shape, lessThan(-0.7));
      for (var i = 0; i < 40; i++) {
        mixer.advance(_dt, TutorViseme.closed, 0);
      }
      expect(mixer.shape.abs(), lessThan(0.1));
      expect(mixer.open.abs(), lessThan(0.01));
      expect(mixer.relax, greaterThan(0.8));
    });
  });

  group('FlexMouth', () {
    void run(
      FlexMouth mouth,
      TutorLipSync lipSync,
      TutorMood mood,
      double seconds,
    ) {
      for (var t = 0.0; t < seconds; t += _dt) {
        mouth.advance(_dt, lipSync, mood);
      }
    }

    test('shows from the first sound until the smile is back', () {
      final mouth = FlexMouth();
      final lipSync = TutorLipSync();
      run(mouth, lipSync, TutorMood.neutral, 0.2);
      expect(mouth.showing, isFalse);
      lipSync.set(viseme: TutorViseme.open, level: 0.8);
      run(mouth, lipSync, TutorMood.neutral, 0.3);
      expect(mouth.showing, isTrue);
      expect(mouth.jawOpen, greaterThan(0.5));
      lipSync.stop();
      run(mouth, lipSync, TutorMood.neutral, 0.4);
      expect(mouth.showing, isTrue, reason: 'still closing and relaxing');
      run(mouth, lipSync, TutorMood.neutral, 2.5);
      expect(mouth.showing, isFalse);
      expect(mouth.jawOpen, 0);
      expect(mouth.lipRelax, 0);
    });

    test('takes the mouth, closed, as soon as a voice is expected', () {
      final mouth = FlexMouth();
      final lipSync = TutorLipSync();
      mouth.moodChanged(TutorMood.neutral, TutorMood.hello);
      run(mouth, lipSync, TutorMood.hello, 0.1);
      expect(mouth.showing, isFalse, reason: 'the hello has its own mouth');
      lipSync.expect();
      mouth.advance(_dt, lipSync, TutorMood.hello);
      expect(mouth.showing, isTrue);
      expect(mouth.jawOpen, 0);
      expect(mouth.lipShape, 0);
      // His first word comes 0.3 s later: the mouth has been his all along.
      run(mouth, lipSync, TutorMood.hello, 0.3);
      expect(mouth.showing, isTrue);
      lipSync.set(viseme: TutorViseme.open, level: 0.8);
      run(mouth, lipSync, TutorMood.hello, 0.3);
      expect(mouth.showing, isTrue);
      expect(mouth.jawOpen, greaterThan(0.5));
    });

    test('gives the mouth back if the expected voice never comes', () {
      final mouth = FlexMouth();
      final lipSync = TutorLipSync()..expect();
      run(mouth, lipSync, TutorMood.neutral, 0.5);
      expect(mouth.showing, isTrue);
      run(mouth, lipSync, TutorMood.neutral, 0.7);
      expect(mouth.showing, isFalse, reason: 'a second without a sound');
      // A voice announced again is waited for again.
      lipSync
        ..stop()
        ..expect();
      mouth.advance(_dt, lipSync, TutorMood.neutral);
      expect(mouth.showing, isTrue);
      lipSync.stop();
      mouth.advance(_dt, lipSync, TutorMood.neutral);
      expect(mouth.showing, isFalse);
    });

    test('an expected voice does not close a grin', () {
      final mouth = FlexMouth();
      final lipSync = TutorLipSync()..expect();
      run(mouth, lipSync, TutorMood.happy, 0.3);
      expect(mouth.showing, isFalse, reason: 'the grin opens into speech');
    });

    test('in a mood that grins it stays, closed, until the grin has gone', () {
      final mouth = FlexMouth();
      final lipSync = TutorLipSync()..set(viseme: TutorViseme.open, level: 0.8);
      run(mouth, lipSync, TutorMood.happy, 0.3);
      lipSync.stop();
      run(mouth, lipSync, TutorMood.happy, 6);
      expect(mouth.showing, isTrue);
      expect(mouth.jawOpen.abs(), lessThan(0.01));
      expect(mouth.lipRelax, lessThan(0.01));
      mouth.moodChanged(TutorMood.happy, TutorMood.neutral);
      run(mouth, lipSync, TutorMood.neutral, 1.5);
      expect(mouth.showing, isTrue, reason: "the grin's fade is still running");
      run(mouth, lipSync, TutorMood.neutral, 1);
      expect(mouth.showing, isFalse);
    });

    test('out of a grin it starts as an open smile', () {
      final mouth = FlexMouth();
      final lipSync = TutorLipSync();
      run(mouth, lipSync, TutorMood.delighted, 0.5);
      expect(mouth.showing, isFalse, reason: 'the grin itself shows');
      lipSync.set(viseme: TutorViseme.tongue, level: 0.2);
      mouth.advance(_dt, lipSync, TutorMood.delighted);
      expect(mouth.showing, isTrue);
      expect(mouth.jawOpen, greaterThan(0.2));
      expect(mouth.lipShape, greaterThan(0.8));
    });

    test("a hello's smile is waited out too", () {
      final mouth = FlexMouth();
      final lipSync = TutorLipSync();
      mouth.moodChanged(TutorMood.neutral, TutorMood.hello);
      lipSync.set(viseme: TutorViseme.open, level: 0.8);
      run(mouth, lipSync, TutorMood.hello, 0.3);
      lipSync.stop();
      run(mouth, lipSync, TutorMood.hello, 2.5);
      expect(mouth.showing, isTrue);
      run(mouth, lipSync, TutorMood.hello, 1.5);
      expect(mouth.showing, isFalse);
    });

    test("a drill's held round mouth rounds fully and stays", () {
      final mouth = FlexMouth();
      final lipSync = TutorLipSync()
        ..set(viseme: TutorViseme.round, level: 0.6, held: true);
      run(mouth, lipSync, TutorMood.neutral, 1.5);
      expect(mouth.showing, isTrue);
      // As a hand-timed shape: fully rounded, not a guessed one's share.
      expect(mouth.lipShape, closeTo(-0.85, 0.01));
      expect(mouth.jawOpen, greaterThan(0.3));
      final pose = (mouth.jawOpen, mouth.lipShape, mouth.lipRelax);
      run(mouth, lipSync, TutorMood.neutral, 2);
      expect(mouth.jawOpen, closeTo(pose.$1, 1e-3));
      expect(mouth.lipShape, closeTo(pose.$2, 1e-3));
      expect(mouth.lipRelax, closeTo(pose.$3, 1e-3));
    });

    test('with reduce motion a held pose is set at once, still', () {
      final mouth = FlexMouth();
      final lipSync = TutorLipSync()
        ..set(viseme: TutorViseme.round, level: 0.6, held: true);
      mouth.hold(lipSync);
      expect(mouth.showing, isTrue);
      expect(mouth.lipShape, -0.85);
      expect(mouth.jawOpen, greaterThan(0.3));
      expect(mouth.lipRelax, MouthMixer.letGo);
      // The same pose as one eased into with motion on.
      final eased = FlexMouth();
      run(eased, lipSync, TutorMood.neutral, 2);
      expect(mouth.jawOpen, closeTo(eased.jawOpen, 1e-3));
      expect(mouth.lipShape, closeTo(eased.lipShape, 1e-3));
    });

    test('with reduce motion a pose that is not held is the mood mouth', () {
      final mouth = FlexMouth();
      final lipSync = TutorLipSync()
        ..set(viseme: TutorViseme.round, held: true);
      mouth.hold(lipSync);
      expect(mouth.showing, isTrue);
      lipSync.set(viseme: TutorViseme.open, level: 0.8, held: false);
      mouth.hold(lipSync);
      expect(mouth.showing, isFalse);
      expect(mouth.jawOpen, 0);
      expect(mouth.lipShape, 0);
      lipSync.stop();
      mouth.hold(lipSync);
      expect(mouth.showing, isFalse);
    });
  });
}
