import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/screens/greetings.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';

import 'clip_checks.dart';

void main() {
  test('the greeting follows the time of day', () {
    Greeting at(int hour) => greetingFor(DateTime(2026, 11, 29, hour));
    expect(at(4).text, 'Na, noch wach?');
    expect(at(5).text, 'Guten Morgen!');
    expect(at(10).text, 'Guten Morgen!');
    expect(at(11).text, 'Hallo!');
    expect(at(17).text, 'Hallo!');
    expect(at(18).text, 'Guten Abend!');
    expect(at(23).text, 'Guten Abend!');
    expect(at(0).text, 'Na, noch wach?');
  });

  for (final tutor in Tutors.all) {
    test('${tutor.name} greets by the time of day too', () {
      final greetings = tutor.lines.greetings;
      for (var hour = 0; hour < 24; hour++) {
        final now = DateTime(2026, 11, 29, hour);
        expect(greetings.at(now).text, greetingFor(now).text);
      }
      expect(greetings.all.toSet(), hasLength(4));
    });
    group(tutor.name, () => _greetings(tutor));
  }
}

/// The first vowel of each tutor's name, on which the nod comes down: the
/// long i of "Nico" spreads the lips further than the short e of "Emma".
const _nameShapes = {'nico': TutorViseme.ee, 'emma': TutorViseme.wide};

void _greetings(Tutor tutor) {
  final invitationLine = tutor.lines.invitation, welcome = tutor.lines.welcome;

  // The tracks and the moments are timed by hand to these exact recordings.
  // If a take is re-recorded, or the pause changes, these fail until
  // greetings.dart is re-timed.
  for (final greeting in tutor.lines.greetings.all) {
    group(greeting.clip, () {
      final clip = ClipFrames(greeting.clip);
      final frames = clip.frames, near = clip.near, onset = clip.onset;
      final offset = clip.offset, quietFor = clip.quietFor;
      int invitation(int ms) => greeting.inviteAt + ms;

      fitsItsClip(clip, greeting.mouth);

      test('"Ich bin ${tutor.name}." starts at introAt, after a pause', () {
        expect(near(greeting.introAt, onset), isNotEmpty);
        expect(quietFor(greeting.introAt - 150, greeting.introAt - 10), isTrue);
      });

      test('the invitation starts at inviteAt, after a pause', () {
        expect(
          quietFor(greeting.inviteAt - 250, greeting.inviteAt + 50),
          isTrue,
        );
        expect(near(invitation(55), onset), isNotEmpty, reason: 'its hummed M');
      });

      test('"Google" and "Facebook" start where the screen says', () {
        expect(near(invitation(invitationLine.google), onset), isNotEmpty);
        // The f is a hiss, quiet but high: its share of the top band jumps
        // (within 20 ms, as ClipFrames.hiss reads one).
        bool hiss(int i) =>
            frames[i].bands[4] > 0.3 && frames[i - 2].bands[4] < 0.15;
        expect(near(invitation(invitationLine.facebook), hiss), isNotEmpty);
      });

      test('"an," ends at lookBack, then a pause; "sprechen." ends it', () {
        expect(near(invitation(invitationLine.lookBack), offset), isNotEmpty);
        final pause = invitation(invitationLine.lookBack) + 20;
        expect(quietFor(pause, pause + 250), isTrue);
        expect(near(invitation(invitationLine.end), offset), isNotEmpty);
        expect(
          quietFor(invitation(invitationLine.end) + 30, clip.length),
          isTrue,
        );
      });

      test('the greeting word starts at wordAt (its brow flash), the name\'s '
          'stressed vowel at nameAt (his nod)', () {
        // The mouth's first key, on the first sound.
        expect(greeting.wordAt, greeting.mouth.keys.first.$1);
        expect(near(greeting.wordAt, onset), isNotEmpty);
        // "bin" and "Nico" share one long n: the i of "Ni" is its first key
        // of its own, spread (ee), after "Ich" and while he's sounding.
        expect(
          greeting.mouth.at(Duration(milliseconds: greeting.nameAt)),
          _nameShapes[tutor.id],
        );
        expect(greeting.nameAt, greaterThan(greeting.introAt));
        expect(greeting.nameAt, lessThan(greeting.inviteAt));
        expect(quietFor(greeting.nameAt - 40, greeting.nameAt + 60), isFalse);
      });

      test('a blink in a long pause of the greeting take (if it has one) '
          'fits it, away from its brow flash and its nod', () {
        final at = greeting.pauseAt;
        if (at == null) return;
        expect(quietFor(at - 30, at + 150), isTrue);
        expect(at, greaterThan(greeting.wordAt - 50 + 517 + 100));
        expect(at, lessThan(greeting.nameAt - 30 - 100));
      });

      test('his blink on "an," fits its pause (shut and open in 150 ms, 50 '
          'ms into it)', () {
        final at = invitation(invitationLine.lookBack + 50);
        expect(quietFor(at - 30, at + 150), isTrue);
      });
    });
  }

  group(welcome.clip, () {
    final clip = ClipFrames(welcome.clip);

    fitsItsClip(clip, welcome.mouth, last: TutorViseme.wide);

    test('he starts at once, so his voice comes with the words', () {
      expect(
        clip.loud.indexOf(true) * ClipFrames.frameMs,
        lessThanOrEqualTo(100),
      );
    });

    test('the z, the w and the k are where his mouth shapes them', () {
      int first(TutorViseme shape) =>
          welcome.mouth.keys.firstWhere((key) => key.$2 == shape).$1;
      // The z's s is a hiss: its share of the top band jumps (within 20 ms,
      // as ClipFrames.hiss reads one).
      bool hiss(int i) =>
          clip.frames[i].bands[4] > 0.3 && clip.frames[i - 2].bands[4] < 0.15;
      expect(clip.near(first(TutorViseme.tongue), hiss), isNotEmpty);
      expect(clip.near(first(TutorViseme.fv), clip.onset), isNotEmpty);
      // The lips round as the k closes, the sound dropping out.
      expect(clip.near(first(TutorViseme.round), clip.offset), isNotEmpty);
    });

    test('"willkommen." ends at end, then he is quiet', () {
      expect(clip.near(welcome.end, clip.offset), isNotEmpty);
      expect(clip.quietFor(welcome.end + 30, clip.length), isTrue);
    });
  });

  // The carousel's: the same takes by themselves.
  for (final greeting in tutor.lines.greetings.all) {
    group(greeting.aloneClip, () {
      final alone = ClipFrames(greeting.aloneClip);
      final whole = ClipFrames(greeting.clip);

      fitsItsClip(alone, greeting.alone);

      test('it is the start of the whole greeting, so every time up to the '
          'name holds for both', () {
        expect(alone.length, lessThan(greeting.inviteAt));
        for (final (i, frame) in alone.frames.indexed) {
          expect(frame.rms, closeTo(whole.frames[i].rms, 0.002), reason: '$i');
        }
        expect(
          greeting.mouth.keys.take(greeting.alone.keys.length),
          greeting.alone.keys,
        );
      });

      test('"${tutor.name}." ends at introEnd, then it is quiet', () {
        expect(alone.near(greeting.introEnd, alone.offset), isNotEmpty);
        expect(alone.quietFor(greeting.introEnd + 30, alone.length), isTrue);
        expect(greeting.introEnd, greaterThan(greeting.nameAt));
      });
    });
  }

  group(invitationLine.clip, () {
    final alone = ClipFrames(invitationLine.clip);

    fitsItsClip(alone, invitationLine.mouth);

    test('"Google" and "Facebook" start, "an," and "sprechen." end where the '
        'screen says', () {
      expect(alone.near(invitationLine.google, alone.onset), isNotEmpty);
      expect(alone.near(invitationLine.facebook, alone.hiss), isNotEmpty);
      expect(alone.near(invitationLine.lookBack, alone.offset), isNotEmpty);
      final pause = invitationLine.lookBack + 20;
      expect(alone.quietFor(pause, pause + 250), isTrue);
      expect(alone.near(invitationLine.end, alone.offset), isNotEmpty);
      expect(alone.quietFor(invitationLine.end + 30, alone.length), isTrue);
    });
  });
}
