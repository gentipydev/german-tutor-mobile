import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_life.dart';

import 'clip_checks.dart';

// The warm-up's lines (2026-12-16) are timed to these exact recordings, as
// the mic page's are. If one is re-recorded (record_greetings.py warmup_…),
// these fail until that tutor's line is made again
// (~/tools/warmup_session/tools/timing/warmup_lines.py).
void main() {
  for (final tutor in Tutors.all) {
    group(tutor.name, () => _lines(tutor));
  }
}

/// Each line's one gesture: where it lands, and the shape its stressed
/// vowel is said with ("HEUte", "LOS", "AN"), by the tutor's id and the
/// clip's name.
const _stress = <String, Map<String, (TutorGesture, int, TutorViseme)>>{
  'nico': {
    'opening': (TutorGesture.browFlash, 2780, TutorViseme.round),
    'go_a': (TutorGesture.nod, 1170, TutorViseme.round),
    'go_b': (TutorGesture.nod, 1090, TutorViseme.open),
  },
  'emma': {
    'opening': (TutorGesture.browFlash, 2980, TutorViseme.round),
    'go_a': (TutorGesture.nod, 1390, TutorViseme.round),
    'go_b': (TutorGesture.nod, 900, TutorViseme.open),
  },
};

String _name(OnboardingLine line) =>
    line.clip.split('/').last.replaceFirst('.m4a', '');

void _lines(Tutor tutor) {
  final script = tutor.lines.warmUp;

  test('one line as it opens and two to start with, each its own clip, none '
      'of them another page\'s', () {
    expect(script.all, hasLength(3));
    expect(script.go, hasLength(2));
    expect(script.all.map((l) => l.clip).toSet(), hasLength(3));
    final others = [
      ...tutor.lines.onboarding.all,
      ...tutor.lines.mic.all,
      ...tutor.lines.placement.all,
    ];
    for (final line in script.all) {
      expect(others, isNot(contains(line)));
      expect(line.clip, startsWith('${tutor.clips}/warmup/'));
    }
    expect(
      script.opening.text,
      'Bevor wir anfangen: ein paar Dinge für heute.',
    );
    expect(script.go.map((l) => l.text), [
      'Bereit? Dann los!',
      'Gut, fangen wir an!',
    ]);
  });

  test('short enough: the opening under 4 s, a start line under 2 s', () {
    expect(ClipFrames(script.opening.clip).length, lessThan(4000));
    for (final line in script.go) {
      expect(ClipFrames(line.clip).length, lessThan(2000));
    }
  });

  for (final line in script.all) {
    group(line.clip, () {
      final clip = ClipFrames(line.clip);

      // Each ends in the tutor's smile (wide), as the mic page's lines do.
      fitsItsClip(clip, line.mouth, last: TutorViseme.wide);

      test('it starts at once, so the voice comes with the tap', () {
        expect(
          clip.loud.indexOf(true) * ClipFrames.frameMs,
          lessThanOrEqualTo(100),
        );
      });

      test('it ends at end, then is quiet', () {
        expect(clip.near(line.end, clip.offset), isNotEmpty);
        expect(clip.quietFor(line.end + 30, clip.length), isTrue);
        expect(line.end, lessThan(clip.length));
      });

      test('the lips meet in a pause, and in a long one comes the smile, but '
          'never so long the tutor seems to have stopped', () {
        TutorViseme at(int ms) => line.mouth.at(Duration(milliseconds: ms));
        final pauses = pausesIn(clip);
        if (line == script.opening) {
          // The colon's.
          expect(pauses.where((p) => p.$2 - p.$1 >= 300), hasLength(1));
        }
        for (final (from, to) in pauses) {
          expect(to - from, lessThanOrEqualTo(800), reason: 'at $from');
          if (to - from < 180) continue;
          expect(
            at(from + 110),
            isIn([TutorViseme.closed, TutorViseme.bmp]),
            reason: 'at $from',
          );
          if (to - from < 450) continue;
          final rest = line.mouth.keys.firstWhere(
            (key) => key.$1 > from && key.$2 == TutorViseme.rest,
          );
          expect(rest.$1, inInclusiveRange(from + 140, from + 240));
          expect(to - rest.$1, greaterThanOrEqualTo(270));
        }
        final keys = line.mouth.keys;
        for (var i = 0; i + 1 < keys.length; i++) {
          if (keys[i].$2 != TutorViseme.rest) continue;
          expect(
            keys[i + 1].$1 - keys[i].$1,
            lessThan(VoiceActivity.tail.inMilliseconds),
          );
        }
      });

      test('every key lies on a sound, or next to one', () {
        // (The last key is the smile the line ends in.)
        for (final (ms, shape) in line.mouth.keys.take(
          line.mouth.keys.length - 1,
        )) {
          if (!talkingShapes.contains(shape)) continue;
          final faint = [
            for (var t = ms - 60; t < ms + 70; t += ClipFrames.frameMs)
              if (clip.faintHiss[t.clamp(0, clip.length - 1) ~/
                  ClipFrames.frameMs])
                t,
          ];
          expect(
            clip.quietFor(ms - 60, ms + 70) && faint.isEmpty,
            isFalse,
            reason: '${shape.name} at $ms',
          );
        }
      });

      test('the face: calm; encouraging from the start, one gesture on the '
          'stressed word, a blink only in a pause', () {
        final times = [for (final cue in line.face) cue.at];
        expect(times, orderedEquals([...times]..sort()));
        expect(line.face.first.at, 0);
        expect(line.face.first.mood, TutorMood.encouraging);
        for (final cue in line.face.skip(1)) {
          expect(cue.at, inInclusiveRange(1, line.end));
          expect(cue.glance, isNull);
          expect(cue.mood, isNull);
          expect(
            cue.gesture,
            isIn([
              TutorGesture.nod,
              TutorGesture.browFlash,
              TutorGesture.blink,
            ]),
          );
        }
        final own = [
          for (final cue in line.face)
            if (cue.gesture != null && cue.gesture != TutorGesture.blink) cue,
        ];
        expect(own, hasLength(1));
        final (gesture, at, vowel) = _stress[tutor.id]![_name(line)]!;
        expect(own.single.gesture, gesture);
        expect(own.single.at, at);
        // On the stressed syllable: its vowel's shape is the mouth's 60 ms
        // in, while the voice sounds.
        expect(line.mouth.at(Duration(milliseconds: at + 60)), vowel);
        expect(clip.quietFor(at + 60, at + 250), isFalse);
        final blinks = [
          for (final cue in line.face)
            if (cue.gesture == TutorGesture.blink) cue.at,
        ];
        expect(blinks, hasLength(line == script.opening ? 1 : 0));
        for (final blink in blinks) {
          expect(clip.quietFor(blink - 30, blink + 150), isTrue);
          expect((blink - at).abs(), greaterThan(250));
        }
      });
    });
  }

  test('what is said is set well, and has its English', () {
    for (final line in script.all) {
      expect(line.text, isNot(contains('—')));
      expect(line.text, isNot(contains('...')));
      expect(line.hint, isNotEmpty);
      // Nothing on the page waits for a word of it.
      expect(line.chipsAt, isNull);
      expect(line.askAt, isNull);
    }
  });
}
