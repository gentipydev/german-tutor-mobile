// Hören and the listening exercises (the course, 3.5; phase 2,
// 2026-12-17): the scene that builds as it is heard, and Was hörst du?,
// Welches Wort?, Hör und bau. Every sound here is the fake's, in the
// test's own time.
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/spoken_text.dart';
import 'package:german_tutor_mobile/widgets/topics/exercise_view.dart';
import 'package:german_tutor_mobile/widgets/topics/hear_views.dart';
import 'package:german_tutor_mobile/widgets/topics/listen_view.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/fake_sound.dart';
import 'topic_harness.dart';

/// A step's cues that can be switched off and on (the learner swipes away
/// and back).
StepCues _cues({bool active = true, List<int>? nexts}) => StepCues(
  active: active,
  entered: false,
  onEntered: () {},
  onNext: () => nexts?.add(1),
);

/// Frames until [finder] finds something (at most [ms]).
Future<void> _until(WidgetTester tester, Finder finder, {int ms = 8000}) async {
  for (var t = 0; t < ms; t += 50) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 50));
  }
  fail('never came: $finder');
}

void main() {
  group('Hören', () {
    late FakeUnitSound sound;
    late ListenStep step;
    late int heard;

    Future<void> open(
      WidgetTester tester, {
      bool help = false,
      bool active = true,
      String? tutor,
    }) async {
      heard = 0;
      await show(
        tester,
        page(
          ListenStepView(
            step: step,
            help: help,
            cues: _cues(active: active),
            tutor: tutor,
            onHeard: () => heard++,
          ),
        ),
      );
    }

    /// How many of [text]'s words are lit.
    int lit(WidgetTester tester, String text) => tester
        .widget<SpokenText>(
          find.byWidgetPredicate((w) => w is SpokenText && w.text == text),
        )
        .said!
        .value;

    setUp(() {
      sound = useSound();
      step = detailOf('hallo').steps.whereType<ListenStep>().single;
    });

    testWidgets('the scene builds bubble by bubble as each line is said, its '
        'words lighting up as they are heard', (tester) async {
      await open(tester);
      final first = step.dialogue.lines.first.de!;
      await tester.pump(ListenStepView.firstLine);
      await frames(tester, 300);
      expect(find.text(first), findsOneWidget);
      expect(sound.played, hasLength(1));
      expect((sound.played.single as UnitClip).key, 'hallo/l_l1');
      // Half way through: some words lit, not all.
      await frames(tester, 400);
      final words = SpokenText.words(first).length;
      expect(lit(tester, first), inExclusiveRange(0, words));
      await frames(tester, 1500);
      expect(lit(tester, first), words);
      // The next line comes once the first is over: the learner's own, the
      // right reply.
      expect(sound.playing.value, isNull);
      await _until(
        tester,
        find.text(ListenStep.saidIn(step.dialogue.lines[1])),
      );
      expect(heard, 0);
      await frames(tester, 8000);
      expect(sound.played, hasLength(step.dialogue.lines.length));
      expect(heard, 1);
      expect(find.byType(ContinueButton), findsOneWidget);
      expect(find.text(ListenStepView.again), findsOneWidget);
    });

    testWidgets('a tap on a bubble plays it again; the scene waits and goes '
        'on with its line', (tester) async {
      await open(tester);
      await _until(
        tester,
        find.text(ListenStep.saidIn(step.dialogue.lines[1])),
      );
      await frames(tester, 300); // line 2 is being said
      expect((sound.played.last as UnitClip).key, 'hallo/l_l2');
      final first = find.text(step.dialogue.lines.first.de!);
      await tester.tap(first);
      await tester.pump();
      expect((sound.played.last as UnitClip).key, 'hallo/l_l1');
      await frames(tester, 2400);
      // Then the line it was in, from its start.
      expect(
        sound.played.map((c) => (c as UnitClip).key).skip(3).first,
        'hallo/l_l2',
      );
      await frames(tester, 8000);
      expect(heard, 1);
    });

    testWidgets('for A0–A1 a tap shows the line\'s English', (tester) async {
      await open(tester, help: true);
      await frames(tester, 1500);
      final en = step.dialogue.lines.first.en!;
      expect(find.text(en), findsNothing);
      await tester.tap(find.text(step.dialogue.lines.first.de!));
      await tester.pump();
      await frames(tester, 300);
      expect(find.text(en), findsOneWidget);
      await frames(tester, 12000);
    });

    testWidgets('left, it stops; back, it goes on with the line it was in', (
      tester,
    ) async {
      await open(tester);
      await frames(tester, 900);
      expect(sound.playing.value, isNotNull);
      await open(tester, active: false);
      await tester.pump();
      expect(sound.playing.value, isNull);
      final before = sound.played.length;
      await frames(tester, 3000);
      expect(sound.played, hasLength(before));
      await open(tester);
      await frames(tester, 900);
      expect((sound.played.last as UnitClip).key, 'hallo/l_l1');
      await frames(tester, 9000);
      expect(heard, 1);
    });

    testWidgets('"Noch einmal" plays the scene from its first line', (
      tester,
    ) async {
      await open(tester);
      await frames(tester, 10000);
      expect(heard, 1);
      final before = sound.played.length;
      await tester.tap(find.text(ListenStepView.again));
      await frames(tester, 900);
      expect((sound.played[before] as UnitClip).key, 'hallo/l_l1');
      await frames(tester, 12000);
      expect(heard, 1, reason: 'done once per go');
    });
  });

  group('Was hörst du?', () {
    late FakeUnitSound sound;
    setUp(() => sound = useSound());

    HearPickStep pick() =>
        detailOf('baecker').steps.whereType<HearPickStep>().single;

    Future<List<bool>> open(WidgetTester tester, {List<int>? nexts}) async {
      final answers = <bool>[];
      await show(
        tester,
        page(
          HearStepView(
            step: pick(),
            help: true,
            seed: 3,
            cues: _cues(nexts: nexts),
            onAnswer: answers.add,
          ),
        ),
      );
      return answers;
    }

    testWidgets('the line plays by itself once; the speaker plays it again as '
        'often as wanted', (tester) async {
      await open(tester);
      await frames(tester, 1500);
      expect(sound.played, hasLength(1));
      expect((sound.played.single as UnitClip).key, 'baecker/l_l5');
      await frames(tester, 3000);
      expect(sound.played, hasLength(1));
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.bySemanticsLabel(HearButton.label));
        await tester.pump();
        await frames(tester, 3000);
      }
      expect(sound.played, hasLength(4));
    });

    testWidgets('hearing it again never costs the point: right after five '
        'listens is right', (tester) async {
      final nexts = <int>[];
      final answers = await open(tester, nexts: nexts);
      await frames(tester, 1000);
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.bySemanticsLabel(HearButton.label));
        await tester.pump();
      }
      await frames(tester, 3000);
      await tester.tap(find.text(pick().options.first));
      await tester.pump();
      expect(answers, [true]);
      await frames(tester, 1500);
      expect(nexts, [1]);
      // What was heard, in English for A0–A1.
      expect(find.text('“${pick().en}”'), findsOneWidget);
    });

    testWidgets('wrong: the right one lights up, and "Weiter" waits', (
      tester,
    ) async {
      final nexts = <int>[];
      final answers = await open(tester, nexts: nexts);
      await frames(tester, 3000);
      await tester.tap(find.text(pick().options[1]));
      await tester.pump();
      await frames(tester, 2000);
      expect(answers, [false]);
      expect(nexts, isEmpty);
      expect(find.byType(ContinueButton).hitTestable(), findsOneWidget);
    });
  });

  group('Welches Wort?', () {
    late FakeUnitSound sound;
    setUp(() => sound = useSound());

    testWidgets('a word plays; its drawing among three; the word shows once '
        'answered', (tester) async {
      final step = detailOf('hallo').steps.whereType<HearWordStep>().single;
      final answers = <bool>[];
      await show(
        tester,
        page(
          HearStepView(
            step: step,
            help: true,
            seed: 1,
            cues: _cues(),
            onAnswer: answers.add,
          ),
        ),
      );
      await frames(tester, 1500);
      expect((sound.played.single as UnitClip).key, 'hallo/w_nacht');
      // Three pictures (their meanings for a screen reader), no words yet.
      for (final w in step.options) {
        expect(find.bySemanticsLabel(w.en), findsOneWidget);
      }
      expect(find.text('Nacht'), findsNothing);
      await tester.tap(find.bySemanticsLabel(step.word.en));
      await tester.pump();
      await frames(tester, 600);
      expect(answers, [true]);
      expect(find.text('Nacht'), findsOneWidget);
    });
  });

  group('Hör und bau', () {
    late FakeUnitSound sound;
    setUp(() => sound = useSound());

    testWidgets('its line plays by itself, and again from its speaker; built '
        'in order, it is right', (tester) async {
      final step = detailOf('baecker').steps.whereType<HearBuildStep>().single;
      final answers = <bool>[];
      await show(
        tester,
        page(
          ExerciseStepView(
            step: step,
            help: false,
            seed: 2,
            cues: _cues(),
            onAnswer: answers.add,
          ),
        ),
      );
      await frames(tester, 1500);
      expect((sound.played.single as UnitClip).key, 'baecker/l_l6');
      expect(find.text('Hör zu und bau den Satz'), findsOneWidget);
      await frames(tester, 2000); // heard to its end
      await tester.tap(find.bySemanticsLabel(HearButton.label));
      await tester.pump();
      expect(sound.played, hasLength(2));
      for (final tile in step.tiles) {
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is PlacementCard && w.option?.text == tile,
          ),
        );
        await frames(tester, 300);
      }
      await frames(tester, 1000);
      expect(answers, [true]);
    });

    testWidgets('a build without sound is as before: no speaker', (
      tester,
    ) async {
      final step = detailOf('baecker').steps.whereType<BuildStep>().first;
      await show(
        tester,
        page(
          ExerciseStepView(
            step: step,
            help: false,
            seed: 2,
            cues: _cues(),
            onAnswer: (_) {},
          ),
        ),
      );
      await frames(tester, 1500);
      expect(find.bySemanticsLabel(HearButton.label), findsNothing);
      expect(sound.played, isEmpty);
    });
  });
}
