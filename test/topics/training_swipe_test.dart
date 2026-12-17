import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/dialogue_view.dart';
import 'package:german_tutor_mobile/widgets/topics/exercise_view.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/match_view.dart';
import 'package:german_tutor_mobile/widgets/topics/training_view.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';

import 'fake_topics.dart';
import 'topic_harness.dart';

/// Round 2: the learner swipes between a training's steps (or taps a dot of
/// the pill), each step keeps its state for the visit, skipping is fine, and
/// the go's result is sent once.
void main() {
  late FakeTopics source;
  late TopicStore store;

  Future<TopicDetail> open(WidgetTester tester, {String id = 'baecker'}) async {
    source = FakeTopics();
    store = TopicStore(source, ownerId: 'mia');
    addTearDown(store.dispose);
    await show(
      tester,
      TopicsScreen(store: store, onClose: () {}, random: math.Random(1)),
    );
    await frames(tester, 2000);
    final detail = store.detailOf(id)!;
    await tester.ensureVisible(find.text(detail.topic.titleDe));
    await tester.pump();
    await tester.tap(find.text(detail.topic.titleDe));
    await tester.pump();
    await frames(tester, 1600);
    return detail;
  }

  /// The pill's marks, as the training shows them now.
  List<StepMark> marks(WidgetTester tester) =>
      tester.widget<ProgressDots>(find.byType(ProgressDots)).marks;

  /// A finger across the page, as a learner swipes.
  Future<void> swipe(WidgetTester tester, {bool back = false}) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(back ? 30 : -30, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pump();
    await frames(tester, 800);
  }

  Future<void> until(WidgetTester tester, Finder finder) async {
    for (var t = 0; t < 12000; t += 50) {
      if (finder.hitTestable().evaluate().isNotEmpty) {
        await frames(tester, 400);
        return;
      }
      await tester.pump(const Duration(milliseconds: 50));
    }
    fail('never came: $finder');
  }

  testWidgets('swipe on and back: the dialogue keeps what was picked and '
      'resumes where it stopped; the words don\'t rise again', (tester) async {
    final detail = await open(tester);
    final dialogue = detail.steps[1] as DialogueStep;
    final asks = dialogue.lines.where((l) => l.asks).toList();
    expect(marks(tester).first, StepMark.current);

    await swipe(tester);
    expect(marks(tester)[1], StepMark.current);
    expect(marks(tester)[0], StepMark.done); // shown: done
    final talk = tester.state(find.byType(DialogueStepView));
    await until(tester, replyOf(asks[0].choices!.first.de));
    await tester.tap(replyOf(asks[0].choices!.first.de).hitTestable().first);
    await tester.pump();
    await frames(tester, 1200);

    // Back to the words, mid-dialogue: they are as they were, risen.
    await swipe(tester, back: true);
    final kuchen = tester.widget<FadeTransition>(
      find
          .ancestor(
            of: find.text('Kuchen'),
            matching: find.byType(FadeTransition),
          )
          .first,
    );
    expect(kuchen.opacity.value, 1);

    // On again: the same dialogue, its picked line in the chat, and the talk
    // goes on from there.
    await swipe(tester);
    expect(
      identical(tester.state(find.byType(DialogueStepView)), talk),
      isTrue,
    );
    expect(find.text(asks[0].choices!.first.de), findsOneWidget);
    await until(tester, replyOf(asks[1].choices!.first.de));
  });

  testWidgets('a dot jumps to its step; a far one is faded to, its '
      'neighbours untouched', (tester) async {
    final detail = await open(tester);
    final match = detail.steps.indexWhere((s) => s is MatchStep);
    await tester.tap(
      find
          .descendant(
            of: find.byType(ProgressDots),
            matching: find.byType(GestureDetector),
          )
          .at(match),
    );
    await tester.pump();
    await frames(tester, 900);
    expect(marks(tester)[match], StepMark.current);
    expect(find.byType(MatchStepView), findsOneWidget);
    // Nothing between was built on the way.
    expect(find.byType(DialogueStepView, skipOffstage: false), findsNothing);
    // A neighbour slides in.
    await tester.tap(
      find
          .descendant(
            of: find.byType(ProgressDots),
            matching: find.byType(GestureDetector),
          )
          .at(match - 1),
    );
    await tester.pump();
    await frames(tester, 700);
    expect(marks(tester)[match - 1], StepMark.current);
    expect(find.byType(ExerciseStepView), findsOneWidget);
  });

  testWidgets('skipped steps: their dots stay open, their questions count as '
      'not answered; Fertig says so, with a way back; sent once, as the go '
      'ends', (tester) async {
    final detail = await open(tester);
    final last = detail.steps.length - 1;
    // Straight to the last step, then on to Fertig.
    await tester.tap(
      find
          .descendant(
            of: find.byType(ProgressDots),
            matching: find.byType(GestureDetector),
          )
          .at(last),
    );
    await tester.pump();
    await frames(tester, 900);
    await swipe(tester);
    expect(find.byType(FinishView), findsOneWidget);
    final skipped = [
      for (var i = 1; i < last; i++) i, // the words were shown at the start
      last,
    ];
    expect(find.text(FinishView.skippedLine(skipped.length)), findsOneWidget);
    expect(source.finished, isEmpty); // not complete: it waits for the end
    expect(marks(tester).sublist(1), everyElement(StepMark.waiting));

    // The way back: the first skipped step.
    await tester.tap(find.text('Zurück zu den Schritten'));
    await tester.pump();
    await frames(tester, 900);
    expect(marks(tester)[1], StepMark.current);
    expect(find.byType(DialogueStepView), findsOneWidget);

    // Leaving sends it, once: none of its questions were answered.
    await tester.tap(find.byIcon(Icons.close_rounded).first);
    await tester.pump();
    await frames(tester, 900);
    expect(source.finished, [('baecker', 0, detail.questions)]);
    await frames(tester, 1000);
    expect(source.finished, hasLength(1));
  });

  testWidgets('a go complete at Fertig is sent at once, and once, however '
      'often Fertig is passed', (tester) async {
    final detail = await open(tester, id: 'wochenende');
    // Everything but the last step answered through the page helpers is
    // long; the test seam starts on the last one, the others skipped …
    expect(detail.steps.length, greaterThan(2));
    // … so here every step is done by hand: the words are shown, the rest
    // answered "Weiß nicht" where it can be.
    for (var i = 1; i < detail.steps.length; i++) {
      await swipe(tester);
      final step = detail.steps[i];
      switch (step) {
        case DialogueStep(:final lines):
          for (final line in lines.where((l) => l.asks)) {
            await until(tester, replyOf(line.choices!.first.de));
            await tester.tap(
              replyOf(line.choices!.first.de).hitTestable().first,
            );
            await tester.pump();
            await frames(tester, 1500);
          }
        case MatchStep(:final pairs):
          for (final p in pairs) {
            await tester.tap(replyOf(p.de).hitTestable().first);
            await tester.pump();
            await tester.tap(replyOf(p.en).hitTestable().first);
            await tester.pump();
            await frames(tester, 900);
          }
        case GapStep() || ArticleStep() || BuildStep():
          await tester.tap(cardOf(null).hitTestable().first); // Weiß nicht
          await tester.pump();
          await frames(tester, 900);
        default:
      }
    }
    await swipe(tester);
    expect(find.byType(FinishView), findsOneWidget);
    expect(source.finished, hasLength(1));
    final (_, correct, total) = source.finished.single;
    expect(total, detail.questions);
    expect(correct, greaterThan(0));
    await swipe(tester, back: true);
    await swipe(tester);
    await tester.tap(find.byType(ContinueButton).hitTestable().last);
    await tester.pump();
    await frames(tester, 900);
    expect(source.finished, hasLength(1));
  });

  testWidgets('iOS: a swipe from the left edge leaves the topic, not the '
      'step', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await open(tester);
    await swipe(tester);
    expect(marks(tester)[1], StepMark.current);
    await tester.dragFrom(const Offset(5, 500), const Offset(200, 0));
    await tester.pump();
    await frames(tester, 900);
    expect(find.byType(TrainingView), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a word\'s plate holds the pager: a fling on it steps the '
      'word, not the step', (tester) async {
    await open(tester);
    await tester.tap(find.text('Brezel'));
    await tester.pump();
    await frames(tester, 900);
    expect(find.text('2 von 8'), findsOneWidget);
    await tester.fling(find.byType(FocusPlate), const Offset(-200, 0), 1000);
    await tester.pump();
    await frames(tester, 700);
    expect(find.text('3 von 8'), findsOneWidget);
    expect(marks(tester).first, StepMark.current);
    // Back closes the plate first, then the training.
    final screen = tester.state<State<TopicsScreen>>(find.byType(TopicsScreen));
    expect(screen.mounted, isTrue);
  });

  // (No "Merken" since 2026-12-17, on a plate or on Fertig: a finished
  // topic's words go into the notebook by themselves. This was "Merken on a
  // plate goes the same route as on Fertig, and shows the same".)
  testWidgets('nothing to keep, on a word\'s plate or on Fertig: the words '
      'are listed there as they are', (tester) async {
    final detail = await open(tester);
    await tester.tap(find.text('Brezel'));
    await tester.pump();
    await frames(tester, 900);
    expect(find.byType(FocusPlate), findsOneWidget);
    expect(find.byIcon(Icons.bookmark_border_rounded), findsNothing);
    expect(find.byIcon(Icons.bookmark_rounded), findsNothing);
    await tester.tap(find.byIcon(Icons.close_rounded).last);
    await tester.pump();
    await frames(tester, 700);
    // On Fertig too.
    await tester.tap(
      find
          .descendant(
            of: find.byType(ProgressDots),
            matching: find.byType(GestureDetector),
          )
          .at(detail.steps.length - 1),
    );
    await tester.pump();
    await frames(tester, 900);
    await swipe(tester);
    final fertig = find.byType(FinishView);
    expect(fertig, findsOneWidget);
    for (final word in detail.words) {
      final row = find.descendant(of: fertig, matching: find.text(word.de));
      await tester.dragUntilVisible(
        row,
        find.descendant(of: fertig, matching: find.byType(ListView)),
        const Offset(0, -120),
      );
      expect(row, findsOneWidget);
    }
    expect(find.text('Merken'), findsNothing);
    expect(find.text('Gemerkt'), findsNothing);
    expect(find.byIcon(Icons.bookmark_border_rounded), findsNothing);
    expect(find.byIcon(Icons.bookmark_rounded), findsNothing);
  });
}
