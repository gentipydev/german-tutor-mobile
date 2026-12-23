import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/topics/exercise_view.dart';

import 'topic_harness.dart';

/// Gap, der/die/das and build: the placement check's cards without a tutor.
void main() {
  const gap = GapStep(
    sentence: 'Ich ___ gern ein Brot.',
    options: ['hätte', 'hat', 'hätten'],
    en: "I'd like a loaf of bread.",
  );
  const article = ArticleStep(
    noun: 'Brezel',
    article: 'die',
    en: 'the pretzel',
  );
  const build = BuildStep(
    sentence: '___ ___ ___ zwei Brötchen, bitte.',
    tiles: ['Ich', 'hätte', 'gern'],
  );

  Future<List<bool>> open(
    WidgetTester tester,
    TopicStep step, {
    bool reduceMotion = false,
    bool help = false,
    double textScale = 1,
  }) async {
    final done = StepRecorder();
    await show(
      tester,
      page(
        ExerciseStepView(
          step: step,
          help: help,
          seed: 3,
          cues: done.cues,
          onAnswer: (right) => done.answer(0, right),
        ),
      ),
      reduceMotion: reduceMotion,
      textScale: textScale,
    );
    await frames(tester, 700); // the cards are in
    return done.firsts;
  }

  final weiter = find.byType(ContinueButton).hitTestable();

  Rect rectOf(WidgetTester tester, String text) => tester.getRect(cardOf(text));

  testWidgets('gap, right: the word flies into its slot, turns sage, sends its '
      'light, and the page goes on by itself', (tester) async {
    final haptics = recordHaptics(tester);
    final done = await open(tester, gap);
    final before = rectOf(tester, 'hätte');
    await tester.tap(cardOf('hätte'));
    await tester.pump();
    expect(lookOf(tester, 'hätte'), CardLook.chosen);
    expect(lookOf(tester, 'hat'), CardLook.dimmed);
    expect(weiter, findsNothing);
    await frames(tester, 500);
    // In the gap now, higher up.
    expect(rectOf(tester, 'hätte').top, lessThan(before.top - 40));
    expect(lookOf(tester, 'hätte'), CardLook.right);
    expect(haptics, contains('HapticFeedbackType.lightImpact'));
    // (The way on is there from the moment it is judged.)
    expect(weiter, findsOneWidget);
    expect(done, isEmpty);
    await frames(tester, 1200);
    expect(done, [true]);
  });

  testWidgets('gap, wrong: it steps down struck through, the right one takes '
      'the gap, and "Weiter" waits', (tester) async {
    final haptics = recordHaptics(tester);
    final done = await open(tester, gap);
    await tester.tap(cardOf('hat'));
    await tester.pump();
    await frames(tester, 900);
    expect(lookOf(tester, 'hat'), CardLook.struck);
    expect(lookOf(tester, 'hätte'), CardLook.reveal);
    expect(haptics, isNot(contains('HapticFeedbackType.lightImpact')));
    expect(weiter, findsOneWidget);
    await frames(tester, 2000);
    expect(done, isEmpty); // it waits
    await tester.tap(find.byType(ContinueButton));
    expect(done, [false]);
  });

  testWidgets('"Weiter" while the word still moves goes on at once', (
    tester,
  ) async {
    final done = await open(tester, gap);
    await tester.tap(cardOf('hätte'));
    await tester.pump();
    await frames(tester, 420);
    await tester.tap(find.byType(ContinueButton));
    expect(done, [true]);
  });

  testWidgets('"Weiß nicht" is always there; the right word lights up in the '
      'gap', (tester) async {
    final done = await open(tester, gap);
    expect(cardOf(null), findsOneWidget);
    await tester.tap(cardOf(null));
    await tester.pump();
    await frames(tester, 900);
    expect(lookOf(tester, 'hätte'), CardLook.reveal);
    await tester.tap(find.byType(ContinueButton));
    expect(done, [false]);
  });

  testWidgets('der, die, das: in their own order; the noun keeps its article', (
    tester,
  ) async {
    final done = await open(tester, article, help: true);
    final xs = [
      for (final a in ['der', 'die', 'das']) rectOf(tester, a).left,
    ];
    expect(xs, orderedEquals([...xs]..sort()));
    expect(find.text('der, die oder das?'), findsOneWidget);
    expect(find.text('Which article?'), findsOneWidget);
    expect(find.text('“the pretzel”'), findsOneWidget);
    await tester.tap(cardOf('die'));
    await tester.pump();
    // (Its drawing draws itself again in the article's colour first.)
    await frames(tester, 1700);
    expect(done, isEmpty);
    await frames(tester, 500);
    expect(done, [true]);
  });

  testWidgets('build, right: tiles go in as they are tapped, a tap sends one '
      'back, and the sentence turns sage tile by tile', (tester) async {
    final done = await open(tester, build);
    await tester.tap(cardOf('Ich'));
    await tester.pump();
    await frames(tester, 300);
    await tester.tap(cardOf('gern'));
    await tester.pump();
    await frames(tester, 300);
    // Second thoughts: "gern" back out.
    await tester.tap(cardOf('gern'));
    await tester.pump();
    await frames(tester, 400);
    expect(lookOf(tester, 'gern'), CardLook.offered);
    for (final tile in ['hätte', 'gern']) {
      await tester.tap(cardOf(tile));
      await tester.pump();
      await frames(tester, 300);
    }
    await frames(tester, 900);
    for (final tile in ['Ich', 'hätte', 'gern']) {
      expect(lookOf(tester, tile), CardLook.right, reason: tile);
    }
    await frames(tester, 1200);
    expect(done, [true]);
  });

  testWidgets('build, wrong: the tiles go into the right order', (
    tester,
  ) async {
    final done = await open(tester, build);
    for (final tile in ['hätte', 'Ich', 'gern']) {
      await tester.tap(cardOf(tile));
      await tester.pump();
      await frames(tester, 300);
    }
    await frames(tester, 1300);
    for (final tile in ['Ich', 'hätte', 'gern']) {
      expect(lookOf(tester, tile), CardLook.reveal, reason: tile);
    }
    final xs = [
      for (final t in ['Ich', 'hätte', 'gern']) rectOf(tester, t).left,
    ];
    expect(xs, orderedEquals([...xs]..sort()));
    await tester.tap(find.byType(ContinueButton));
    expect(done, [false]);
  });

  testWidgets('with reduce motion nothing travels: the word is in its slot '
      'at once', (tester) async {
    final done = await open(tester, gap, reduceMotion: true);
    // In from the first frame.
    for (final w in ['hätte', 'hat', 'hätten']) {
      expect(
        tester
            .widget<AnimatedPositioned>(
              find
                  .ancestor(
                    of: cardOf(w),
                    matching: find.byType(AnimatedPositioned),
                  )
                  .first,
            )
            .duration,
        Duration.zero,
      );
    }
    final before = rectOf(tester, 'hätte');
    await tester.tap(cardOf('hätte'));
    await tester.pump();
    final positioned = tester.widget<AnimatedPositioned>(
      find
          .ancestor(
            of: cardOf('hätte'),
            matching: find.byType(AnimatedPositioned),
          )
          .first,
    );
    expect(positioned.duration, Duration.zero);
    await tester.pump();
    expect(rectOf(tester, 'hätte').top, lessThan(before.top - 40));
    await frames(tester, 1700);
    expect(done, [true]);
  });

  testWidgets('large text: everything fits, nothing overflows', (tester) async {
    for (final step in [gap, article, build]) {
      await open(tester, step, textScale: 2);
      expect(tester.takeException(), isNull);
      expect(cardOf(null), findsOneWidget);
    }
  });
}
