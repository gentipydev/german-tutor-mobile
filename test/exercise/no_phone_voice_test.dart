// The phone's own voice is never heard in a grammar exercise (2026-12-28): not
// on a paper, not in a round, not on a rule's stage. Only the tutor's own is, in
// a sentence to hear and build. The phone has a German voice in all of this, as
// most have.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart' show TopicLevel;
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/round_end.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/rule_scene_view.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/hear_views.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart' hide marks;
import '../course/fake_sound.dart';
import '../grammar/fake_grammar.dart';
import '../grammar/round_test.dart' show begin, mixed;
import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';

/// The kinds whose page goes on by itself after a right answer. (Tables, and
/// what the learner judges themselves, wait for them.)
const goOn = {
  'gap',
  'article',
  'build',
  'hear_build',
  'choice',
  'write',
  'why',
  'rail',
  'parts',
  'parts_two',
  'place',
  'place_word',
  'change',
};

final speakers = find.byWidgetPredicate(
  (w) =>
      w is Icon &&
      [
        Icons.volume_up_rounded,
        Icons.volume_up_outlined,
        Icons.volume_off_outlined,
        Icons.volume_off_rounded,
      ].contains(w.icon),
);

FakeUnitSound voice() =>
    FakeUnitSound(canSay: true, lasts: const Duration(seconds: 6));

/// How long after its last touch [kind]'s page goes on by itself, and how long its
/// rule was there by then, of so many letters; null: it waits.
Future<({Duration after, Duration? rule, int letters})?> goesOnAfter(
  WidgetTester tester,
  Kind kind,
  LabAnswer how, {
  required FakeUnitSound sound,
}) async {
  final clock = tester.binding.clock;
  DateTime? touched, shown, gone;
  final reason = find.byWidgetPredicate((w) => w is PageReason && w.shown);
  await tester.pumpWidget(const SizedBox()); // (each time from the start)
  await openKind(
    tester,
    kind,
    sound: sound,
    cues: StepCues(
      active: true,
      entered: false,
      onEntered: () {},
      onNext: () => gone ??= clock.now(),
    ),
  );
  // (It looks while a frame is pumped: not through the tester.)
  final stage = find.byType(RoundFrame);
  final hand = LabHand(() => stage.evaluate().firstOrNull);
  hand.finger.addListener(() => touched = clock.now());
  unawaited(hand.answer(how));
  for (var t = 0; t < 14000 && gone == null; t += 20) {
    await tester.pump(const Duration(milliseconds: 20));
    if (reason.evaluate().isNotEmpty) shown ??= clock.now();
  }
  hand.lift();
  if (gone == null) return null;
  final rule = shown == null ? null : tester.widget<PageReason>(reason).show!;
  return (
    after: gone!.difference(touched!),
    rule: shown == null ? null : gone!.difference(shown),
    letters: rule == null ? 0 : rule.de.length + rule.en.length,
  );
}

void main() {
  for (final kind in kinds) {
    testWidgets('${kind.name}: nothing is said, whatever the answer, and '
        '${goOn.contains(kind.name) ? 'the page goes on as soon as the rule '
                  'can have been read' : 'the page waits'}', (tester) async {
      for (final how in LabAnswer.values.skip(1)) {
        final sound = voice();
        final on = await goesOnAfter(tester, kind, how, sound: sound);
        expect(sound.played.whereType<String>(), isEmpty, reason: how.name);
        expect(
          speakers.evaluate(),
          hasLength(find.byType(HearButton).evaluate().length),
        );
        // (What the learner says aloud they judge themselves: that is the way
        // on.)
        if (kind.say) continue;
        final right = how == LabAnswer.right && goOn.contains(kind.name);
        expect(on, right ? isNotNull : isNull, reason: how.name);
        if (on == null) continue;
        // From the last touch to the finished sentence it takes 1.6 s at most, and
        // to read about it 4.5.
        expect(on.after.inMilliseconds, inInclusiveRange(1100, 1600 + 4500));
        // Its rule is there as long as one needs for it: 1.3 s and 45 ms a letter,
        // and never less than 1.8 s. (It is looked for every 20 ms.)
        if (on.rule case final rule?) {
          expect(on.letters, greaterThan(20));
          expect(
            rule.inMilliseconds,
            greaterThanOrEqualTo(
              (1300 + 45 * on.letters).clamp(1800, 4500) - 20,
            ),
          );
        }
        // As on a phone without a voice, to the frame.
        final quiet = FakeUnitSound();
        expect(await goesOnAfter(tester, kind, how, sound: quiet), on);
      }
    });
  }

  testWidgets('no room is kept for a speaker: what a sentence means has its '
      'whole line, and ends the paper', (tester) async {
    for (final kind in kinds) {
      await openKind(tester, kind, sound: voice());
      await answerKind(tester, kind);
      final meaning = find.byType(Meaning);
      if (meaning.evaluate().isEmpty) continue;
      final paper = tester.getRect(find.byType(PagePaper).first);
      final line = tester.getRect(meaning.first);
      final reason = kind.name;
      expect(
        line.right,
        closeTo(paper.right - ExerciseMetrics.inset, 0.5),
        reason: reason,
      );
      expect(
        line.bottom,
        closeTo(paper.bottom - SentencePaper.bottom, 1.5),
        reason: reason,
      );
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 300);
    }
  });

  testWidgets('a whole round and its end: nothing is said, and its dots end '
      'the header', (tester) async {
    final sound = useSound(sound: voice());
    await begin(tester, mixed());
    expect(
      tester.getRect(find.byType(ProgressDots)).right,
      closeTo(390 - ExerciseMetrics.side, 0.5),
    );
    await playAsks(tester, wrong: {1, 3});
    await frames(tester, 3000);
    expect(find.byType(RoundEnd), findsOneWidget);
    expect(sound.played, isEmpty);
    expect(speakers, findsNothing);
  });

  testWidgets('a rule\'s stage: every key is pressed, and nothing is said', (
    tester,
  ) async {
    final sound = useSound(sound: voice());
    final card = fixtureStages()['case.accusative']!;
    await show(
      tester,
      page(
        GrammarCardView(
          card: card,
          help: true,
          level: TopicLevel.a1,
          seed: 1,
          cues: StepCues.alone(),
          onDone: () {},
        ),
      ),
    );
    await frames(tester, 1200);
    final stage = tester.getRect(find.byType(RuleSceneView)).topCenter;
    for (var i = 0; i < card.scene!.frames.length; i++) {
      await tester.tapAt(stage + const Offset(0, 60));
      await frames(tester, 3200);
    }
    expect(sound.played, isEmpty);
    expect(speakers, findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            (w.properties.attributedLabel?.string ?? '').contains('anhören'),
      ),
      findsNothing,
    );
  });

  test('no page of an exercise can reach the phone\'s voice', () {
    Iterable<File> under(String folder) =>
        Directory(folder)
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'));
    // The page, its parts, and every view of a rule: no sound at all.
    final silent = [
      ...under('lib/widgets/exercise'),
      ...under('lib/widgets/grammar'),
      for (final name in ['exercise_view', 'choice_view', 'step_cues'])
        File('lib/widgets/topics/$name.dart'),
    ];
    expect(silent.length, greaterThan(40));
    final sound = RegExp(r'unit_sound|flutter_tts|UnitSound|canSay|\.say\(');
    for (final file in silent) {
      // (`exercise_view` plays the tutor's recording through `HearsClips`.)
      expect(
        sound.allMatches(file.readAsStringSync()),
        isEmpty,
        reason: file.path,
      );
    }
    // What plays the tutor's recordings never says anything.
    final hears = File('lib/widgets/topics/hear_views.dart').readAsStringSync();
    expect(hears, isNot(matches(RegExp(r'canSay|\.say\('))));
  });

  testWidgets('"Hör zu und bau den Satz" still plays the tutor\'s own', (
    tester,
  ) async {
    final sound = voice();
    await openKind(
      tester,
      kinds.firstWhere((k) => k.name == 'hear_build'),
      sound: sound,
    );
    await frames(tester, 1000);
    expect(sound.played, isNotEmpty);
    expect(sound.played, everyElement(isA<UnitClip>()));
  });
}
