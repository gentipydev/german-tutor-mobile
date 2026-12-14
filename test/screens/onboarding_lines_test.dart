import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_life.dart';

import 'clip_checks.dart';
import 'line_facts.dart';

// The mouths and the moments are timed by hand to these exact recordings.
// If a line is re-recorded (record_greetings.py onboarding_…), these fail
// until that tutor's lines (Nico's: onboarding_lines.dart) are re-timed.
void main() {
  for (final tutor in Tutors.all) {
    group(tutor.name, () => _lines(tutor));
  }
}

void _lines(Tutor tutor) {
  final script = tutor.lines.onboarding;
  final facts = lineFacts[tutor.id]!;
  String named(OnboardingLine line) =>
      line.clip.split('/').last.split('.').first;
  OnboardingLine byName(String name) =>
      script.all.singleWhere((line) => named(line) == name);

  for (final line in script.all) {
    group(line.clip, () {
      final clip = ClipFrames(line.clip);

      // What he says in answer, and the closing lines, end in his smile
      // (wide, quiet); the questions with his lips together, for his mood's
      // mouth to take over.
      fitsItsClip(
        clip,
        line.mouth,
        last: script.statements.contains(line)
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
    for (final line in script.statements) {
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
    'every line an A0 or A1 learner can meet has English under it, shown '
    'only to A0 and A1 (and before the level is known); the others have none',
    () {
      final beginners = [CefrLevel.a0, CefrLevel.a1];
      final translated = {
        ...script.questions,
        script.closing,
        for (final level in beginners) ...[
          script.levelReplies[level]!,
          script.goalsReplies[level]!,
          script.levelClosings[level]!,
        ],
      };
      for (final line in script.all) {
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
    expect(script.goalsReplies.keys, CefrLevel.values);
    final a = byName('goals_reply_a');
    final b = byName('goals_reply_b');
    final c = byName('goals_reply_c');
    expect(script.goalsReplies.values.toSet(), {a, b, c});
    for (final (level, line) in [
      (CefrLevel.a0, a),
      (CefrLevel.a1, a),
      (CefrLevel.a2, a),
      (CefrLevel.b1, b),
      (CefrLevel.b2, b),
      (CefrLevel.c1, c),
    ]) {
      expect(script.goalsReplies[level], line);
    }
    // Any number of goals can be picked, so none is about one ("ein Ziel"):
    // the beginners' is short, and its sentences simple.
    expect(a.text.split(RegExp(r'[ \u00A0]+')).length, lessThan(10));
  });

  test('the bridge pauses at its colon, his lips together', () {
    final line = script.bridge;
    final clip = ClipFrames(line.clip);
    final (from, to) = facts.bridgePause;
    expect(clip.near(from, clip.offset), isNotEmpty);
    expect(clip.quietFor(from + 10, to), isTrue);
    expect(
      line.mouth.at(Duration(milliseconds: from + 110)),
      TutorViseme.closed,
    );
  });

  test('the answers come in on "Darf", the D on its onset', () {
    final line = script.bridge;
    final clip = ClipFrames(line.clip);
    expect(clip.near(line.chipsAt!, clip.onset), isNotEmpty);
    expect(
      line.mouth.at(Duration(milliseconds: line.chipsAt!)),
      TutorViseme.tongue,
    );
    // He looks down at them in the pause before it.
    expect(clip.quietFor(line.chipsAt! - 350, line.chipsAt! - 100), isTrue);
  });

  test('he turns curious 0.4 to 0.5 s before each question\'s last word, so '
      'that asking\'s own tilt (0.55 s) lands on it', () {
    expect(facts.asks.keys, [for (final q in script.questions) named(q)]);
    for (final MapEntry(key: name, value: (word, shape))
        in facts.asks.entries) {
      final line = byName(name);
      expect(line.mouth.at(Duration(milliseconds: word)), shape);
      expect(word - line.askAt!, inInclusiveRange(400, 500), reason: line.text);
      // Not before the answers have come (the bridge's come with "Darf").
      if (line.chipsAt case final chips?) {
        expect(line.askAt!, greaterThan(chips));
      }
    }
    for (final line in script.statements) {
      expect(line.askAt, isNull);
    }
  });

  test('no pause inside a line is long enough to count as him having '
      'stopped speaking (the face holds blinks for 0.8 s after his mouth '
      'last moved)', () {
    for (final line in script.all) {
      final keys = line.mouth.keys;
      for (var i = 0; i + 1 < keys.length; i++) {
        if (keys[i].$2 != TutorViseme.rest) continue;
        expect(
          keys[i + 1].$1 - keys[i].$1,
          lessThan(VoiceActivity.tail.inMilliseconds),
          reason: '${line.text} at ${keys[i].$1}',
        );
      }
    }
  });

  test('the hisses are where the mouth shapes them', () {
    expect(facts.hisses.keys.toSet(), {
      for (final line in script.all) named(line),
    });
    for (final MapEntry(key: name, value: times) in facts.hisses.entries) {
      final line = byName(name);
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
    for (final line in script.statements) {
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
    for (final line in script.statements) {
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
    expect(script.levelReplies.keys, CefrLevel.values);
    expect(script.levelClosings.keys, CefrLevel.values);
    for (final line in [
      ...script.levelReplies.values,
      ...script.levelClosings.values,
    ]) {
      final clip = ClipFrames(line.clip);
      // The first real pause, where his lips close: a shorter quiet is a
      // stop's closure inside the word ("Perfek-t").
      final (from, to) = pausesIn(clip, least: 180).first;
      expect(line.clearAt, inInclusiveRange(from - 10, from + 30));
      // Gone before he goes on.
      expect(to - line.clearAt!, greaterThanOrEqualTo(400), reason: line.text);
    }
    for (final line in script.goalsReplies.values) {
      expect(line.clearAt, isNull);
    }
    expect(script.closing.clearAt, isNull);
  });

  group("the face's score (the user's brief, 2026-12-08)", () {
    test('only the Lesson demo\'s moods and gestures, in time order, within '
        'the line', () {
      for (final line in script.all) {
        final times = [for (final cue in line.face) cue.at];
        expect(times, orderedEquals([...times]..sort()));
        for (final cue in line.face) {
          expect(cue.at, inInclusiveRange(0, line.end));
          expect(cue.mood ?? cue.gesture, isNotNull, reason: line.text);
          expect(cue.glance, isNull, reason: 'no glance: ${line.text}');
          expect(
            cue.mood,
            isIn([null, TutorMood.proud, TutorMood.attentive]),
            reason: line.text,
          );
          expect(
            cue.gesture,
            isIn([
              null,
              TutorGesture.nod,
              TutorGesture.browFlash,
              TutorGesture.blink,
            ]),
            reason: line.text,
          );
        }
      }
    });

    test('Proud only for a C1+ level, as he starts; Attentive (eyes open, '
        'the face he is handed on in) for the styles\' closing, as he '
        'starts; never Reassuring', () {
      List<OnboardingLine> wearing(TutorMood mood) => [
        for (final line in script.all)
          if (line.face.any((c) => c.mood == mood)) line,
      ];
      expect(wearing(TutorMood.proud), [
        script.levelReplies[CefrLevel.c1],
        script.levelClosings[CefrLevel.c1],
      ]);
      expect(wearing(TutorMood.attentive), [script.closing]);
      expect(wearing(TutorMood.reassuring), isEmpty);
      for (final line in script.all) {
        for (final cue in line.face) {
          if (cue.mood != null) expect(cue.at, 0, reason: line.text);
        }
      }
    });

    test('one gesture a reply, on its stressed word: a nod on the key word '
        'of a level, a brow flash on the goals\' first word, the closing '
        'nod on "loslegen"; Proud\'s replies none of their own', () {
      for (final line in script.statements) {
        final wanted = facts.gestures[named(line)];
        final own = [
          for (final cue in line.face)
            if (cue.gesture != null && cue.gesture != TutorGesture.blink) cue,
        ];
        if (wanted == null) {
          expect(own, isEmpty, reason: line.text);
          expect(line.face.first.mood, TutorMood.proud, reason: line.text);
          continue;
        }
        final (gesture, word) = wanted;
        expect(own, hasLength(1), reason: line.text);
        expect(own.single.gesture, gesture, reason: line.text);
        expect(
          (own.single.at - word).abs(),
          lessThanOrEqualTo(80),
          reason: '${line.text}: ${own.single.at} for $word',
        );
        // A nod's dip, a flash's top: while he's sounding.
        final clip = ClipFrames(line.clip);
        expect(
          clip.quietFor(own.single.at + 60, own.single.at + 250),
          isFalse,
          reason: line.text,
        );
      }
      for (final line in script.questions) {
        expect(
          line.face.where((c) => c.gesture != TutorGesture.blink),
          isEmpty,
          reason: 'a question\'s is asking\'s tilt: ${line.text}',
        );
      }
    });

    test('his blinks come in his pauses, at most one a sentence, 2 s apart, '
        'never in his gesture', () {
      for (final line in script.all) {
        final clip = ClipFrames(line.clip);
        final blinks = [
          for (final cue in line.face)
            if (cue.gesture == TutorGesture.blink) cue.at,
        ];
        final starts = facts.sentences[named(line)] ?? const <int>[];
        final perSentence = <int, int>{};
        for (var i = 0; i < blinks.length; i++) {
          final at = blinks[i];
          // Shut and open again (150 ms) in the quiet.
          expect(
            clip.quietFor(at - 30, at + 150),
            isTrue,
            reason: '${line.text} at $at',
          );
          final sentence = starts.where((start) => start <= at).length;
          perSentence[sentence] = (perSentence[sentence] ?? 0) + 1;
          if (i > 0) {
            expect(
              at - blinks[i - 1],
              greaterThan(TutorBlinks.calmSpacing.inMilliseconds),
              reason: line.text,
            );
          }
          for (final cue in line.face) {
            final g = cue.gesture;
            if (g == null || g == TutorGesture.blink) continue;
            expect(
              at < cue.at || at > cue.at + g.length.inMilliseconds + 100,
              isTrue,
              reason: '${line.text}: blink at $at in ${g.name} at ${cue.at}',
            );
          }
        }
        expect(
          perSentence.values.every((n) => n <= 1),
          isTrue,
          reason: line.text,
        );
      }
    });
  });

  test('his reply to the last answer wraps up: short, what he has, and '
      '"loslegen", which answers the bridge', () {
    expect(script.bridge.text, contains('Bevor wir loslegen'));
    expect(script.closings.toSet(), {
      script.closing,
      ...script.levelClosings.values,
    });
    expect(script.closings.toSet(), hasLength(7));
    for (final line in script.closings) {
      final text = line.text.replaceAll('\u00A0', ' ');
      expect(text, contains(RegExp('Dann können wir gerne .*loslegen')));
      expect(text, endsWith('!'));
      // One breath for the eyes: at most as long as the old closing alone.
      expect(line.end, lessThan(7750), reason: text);
      expect(text.length, lessThanOrEqualTo(124), reason: text);
    }
    expect(
      script.closing.text.replaceAll('\u00A0', ' '),
      contains('ein gutes Bild von dir und passe mich deinem Lernstil an.'),
    );
    for (final MapEntry(key: level, value: line)
        in script.levelClosings.entries) {
      final text = line.text.replaceAll('\u00A0', ' ');
      expect(text, contains('… jetzt weiß ich, wo du stehst. '));
      // He opens as he opens his reply to that level.
      String opening(String text) => text.split('…').first;
      expect(
        opening(text),
        opening(script.levelReplies[level]!.text),
        reason: level.code,
      );
    }
  });

  test('every line is loaded, each once', () {
    expect(script.all, hasLength(20));
    expect(script.all.toSet(), {...script.questions, ...script.statements});
    expect({
      for (final line in script.all) line.clip,
    }, hasLength(script.all.length));
  });
}
