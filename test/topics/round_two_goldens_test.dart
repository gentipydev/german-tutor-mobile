import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/topics/argue_view.dart';
import 'package:german_tutor_mobile/widgets/topics/choice_view.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/reading_view.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';

import 'fake_topics.dart';
import 'topic_harness.dart';

/// Round 2's pages as they look, light and dark (and at large text where it
/// matters): the words in their groups with drawings collected (2026-12-27), a
/// word's plate, an expression's plate, Lesen, a choice after a wrong pick,
/// Argumente's statements, a preparation's Fertig with steps skipped, and the
/// topics page with the learner's level alone, all of it finished.
///
/// (The polish of 2026-12-17 changed the pictures of the plates (no bookmark),
/// of Fertig (no "Merken") and of the topics page (no scores, no "Andere
/// Stufen", no line about the next level).)
void main() {
  final baecker = detailOf('baecker');
  final homeoffice = detailOf('homeoffice');
  final words = baecker.steps.whereType<WordsStep>().single;

  Future<void> golden(WidgetTester tester, String name) => expectLater(
    find.byType(AmbientWash),
    matchesGoldenFile('goldens/round2_$name.png'),
  );

  for (final (name, theme) in [
    ('light', AppTheme.light),
    ('dark', AppTheme.dark),
  ]) {
    testWidgets('words, three opened, $name', (tester) async {
      await show(
        tester,
        page(
          WordsStepView(step: words, help: false, cues: StepRecorder().cues),
        ),
        theme: theme,
      );
      await wordsLand(tester);
      for (final word in ['Brezel', 'bezahlen', 'Kuchen']) {
        await tester.tap(find.text(word));
        await tester.pump();
        await frames(tester, 900);
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pump();
        await frames(tester, 800);
      }
      await golden(tester, 'words_opened_$name');
    });

    testWidgets('a word\'s plate, $name', (tester) async {
      await show(
        tester,
        page(
          WordsStepView(
            step: words,
            help: name == 'light',
            cues: StepRecorder().cues,
          ),
        ),
        theme: theme,
      );
      await wordsLand(tester);
      await tester.tap(find.text('Brezel'));
      await tester.pump();
      await frames(tester, 3200);
      await golden(tester, 'plate_$name');
    });

    testWidgets('Lesen, $name', (tester) async {
      await show(
        tester,
        page(
          ReadingStepView(
            step: homeoffice.steps.whereType<ReadingStep>().single,
            seed: 1,
            cues: StepRecorder().cues,
            onAnswer: (_, _) {},
          ),
        ),
        theme: theme,
      );
      await frames(tester, 1200);
      await golden(tester, 'reading_$name');
    });

    testWidgets('a choice, after a wrong pick, $name', (tester) async {
      final step = homeoffice.steps.whereType<ChoiceStep>().first;
      await show(
        tester,
        page(
          ChoiceStepView(
            step: step,
            seed: 3,
            cues: StepRecorder().cues,
            onAnswer: (_) {},
          ),
        ),
        theme: theme,
      );
      await frames(tester, 1000);
      await tester.tap(replyOf(step.options[1]));
      await tester.pump();
      // (It stands there for a moment first.)
      await frames(tester, 2600);
      await golden(tester, 'choice_$name');
    });

    testWidgets('Argumente, both statements, $name', (tester) async {
      final argue = homeoffice.steps.whereType<ArgueStep>().single;
      await show(
        tester,
        page(
          ArgueStepView(
            step: argue,
            seed: 5,
            cues: StepRecorder().cues,
            onAnswer: (_, _) {},
          ),
        ),
        theme: theme,
      );
      await frames(tester, 1200);
      Future<void> tap(String id) async {
        final text = find.text(argue.point(id).de).last;
        await tester.ensureVisible(text);
        await tester.tap(text);
        await tester.pump();
        await frames(tester, 250);
      }

      for (final id in argue.sides.first.points) {
        await tap(id);
      }
      await frames(tester, 1200);
      for (final side in argue.sides) {
        for (final id in [
          ...side.points.where((id) => id != side.conclusion),
          side.conclusion,
        ]) {
          await tap(id);
        }
        await frames(tester, 2400);
      }
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 400));
      await frames(tester, 600);
      await golden(tester, 'argue_$name');
    });

    testWidgets('a preparation\'s Fertig, steps skipped, $name', (
      tester,
    ) async {
      await show(
        tester,
        page(
          FinishView(
            detail: homeoffice,
            correct: 6,
            total: homeoffice.questions,
            help: false,
            open: const [2, 5],
            onJump: (_) {},
            onAgain: () {},
            onClose: () {},
            onDiscuss: () {},
            tutorName: 'Nico',
          ),
        ),
        theme: theme,
        reduceMotion: true,
      );
      await frames(tester, 600);
      await golden(tester, 'finish_prepare_$name');
    });

    // (2026-12-17: this was "their level, the next suggested": the page
    // shows the learner's level alone now, a finished topic with its check,
    // and no line about the next level, whatever their results.)
    testWidgets('the topics page: their level alone, all of it finished, '
        '$name', (tester) async {
      final source = FakeTopics(help: name == 'light');
      for (final t in topicsAt('A1')) {
        source.progress[t['id'] as String] = progressJson(
          13,
          11,
          total: (t['questions'] as int?) ?? 14,
        );
      }
      final store = TopicStore(source, ownerId: 'mia');
      addTearDown(store.dispose);
      await show(
        tester,
        TopicsScreen(
          store: store,
          onClose: () {},
          level: CefrLevel.a1,
          random: math.Random(1),
        ),
        theme: theme,
      );
      await frames(tester, 2600);
      expect(find.byType(TopicCard), findsNWidgets(topicsAt('A1').length));
      expect(find.byType(TopicCheck), findsNWidgets(topicsAt('A1').length));
      await golden(tester, 'list_levels_$name');
    });
  }

  testWidgets('words at large text, scrolled', (tester) async {
    await show(
      tester,
      page(WordsStepView(step: words, help: true, cues: StepRecorder().cues)),
      textScale: 2,
    );
    await wordsLand(tester);
    await tester.drag(find.text('Kuchen'), const Offset(0, -330));
    await frames(tester, 1500);
    expect(tester.takeException(), isNull);
    await golden(tester, 'words_large');
  });

  testWidgets('a word\'s plate at large text', (tester) async {
    await show(
      tester,
      page(WordsStepView(step: words, help: true, cues: StepRecorder().cues)),
      textScale: 2,
    );
    await wordsLand(tester);
    await tester.ensureVisible(find.text('bezahlen'));
    await frames(tester, 400);
    await tester.tap(find.text('bezahlen'));
    await tester.pump();
    await frames(tester, 3200);
    expect(find.byType(FocusPlate), findsOneWidget);
    expect(tester.takeException(), isNull);
    await golden(tester, 'plate_large');
  });

  testWidgets('an expression\'s plate', (tester) async {
    final step = homeoffice.steps.whereType<ExpressionsStep>().single;
    await show(
      tester,
      page(WordsStepView.expressions(step: step, cues: StepRecorder().cues)),
    );
    await wordsLand(tester);
    await tester.tap(find.text(step.items[1].de));
    await tester.pump();
    await frames(tester, 2400);
    await golden(tester, 'plate_expression');
  });
}
