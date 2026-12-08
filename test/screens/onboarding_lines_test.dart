import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';

import 'clip_checks.dart';

// The mouths and the moments are timed by hand to these exact recordings.
// If a line is re-recorded (record_greetings.py onboarding_…), these fail
// until onboarding_lines.dart is re-timed.
void main() {
  for (final line in OnboardingLine.all) {
    group(line.clip, () {
      final clip = ClipFrames(line.clip);

      // What he says in answer, and the closing lines, end in his smile
      // (wide, quiet); the questions with his lips together, for his mood's
      // mouth to take over.
      fitsItsClip(
        clip,
        line.mouth,
        last: OnboardingLine.statements.contains(line)
            ? TutorViseme.wide
            : TutorViseme.closed,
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
      });

      test('the words on screen are the words in the take', () {
        expect(line.text, isNotEmpty);
        expect(line.end, lessThan(clip.length));
      });
    });
  }

  test('what he says in answer is set well: the German dash, and no small '
      'word left alone at the end of a line', () {
    for (final line in OnboardingLine.statements) {
      expect(line.text, isNot(contains('—')));
      expect(line.text, isNot(contains('...')));
      expect(
        line.text,
        isNot(
          matches(RegExp(r'\b(in|im|ins|von|mit|an|auf|bei|und|für|wo|du) –')),
        ),
      );
      // A preposition, or a lone particle at the end, sticks to its word.
      expect(
        line.text,
        isNot(matches(RegExp(r'\b(in|im|ins|von|mit|an|bei) \w'))),
        reason: line.text,
      );
      // A dash stays on the line of the words before it.
      expect(line.text, isNot(contains(' –')), reason: line.text);
    }
  });

  test(
    'only the bridge and the reply to the beginners\' goals have English '
    'under them, shown only to A0 and A1 (and before the level is known)',
    () {
      const translated = [OnboardingLine.bridge, OnboardingLine.goalsReplyA];
      for (final line in OnboardingLine.all) {
        expect(
          line.hint,
          translated.contains(line) ? isNotEmpty : isNull,
          reason: line.text,
        );
        for (final level in [null, ...CefrLevel.values]) {
          final shown =
              level == null || level == CefrLevel.a0 || level == CefrLevel.a1;
          expect(line.hintFor(level), shown ? line.hint : isNull);
        }
      }
    },
  );

  test('his reply to the goals comes in three, for A, B and C+', () {
    expect(OnboardingLine.goalsReplies.keys, CefrLevel.values);
    expect(OnboardingLine.goalsReplies.values.toSet(), {
      OnboardingLine.goalsReplyA,
      OnboardingLine.goalsReplyB,
      OnboardingLine.goalsReplyC,
    });
    for (final (level, line) in [
      (CefrLevel.a0, OnboardingLine.goalsReplyA),
      (CefrLevel.a1, OnboardingLine.goalsReplyA),
      (CefrLevel.a2, OnboardingLine.goalsReplyA),
      (CefrLevel.b1, OnboardingLine.goalsReplyB),
      (CefrLevel.b2, OnboardingLine.goalsReplyB),
      (CefrLevel.c1, OnboardingLine.goalsReplyC),
    ]) {
      expect(OnboardingLine.goalsReplies[level], line);
    }
    // Any number of goals can be picked, so none is about one ("ein Ziel"):
    // the beginners' is short, and its sentences simple.
    expect(
      OnboardingLine.goalsReplyA.text.split(RegExp(r'[ \u00A0]+')).length,
      lessThan(10),
    );
  });

  test('the bridge pauses at its colon, his lips together', () {
    const line = OnboardingLine.bridge;
    final clip = ClipFrames(line.clip);
    expect(clip.near(1030, clip.offset), isNotEmpty);
    expect(clip.quietFor(1040, 1460), isTrue);
    expect(
      line.mouth.at(const Duration(milliseconds: 1250)),
      TutorViseme.closed,
    );
  });

  test('the answers come in on "Darf", the D on its onset', () {
    const line = OnboardingLine.bridge;
    final clip = ClipFrames(line.clip);
    expect(clip.near(line.chipsAt!, clip.onset), isNotEmpty);
    expect(
      line.mouth.at(Duration(milliseconds: line.chipsAt!)),
      TutorViseme.tongue,
    );
    // He looks down at them in the pause before it.
    expect(clip.quietFor(line.chipsAt! - 350, line.chipsAt! - 100), isTrue);
  });

  test('"kennenlernen" starts at eyesBack, after the answers came', () {
    const line = OnboardingLine.bridge;
    final clip = ClipFrames(line.clip);
    expect(clip.near(line.eyesBack!, clip.onset), isNotEmpty);
    expect(line.eyesBack!, greaterThan(line.chipsAt!));
    expect(
      line.mouth.at(Duration(milliseconds: line.eyesBack!)),
      TutorViseme.wide,
    );
  });

  test('"bist du" starts at eyesBack, the lips closing for its b', () {
    const line = OnboardingLine.level;
    final clip = ClipFrames(line.clip);
    expect(clip.near(line.eyesBack!, clip.offset), isNotEmpty);
    expect(
      line.mouth.at(Duration(milliseconds: line.eyesBack!)),
      TutorViseme.bmp,
    );
  });

  test('"Deutsch" starts at eyesBack: the d closes after "du"', () {
    const line = OnboardingLine.goals;
    final clip = ClipFrames(line.clip);
    expect(clip.near(line.eyesBack!, clip.offset), isNotEmpty);
  });

  test('"du" starts at eyesBack, and the nod lands on "liebsten"', () {
    const line = OnboardingLine.style;
    final clip = ClipFrames(line.clip);
    expect(clip.near(line.eyesBack!, clip.onset), isNotEmpty);
    final beat = Duration(milliseconds: line.beat!);
    // The l of "liebsten", while he's sounding.
    expect(line.mouth.at(beat), TutorViseme.tongue);
    expect(clip.loud[line.beat! ~/ ClipFrames.frameMs], isTrue);
    expect(line.beat!, greaterThan(line.eyesBack!));
  });

  test('the hisses are where the mouth shapes them', () {
    // Each one a hiss near the key that shapes it, e.g. the v (said f) of
    // "Bevor", the f of "Perfekt", the sch of "Schritt", the ch of "echten",
    // the ss of "Fluss", the s of "Detail"'s "ins".
    for (final (line, times) in const [
      (OnboardingLine.bridge, [120, 615, 1580, 1820, 2040]),
      (OnboardingLine.level, [975]),
      (OnboardingLine.goals, [1275]),
      (OnboardingLine.style, [550]),
      (OnboardingLine.levelA0, [165, 1345, 2385, 2715]),
      (OnboardingLine.levelA1, [1250, 3950, 4560]),
      (OnboardingLine.levelA2, [300, 2470]),
      (OnboardingLine.levelB1, [2360, 2600, 3140, 3410]),
      (OnboardingLine.levelB2, [2000, 3115, 3745]),
      (OnboardingLine.levelC1, [2245, 2450, 4075]),
      (OnboardingLine.goalsReplyA, [50, 1630, 2070]),
      (OnboardingLine.goalsReplyB, [260, 1770, 2420, 3460, 5580]),
      (OnboardingLine.goalsReplyC, [210, 480, 1560, 2190, 3290, 5040]),
      (OnboardingLine.closing, [1290, 1620, 2120, 3340, 4080, 6010]),
      (OnboardingLine.closingA0, [185, 1565, 5115, 5830, 6490]),
      (OnboardingLine.closingA1, [1735, 2600, 4540, 5150, 7240]),
      (OnboardingLine.closingA2, [195, 1395, 2365, 4830, 5565]),
      (OnboardingLine.closingB1, [1548, 2225, 3838, 5105, 5355, 5898]),
      (OnboardingLine.closingB2, [1368, 2028, 3705, 4578, 6015, 6190]),
      (OnboardingLine.closingC1, [1718, 4225, 5140, 6342]),
    ]) {
      final clip = ClipFrames(line.clip);
      for (final ms in times) {
        expect(
          clip.near(ms, clip.hiss, slack: 40),
          isNotEmpty,
          reason: '${line.text} at $ms',
        );
      }
    }
  });

  test('every key lies on a sound, or next to one', () {
    for (final line in OnboardingLine.statements) {
      final clip = ClipFrames(line.clip);
      // (The last key is the smile he ends in.)
      for (final (ms, shape) in line.mouth.keys.take(
        line.mouth.keys.length - 1,
      )) {
        if (!talkingShapes.contains(shape)) continue;
        // (Or on a soft f: not loud enough to count as sound.)
        final faint = [
          for (var t = ms - 60; t < ms + 70; t += ClipFrames.frameMs)
            if (clip.faintHiss[t.clamp(0, clip.length - 1) ~/
                ClipFrames.frameMs])
              t,
        ];
        expect(
          clip.quietFor(ms - 60, ms + 70) && faint.isEmpty,
          isFalse,
          reason: '${line.text} ${shape.name} at $ms',
        );
      }
    }
  });

  group('a reply', () {
    for (final line in OnboardingLine.statements) {
      test('"${line.text}" breathes: it pauses, and not for long', () {
        final clip = ClipFrames(line.clip);
        final pauses = pausesIn(clip);
        // At every ellipsis and dash, for a moment, but never so long he
        // seems to have stopped.
        final marks = RegExp('[…–]').allMatches(line.text).length;
        expect(pauses.length, greaterThanOrEqualTo(marks));
        for (final (from, to) in pauses) {
          expect(to - from, lessThanOrEqualTo(800), reason: 'at $from');
        }
        // The longest is the ellipsis, or the "!" or "." he breathes at.
        expect(
          pauses.map((p) => p.$2 - p.$1).reduce((a, b) => a > b ? a : b),
          greaterThanOrEqualTo(450),
        );
      });

      test('"${line.text}": his lips meet in a pause, and in a long one he '
          'smiles', () {
        final clip = ClipFrames(line.clip);
        TutorViseme at(int ms) => line.mouth.at(Duration(milliseconds: ms));
        for (final (from, to) in pausesIn(clip)) {
          if (to - from < 180) continue;
          expect(
            at(from + 110),
            isIn([TutorViseme.closed, TutorViseme.bmp]),
            reason: 'at $from',
          );
          if (to - from < 450) continue;
          // His mood's mouth takes 250 ms to come back, and must be back
          // before his next word.
          final rest = line.mouth.keys.firstWhere(
            (key) => key.$1 > from && key.$2 == TutorViseme.rest,
          );
          // A quiet ch or t may still be dying away at first.
          expect(rest.$1, inInclusiveRange(from + 140, from + 240));
          expect(to - rest.$1, greaterThanOrEqualTo(270));
        }
      });
    }
  });

  test("a level's words clear in the pause after its first one", () {
    expect(OnboardingLine.levelReplies.keys, CefrLevel.values);
    expect(OnboardingLine.levelClosings.keys, CefrLevel.values);
    for (final line in [
      ...OnboardingLine.levelReplies.values,
      ...OnboardingLine.levelClosings.values,
    ]) {
      final clip = ClipFrames(line.clip);
      final (from, to) = pausesIn(clip).first;
      expect(line.clearAt, inInclusiveRange(from - 10, from + 30));
      // Gone before he goes on.
      expect(to - line.clearAt!, greaterThanOrEqualTo(400), reason: line.text);
    }
    for (final line in OnboardingLine.goalsReplies.values) {
      expect(line.clearAt, isNull);
    }
    expect(OnboardingLine.closing.clearAt, isNull);
  });

  group("the face's score", () {
    // Moods with a mouth of their own (a grin, a laugh, a "wow"), or that
    // move the eyes themselves, stay out of what he says.
    const ownMouth = {
      TutorMood.happy,
      TutorMood.delighted,
      TutorMood.amused,
      TutorMood.greeting,
      TutorMood.hello,
    };
    const ownEyes = {
      TutorMood.thinking,
      TutorMood.explaining,
      TutorMood.asking,
    };

    test('is in time order, within the line, and only moves what a voice '
        'doesn\'t', () {
      for (final line in OnboardingLine.all) {
        final times = [for (final cue in line.face) cue.at];
        expect(times, orderedEquals([...times]..sort()));
        for (final cue in line.face) {
          expect(cue.at, inInclusiveRange(0, line.end));
          expect(
            cue.mood ?? cue.gesture ?? cue.glance,
            isNotNull,
            reason: 'a cue that does nothing',
          );
          expect(ownMouth, isNot(contains(cue.mood)), reason: line.text);
          expect(ownEyes, isNot(contains(cue.mood)), reason: line.text);
          // Never a wink or a bounce at someone he's just met, and no look
          // down with nothing there.
          expect(
            cue.gesture,
            isIn([
              null,
              TutorGesture.nod,
              TutorGesture.tilt,
              TutorGesture.browFlash,
              TutorGesture.blink,
            ]),
          );
          expect(cue.glance?.dy ?? 0, greaterThanOrEqualTo(0));
        }
      }
    });

    test('the questions have none: their moments are the screen\'s', () {
      for (final line in OnboardingLine.questions) {
        expect(line.face, isEmpty);
        expect(line.takesIn, isNull);
        expect(line.clearAt, isNull);
      }
    });

    test('every reply is taken in first, with a closed smile and a nod (for '
        '"Stark" the smile comes with the word), or a tilt for the '
        'advanced', () {
      expect(
        {
          for (final MapEntry(:key, :value)
              in OnboardingLine.levelReplies.entries)
            key: value.takesIn,
        },
        {
          CefrLevel.a0: (TutorMood.encouraging, TutorGesture.nod),
          CefrLevel.a1: (TutorMood.encouraging, TutorGesture.nod),
          CefrLevel.a2: (TutorMood.welcome, TutorGesture.nod),
          CefrLevel.b1: (TutorMood.attentive, TutorGesture.nod),
          CefrLevel.b2: (TutorMood.attentive, TutorGesture.tilt),
          CefrLevel.c1: (TutorMood.attentive, TutorGesture.tilt),
        },
      );
      expect(
        {
          for (final MapEntry(:key, :value)
              in OnboardingLine.goalsReplies.entries)
            key: value.takesIn,
        },
        {
          for (final level in [CefrLevel.a0, CefrLevel.a1, CefrLevel.a2])
            level: (TutorMood.encouraging, TutorGesture.nod),
          for (final level in [CefrLevel.b1, CefrLevel.b2])
            level: (TutorMood.welcome, TutorGesture.nod),
          CefrLevel.c1: (TutorMood.attentive, TutorGesture.tilt),
        },
      );
      expect(OnboardingLine.closing.takesIn, (
        TutorMood.encouraging,
        TutorGesture.nod,
      ));
      // A level is taken in the same way, however much comes after it.
      for (final level in CefrLevel.values) {
        expect(
          OnboardingLine.levelClosings[level]!.takesIn,
          OnboardingLine.levelReplies[level]!.takesIn,
        );
      }
      for (final line in OnboardingLine.statements) {
        expect(line.takesIn, isNotNull, reason: line.text);
      }
    });

    test('no line is said with a still face: something moves at least every '
        '2.5 s, and each has a nod or a tilt', () {
      for (final line in OnboardingLine.statements) {
        // The taking in (0.42 s before) and the blink after count too.
        final times = [
          if (line.takesIn != null) -420,
          for (final cue in line.face) cue.at,
          line.end + 150,
        ];
        for (var i = 1; i < times.length; i++) {
          expect(
            times[i] - times[i - 1],
            lessThanOrEqualTo(2900),
            reason: '${line.text}: still from ${times[i - 1]}',
          );
        }
        expect(
          line.face.any(
            (c) =>
                c.gesture == TutorGesture.nod || c.gesture == TutorGesture.tilt,
          ),
          isTrue,
          reason: line.text,
        );
      }
    });

    test('gestures are apart, and land on his words', () {
      for (final line in OnboardingLine.statements) {
        final clip = ClipFrames(line.clip);
        var last = line.takesIn == null ? -5000 : -420;
        for (final cue in line.face) {
          final gesture = cue.gesture;
          if (gesture == null || gesture == TutorGesture.blink) continue;
          expect(cue.at - last, greaterThanOrEqualTo(550), reason: line.text);
          last = cue.at;
          // A nod's dip, a flash's top, a tilt's lean: 0.1–0.25 s in.
          expect(
            clip.quietFor(cue.at + 60, cue.at + 250),
            isFalse,
            reason: '${line.text} ${gesture.name} at ${cue.at}',
          );
        }
      }
    });

    test('the scripted blinks come in his pauses', () {
      for (final line in OnboardingLine.statements) {
        final pauses = pausesIn(ClipFrames(line.clip), least: 90);
        for (final cue in line.face) {
          if (cue.gesture != TutorGesture.blink) continue;
          // (The closing's hides his eyes coming back from a glance.)
          if (line.face.any(
            (c) => c.glance != null && (cue.at - c.at - 900).abs() < 100,
          )) {
            continue;
          }
          expect(
            pauses.any((p) => cue.at >= p.$1 - 30 && cue.at <= p.$2),
            isTrue,
            reason: '${line.text} at ${cue.at}',
          );
        }
      }
    });

    test('every line ends in a closed smile', () {
      for (final line in OnboardingLine.statements) {
        final moods = [
          line.takesIn?.$1,
          for (final cue in line.face) cue.mood,
        ].nonNulls;
        expect(
          moods.last,
          isIn([TutorMood.encouraging, TutorMood.welcome]),
          reason: line.text,
        );
      }
      // The closing lines hand over in the warm smile, worn for a while.
      for (final line in OnboardingLine.closings) {
        final last = line.face.where((c) => c.mood != null).lastOrNull;
        expect(
          last?.mood ?? line.takesIn!.$1,
          TutorMood.welcome,
          reason: line.text,
        );
        expect(line.end - (last?.at ?? 0), greaterThan(1000));
      }
    });
  });

  test('his reply to the last answer wraps up: short, what he has, and '
      '"loslegen", which answers the bridge', () {
    expect(OnboardingLine.bridge.text, contains('Bevor wir loslegen'));
    expect(OnboardingLine.closings.toSet(), {
      OnboardingLine.closing,
      ...OnboardingLine.levelClosings.values,
    });
    expect(OnboardingLine.closings.toSet(), hasLength(7));
    for (final line in OnboardingLine.closings) {
      final text = line.text.replaceAll('\u00A0', ' ');
      expect(text, contains(RegExp('Dann können wir gerne .*loslegen')));
      expect(text, endsWith('!'));
      // One breath for the eyes: at most as long as the old closing alone.
      expect(line.end, lessThan(7750), reason: text);
      expect(text.length, lessThanOrEqualTo(124), reason: text);
    }
    expect(
      OnboardingLine.closing.text.replaceAll('\u00A0', ' '),
      contains('ein gutes Bild von dir und passe mich deinem Lernstil an.'),
    );
    for (final MapEntry(key: level, value: line)
        in OnboardingLine.levelClosings.entries) {
      final text = line.text.replaceAll('\u00A0', ' ');
      expect(text, contains('… jetzt weiß ich, wo du stehst. '));
      // He opens as he opens his reply to that level.
      String opening(String text) => text.split('…').first;
      expect(
        opening(text),
        opening(OnboardingLine.levelReplies[level]!.text),
        reason: level.code,
      );
    }
  });

  test('every line is loaded, each once', () {
    expect(OnboardingLine.all, hasLength(20));
    expect(OnboardingLine.all.toSet(), {
      ...OnboardingLine.questions,
      ...OnboardingLine.statements,
    });
    expect({
      for (final line in OnboardingLine.all) line.clip,
    }, hasLength(OnboardingLine.all.length));
  });
}
