import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/placement/placement_items.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_life.dart';

import 'clip_checks.dart';

bool _question(OnboardingLine line) => line.text.trimRight().endsWith('?');

// Timed by hand rules (make_lines.py) to these exact recordings. If one is
// re-recorded (record_greetings.py placement_…), these fail until
// that tutor's (Nico's: placement_lines.dart) are made again.
void main() {
  for (final tutor in Tutors.all) {
    group(tutor.name, () => _lines(tutor));
  }
}

void _lines(Tutor tutor) {
  final script = tutor.lines.placement;
  OnboardingLine byName(String name) =>
      script.all.singleWhere((line) => line.clip.endsWith('/$name.m4a'));

  // The lines that may carry English for A0 and A1: the offer and its
  // answers, and his estimate. A card's question or a reaction never does.
  final framing = {
    script.offer,
    script.intro,
    script.decline,
    ...script.results.values,
    script.same,
    script.higher,
    script.lower,
  };

  // Lines without a nod or brow flash of their own: a talk card's question
  // (his Asking tilt is its gesture) and a reaction to a wrong answer.
  final quiet = {
    ...script.prompts.entries
        .where((e) => e.key.startsWith('t_'))
        .map((e) => e.value),
    ...script.wrong,
  };

  test('44 lines of their own, all in the tutor\'s placement folder', () {
    expect(script.all, hasLength(44));
    expect(script.all.map((l) => l.clip).toSet(), hasLength(44));
    for (final line in script.all) {
      expect(line.clip, startsWith('${tutor.clips}/placement/'));
      expect(tutor.lines.onboarding.all, isNot(contains(line)));
      expect(tutor.lines.mic.all, isNot(contains(line)));
    }
  });

  test('every picture and talk card has its question; gap and build cards '
      'take the shared ones in turn', () {
    for (final item in PlacementItems.all) {
      if (item.hasOwnPrompt) {
        expect(
          script.promptFor(item).clip,
          '${tutor.clips}/placement/${item.id}.m4a',
        );
      }
    }
    final gap = PlacementItems.byId('g_bin');
    expect(
      [for (var n = 0; n < 4; n++) script.promptFor(gap, nth: n)],
      [
        for (final name in ['s_fehlt', 's_passt', 's_hier', 's_fehlt'])
          byName(name),
      ],
    );
    final build = PlacementItems.byId('b_wann');
    expect(script.promptFor(build, nth: 1), byName('s_jetzt'));
  });

  test('an estimate for every level the check gives, and how it compares', () {
    expect(script.results.keys, [
      CefrLevel.a0,
      CefrLevel.a1,
      CefrLevel.a2,
      CefrLevel.b1,
      CefrLevel.b2,
    ]);
    expect(script.comparing(CefrLevel.a2, CefrLevel.a2), script.same);
    expect(script.comparing(CefrLevel.b1, CefrLevel.a1), script.higher);
    expect(script.comparing(CefrLevel.a0, CefrLevel.a1), script.lower);
  });

  test('English only where it gives nothing away, shown to A0, A1 and an '
      'unknown level', () {
    for (final line in script.all) {
      if (framing.contains(line)) {
        expect(line.hint, isNotEmpty, reason: line.text);
        for (final level in [null, ...CefrLevel.values]) {
          final shown =
              level == null || level == CefrLevel.a0 || level == CefrLevel.a1;
          expect(line.hintFor(level), shown ? line.hint : isNull);
        }
      } else {
        expect(line.hint, isNull, reason: line.text);
      }
    }
  });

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

  for (final line in script.all) {
    group(line.clip, () {
      final clip = ClipFrames(line.clip);

      // A statement ends in his smile (wide), a question with his lips shut.
      fitsItsClip(
        clip,
        line.mouth,
        last: _question(line) ? TutorViseme.closed : TutorViseme.wide,
        // Emma's "Stimmt!" is a third hummed mm.
        shutShare: line.clip == 'audio/emma/placement/r_stimmt.m4a'
            ? 0.45
            : 0.25,
      );

      test('he starts at once, so his voice comes with the words', () {
        // (120 ms: "Hallo"'s breathy h is quiet for its first 50.)
        expect(
          clip.loud.indexOf(true) * ClipFrames.frameMs,
          lessThanOrEqualTo(120),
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
        for (final (from, to) in pausesIn(clip)) {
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
        test('what comes in with his words comes in on a word', () {
          expect(clip.quietFor(at, at + 80), isFalse);
          expect(at, lessThan(line.end));
        });
      }

      test("his face: the Lesson demo's, calm; at most one gesture, on a "
          'word; a blink only in a pause', () {
        final times = [for (final cue in line.face) cue.at];
        expect(times, orderedEquals([...times]..sort()));
        for (final cue in line.face) {
          expect(cue.at, inInclusiveRange(0, line.end));
          if (cue.glance != null) {
            expect(line, script.done, reason: 'his thinking look');
          }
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
        expect(own, hasLength(quiet.contains(line) ? 0 : 1));
        for (final cue in own) {
          // A nod's dip, a flash's top: while he's sounding.
          expect(clip.quietFor(cue.at + 60, cue.at + 250), isFalse);
        }
        final blinks = [
          for (final cue in line.face)
            if (cue.gesture == TutorGesture.blink) cue.at,
        ];
        expect(blinks.length, lessThanOrEqualTo(1));
        for (final at in blinks) {
          expect(clip.quietFor(at - 30, at + 150), isTrue, reason: 'at $at');
          for (final cue in own) {
            expect((at - cue.at).abs(), greaterThan(250));
          }
        }
      });

      if (line.askAt case final at?) {
        test('a talk question turns curious before its last word', () {
          expect(at, lessThan(line.chipsAt!));
          expect(line.chipsAt! - at, lessThanOrEqualTo(450));
        });
      }
    });
  }
}
