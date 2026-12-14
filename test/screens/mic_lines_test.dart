import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_life.dart';

import 'clip_checks.dart';

// The mic page's lines are timed by hand to these exact recordings, as
// onboarding's are. If one is re-recorded (record_greetings.py mic_…), these
// fail until that tutor's (Nico's: mic_lines.dart) are re-timed.
void main() {
  for (final tutor in Tutors.all) {
    group(tutor.name, () => _lines(tutor));
  }
}

void _lines(Tutor tutor) {
  final script = tutor.lines.mic;
  final List<OnboardingLine> onboarding = tutor.lines.onboarding.all;

  test('six lines, none of them onboarding\'s', () {
    expect(script.all, hasLength(6));
    expect(script.all.map((l) => l.clip).toSet(), hasLength(6));
    for (final line in script.all) {
      expect(onboarding, isNot(contains(line)));
      expect(line.clip, startsWith('${tutor.clips}/mic/'));
    }
    expect(onboarding, hasLength(20));
  });

  for (final line in script.all) {
    group(line.clip, () {
      final clip = ClipFrames(line.clip);

      // Each ends in his smile (wide), as onboarding's replies do. "Hmm…"
      // is hummed, his lips together for 0.45 s of it.
      fitsItsClip(
        clip,
        line.mouth,
        last: TutorViseme.wide,
        shutShare: line == script.quiet ? 0.3 : 0.25,
      );

      test('he starts at once, so his voice comes with the words', () {
        expect(
          clip.loud.indexOf(true) * ClipFrames.frameMs,
          lessThanOrEqualTo(100),
        );
      });

      test('it ends at end, then he is quiet', () {
        expect(clip.near(line.end, clip.offset), isNotEmpty);
        expect(clip.quietFor(line.end + 30, clip.length), isTrue);
        expect(line.end, lessThan(clip.length));
      });

      test('his lips meet in a pause, and in a long one he smiles, but '
          'never so long he seems to have stopped', () {
        TutorViseme at(int ms) => line.mouth.at(Duration(milliseconds: ms));
        final pauses = pausesIn(clip);
        final marks = RegExp('[…:!.]').allMatches(line.text).length;
        // At every ellipsis, colon or sentence end inside the line.
        expect(pauses.length, greaterThanOrEqualTo(marks - 1));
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
        // (The last key is the smile he ends in.)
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

      if (line.chipsAt case final at?) {
        test('the buttons come in on a word, as it starts', () {
          expect(clip.quietFor(at, at + 80), isFalse);
          expect(at, lessThan(line.end));
        });
      }

      test('his face: the Lesson demo\'s, calm; one gesture, on a word; '
          'blinks in its pauses', () {
        final times = [for (final cue in line.face) cue.at];
        expect(times, orderedEquals([...times]..sort()));
        for (final cue in line.face) {
          expect(cue.at, inInclusiveRange(0, line.end));
          expect(cue.glance, isNull);
          if (cue.mood != null) {
            expect(cue.at, 0);
            expect(
              cue.mood,
              isIn([TutorMood.attentive, TutorMood.encouraging]),
            );
          }
          expect(
            cue.gesture,
            isIn([
              null,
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
        // A nod's dip, a flash's top: while he's sounding.
        expect(clip.quietFor(own.single.at + 60, own.single.at + 250), isFalse);
        final blinks = [
          for (final cue in line.face)
            if (cue.gesture == TutorGesture.blink) cue.at,
        ];
        expect(blinks.length, lessThanOrEqualTo(1));
        for (final at in blinks) {
          expect(clip.quietFor(at - 30, at + 150), isTrue, reason: 'at $at');
          // Never inside the gesture.
          expect((at - own.single.at).abs(), greaterThan(250));
        }
      });
    });
  }

  test('what he says is set well: the German dash, and no small word left '
      'alone at the end of a line', () {
    for (final line in script.all) {
      expect(line.text, isNot(contains('—')));
      expect(line.text, isNot(contains('...')));
      expect(line.text, isNot(contains(' –')), reason: line.text);
      expect(
        line.text,
        isNot(matches(RegExp(r'\b(in|im|ins|von|mit|an|bei) \w'))),
        reason: line.text,
      );
    }
  });

  test('each has its English, shown only to A0, A1 and an unknown level', () {
    for (final line in script.all) {
      expect(line.hint, isNotEmpty);
      for (final level in [null, ...CefrLevel.values]) {
        final shown =
            level == null || level == CefrLevel.a0 || level == CefrLevel.a1;
        expect(line.hintFor(level), shown ? line.hint : isNull);
      }
    }
  });

  test('the lines with buttons say when they come in; the others don\'t', () {
    for (final line in script.all) {
      final buttons = line != script.say && line != script.heard;
      expect(line.chipsAt != null, buttons, reason: line.text);
    }
  });
}
