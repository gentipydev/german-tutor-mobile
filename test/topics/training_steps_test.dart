import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/dialogue_view.dart';
import 'package:german_tutor_mobile/widgets/topics/exercise_view.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/match_view.dart';
import 'package:german_tutor_mobile/widgets/topics/step_swipe.dart';
import 'package:german_tutor_mobile/widgets/topics/training_view.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';

import '../course/course_harness.dart';
import '../course/fake_sound.dart';
import '../grammar/fake_grammar.dart';
import 'fake_topics.dart';
import 'topic_harness.dart';

/// Moving between a training's steps: a finger across the page (2026-12-27; how
/// far, how fast: step_swipe_test.dart), a right answer, a dot of the pill (any
/// step, forward too: skipping stays possible, on purpose), a step's sign of a
/// swipe, and, once Fertig was reached in a go, the flag after the dots. Each
/// step keeps its state for the visit, and the go's result is sent once.
void main() {
  late FakeTopics source;
  late TopicStore store;

  Future<TopicDetail> open(
    WidgetTester tester, {
    String id = 'baecker',
    CefrLevel? level,
  }) async {
    source = FakeTopics();
    store = TopicStore(source, ownerId: 'mia');
    addTearDown(store.dispose);
    await show(
      tester,
      TopicsScreen(
        store: store,
        onClose: () {},
        level: level,
        random: math.Random(1),
      ),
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

  /// Where the pages stand (0: the first step, at rest).
  double pager(WidgetTester tester) =>
      tester.widget<PageView>(find.byType(PageView)).controller!.offset;

  Future<void> tapAndWait(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pump();
    await frames(tester, 900);
  }

  testWidgets('a finger across the page goes on, step by step, and back again; '
      'the words count as done once they are left', (tester) async {
    await open(tester);
    expect(pageOf(tester), 0);
    await drag(tester);
    expect(pageOf(tester), 1);
    expect(pager(tester), 390);
    expect(marks(tester)[0], StepMark.done);
    expect(find.byType(DialogueStepView).hitTestable(), findsOneWidget);
    await drag(tester);
    expect(pageOf(tester), 2);
    await drag(tester, back: true);
    expect(pageOf(tester), 1);
    await drag(tester, back: true);
    expect(pageOf(tester), 0);
    expect(find.byType(WordsStepView).hitTestable(), findsOneWidget);
    // Before the first there is none.
    await drag(tester, back: true);
    expect(pageOf(tester), 0);
    expect(pager(tester), 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no "Weiter" on the words: the sign of a swipe, under them and '
      'never over them; a tap on it goes on, too', (tester) async {
    await open(tester);
    final words = find.byType(WordsStepView);
    // Not before they lie in their groups.
    expect(wayOn(), findsNothing);
    await wordsLand(tester);
    expect(find.byType(ContinueButton), findsNothing);
    expect(find.text('Weiter'), findsNothing);
    final sign = find.descendant(of: words, matching: find.byType(SwipeSign));
    expect(sign.hitTestable(), findsOneWidget);
    expect(find.text(SwipeSign.text), findsOneWidget);
    for (final card
        in find
            .descendant(of: words, matching: find.byType(WordTile))
            .evaluate()) {
      expect(
        tester.getRect(find.byWidget(card.widget)).bottom,
        lessThanOrEqualTo(tester.getRect(sign).top),
      );
    }
    await tapAndWait(tester, sign);
    expect(pageOf(tester), 1);
    expect(marks(tester)[0], StepMark.done);
    expect(find.byType(DialogueStepView).hitTestable(), findsOneWidget);
  });

  testWidgets(
    'not while a word\'s plate is open: a tap where the sign is closes '
    'the plate, a finger across the page moves nothing; a screen reader '
    'doesn\'t find the way on',
    (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      await wordsLand(tester);
      final where = tester.getCenter(find.byType(SwipeSign));
      expect(find.semantics.byLabel('Weiter'), findsOne);
      await tapAndWait(tester, find.text('Brezel'));
      expect(find.byType(FocusPlate), findsOneWidget);
      expect(wayOn(), findsNothing);
      expect(find.semantics.byLabel('Weiter'), findsNothing);
      // Beside the plate, where nothing is but the page.
      await drag(tester, from: Offset(380, where.dy));
      expect(pageOf(tester), 0);
      expect(pager(tester), 0);
      expect(find.byType(FocusPlate), findsOneWidget);
      await tester.tapAt(where);
      await tester.pump();
      await frames(tester, 900);
      expect(find.byType(FocusPlate), findsNothing);
      expect(pageOf(tester), 0);
      // Closed: it goes on again.
      await drag(tester);
      expect(pageOf(tester), 1);
      handle.dispose();
    },
  );

  testWidgets('a preparation\'s expressions have the sign, too', (
    tester,
  ) async {
    final detail = await open(tester, id: 'homeoffice', level: CefrLevel.b1);
    final at = detail.steps.indexWhere((s) => s is ExpressionsStep);
    expect(at, 1);
    await toStep(tester, at);
    await wordsLand(tester);
    final go = find.descendant(
      of: find.byType(WordsStepView),
      matching: find.byType(SwipeSign),
    );
    await tapAndWait(tester, go.hitTestable());
    expect(pageOf(tester), at + 1);
  });

  testWidgets('back and on by the dots: the dialogue keeps what was picked '
      'and resumes where it stopped; the words don\'t come again', (
    tester,
  ) async {
    final detail = await open(tester);
    final dialogue = detail.steps[1] as DialogueStep;
    final asks = dialogue.lines.where((l) => l.asks).toList();
    expect(marks(tester).first, StepMark.current);

    await drag(tester);
    expect(marks(tester)[1], StepMark.current);
    expect(marks(tester)[0], StepMark.done); // shown and left: done
    final talk = tester.state(find.byType(DialogueStepView));
    await until(tester, replyOf(asks[0].choices!.first.de));
    await tester.tap(replyOf(asks[0].choices!.first.de).hitTestable().first);
    await tester.pump();
    await frames(tester, 1200);

    // Back to the words, mid-dialogue: they are as they were.
    await toStep(tester, 0);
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
    await toStep(tester, 1);
    expect(
      identical(tester.state(find.byType(DialogueStepView)), talk),
      isTrue,
    );
    expect(find.text(asks[0].choices!.first.de), findsOneWidget);
    await until(tester, replyOf(asks[1].choices!.first.de));
  });

  testWidgets('a dot jumps to its step, forward too; a far one is faded to, '
      'its neighbours untouched', (tester) async {
    final detail = await open(tester);
    final match = detail.steps.indexWhere((s) => s is MatchStep);
    await tapAndWait(tester, dotOf(match));
    expect(marks(tester)[match], StepMark.current);
    expect(find.byType(MatchStepView), findsOneWidget);
    // Nothing between was built on the way.
    expect(find.byType(DialogueStepView, skipOffstage: false), findsNothing);
    // A neighbour slides in.
    await tester.tap(dotOf(match - 1));
    await tester.pump();
    await frames(tester, 700);
    expect(marks(tester)[match - 1], StepMark.current);
    expect(find.byType(ExerciseStepView), findsOneWidget);
  });

  group('the pill on a narrow phone', () {
    /// A long unit (Beim Arzt, A2: 15 steps with its sound and its grammar
    /// card) on a 375 pt phone, from [firstStep].
    Future<TopicDetail> long(WidgetTester tester, {int firstStep = 0}) async {
      useSound(clips: FakeUnitClips());
      GrammarSet.current = fixtureGrammar();
      addTearDown(() => GrammarSet.current = GrammarSet.none);
      final detail = detailOf('arzt');
      expect(detail.steps, hasLength(15));
      final store = TopicStore(FakeTopics(), ownerId: 'mia');
      addTearDown(store.dispose);
      await show(
        tester,
        page(
          TrainingView(
            detail: detail,
            store: store,
            onClose: () {},
            random: math.Random(1),
            firstStep: firstStep,
          ),
        ),
        size: const Size(375, 667),
      );
      await frames(tester, 1200);
      return detail;
    }

    List<Rect> areas(WidgetTester tester) => [
      for (final e
          in find
              .descendant(
                of: find.byType(ProgressDots),
                matching: find.byType(GestureDetector),
              )
              .evaluate())
        tester.getRect(find.byWidget(e.widget)),
    ];

    void expectFills(WidgetTester tester, int count) {
      final rects = areas(tester);
      expect(rects, hasLength(count));
      for (var i = 1; i < rects.length; i++) {
        // One after the other, nothing dead between them, the row's height.
        expect(rects[i].left, closeTo(rects[i - 1].right, 0.01));
        expect(rects[i].height, 48);
      }
      final close = tester.getRect(
        find.ancestor(
          of: find.byIcon(Icons.close_rounded),
          matching: find.byType(IconButton),
        ),
      );
      expect(rects.last.right, lessThanOrEqualTo(close.left));
      expect(rects.first.left, greaterThanOrEqualTo(375 - close.right));
    }

    testWidgets('15 steps: the dots\' areas fill the pill, one after the '
        'other, clear of "×"', (tester) async {
      await long(tester);
      expectFills(tester, 15);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with Fertig\'s flag too: they make room, none under "×"', (
      tester,
    ) async {
      await long(tester, firstStep: 15);
      expect(endMark(), findsOneWidget);
      expectFills(tester, 16);
      // The flag is a finger wide.
      expect(tester.getSize(endMark()).width, ProgressDots.endWidth);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('skipped steps: their dots stay open, their questions count as '
      'not answered; Fertig says so, with a way back; its flag leads back to '
      'it in one tap; sent once, as the go ends', (tester) async {
    final detail = await open(tester);
    final last = detail.steps.length - 1;
    // Straight to the last step, on purpose, and through it to Fertig.
    await toStep(tester, last);
    expect(endMark(), findsNothing, reason: 'Fertig not reached yet');
    await answer(tester, detail.steps[last]);
    await onFrom(tester, last);
    expect(onFertig(tester), isTrue);
    final skipped = [for (var i = 1; i < last; i++) i];
    expect(find.text(FinishView.skippedLine(skipped.length)), findsOneWidget);
    expect(source.finished, isEmpty); // not complete: it waits for the end
    expect(marks(tester).sublist(1, last), everyElement(StepMark.waiting));
    expect(endMark(), findsOneWidget);

    // The way back: the first skipped step.
    await tapAndWait(tester, find.text('Zurück zu den Schritten'));
    expect(marks(tester)[1], StepMark.current);
    expect(find.byType(DialogueStepView), findsOneWidget);
    // Fertig is one tap away, wherever the learner is.
    await toStep(tester, 3);
    await tapAndWait(tester, endMark());
    expect(onFertig(tester), isTrue);

    // Leaving sends it, once: only the last step was answered.
    await tester.tap(find.byIcon(Icons.close_rounded).first);
    await tester.pump();
    await frames(tester, 900);
    expect(source.finished, [('baecker', 1, detail.questions)]);
    await frames(tester, 1000);
    expect(source.finished, hasLength(1));
  });

  testWidgets('the flag: none before Fertig, "Fertig, jetzt" on it, '
      '"Fertig" from a step; "Nochmal" begins a go without it', (tester) async {
    final handle = tester.ensureSemantics();
    final detail = await open(tester);
    expect(find.bySemanticsLabel(RegExp('^Fertig')), findsNothing);
    final last = detail.steps.length - 1;
    await toStep(tester, last);
    await answer(tester, detail.steps[last]);
    await onFrom(tester, last);
    expect(onFertig(tester), isTrue);
    expect(tester.getSemantics(endMark()).label, 'Fertig, jetzt');
    await toStep(tester, 0);
    expect(tester.getSemantics(endMark()).label, 'Fertig');
    expect(tester.getSemantics(endMark()).flagsCollection.isButton, isTrue);
    await tapAndWait(tester, endMark());
    expect(onFertig(tester), isTrue);
    await tapAndWait(tester, find.text('Nochmal'));
    expect(pageOf(tester), 0);
    expect(endMark(), findsNothing);
    handle.dispose();
  });

  testWidgets('a go complete at Fertig is sent at once, and once, however '
      'often Fertig is passed', (tester) async {
    final detail = await open(tester, id: 'wochenende');
    expect(detail.steps.length, greaterThan(2));
    for (var i = 0; i < detail.steps.length; i++) {
      await answer(tester, detail.steps[i]);
      await onFrom(tester, i);
    }
    expect(onFertig(tester), isTrue);
    expect(source.finished, hasLength(1));
    final (_, correct, total) = source.finished.single;
    expect(total, detail.questions);
    expect(correct, total);
    // Back to a step and to Fertig again by its flag; "Fertig" leaves.
    await toStep(tester, detail.steps.length - 1);
    await tapAndWait(tester, endMark());
    expect(onFertig(tester), isTrue);
    await tester.tap(find.byType(ContinueButton).hitTestable().last);
    await tester.pump();
    await frames(tester, 900);
    expect(source.finished, hasLength(1));
  });

  testWidgets('nothing moves by itself on a learner\'s first topic: the pages '
      'wait for a finger', (tester) async {
    await open(tester);
    for (var t = 0; t < 8000; t += 40) {
      await tester.pump(const Duration(milliseconds: 40));
      expect(pager(tester), 0, reason: 'at $t ms');
    }
    expect(pageOf(tester), 0);
    expect(store.marks.swiped, isFalse, reason: 'nothing marked either');
  });

  testWidgets('iOS: from the left edge a finger draws the step before back in; '
      'from the first step it leaves the topic', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await open(tester);
    await drag(tester);
    expect(pageOf(tester), 1);
    await drag(tester, back: true, from: const Offset(5, 500));
    expect(find.byType(TrainingView), findsOneWidget);
    expect(pageOf(tester), 0);
    // With a word's plate open it closes that first.
    await wordsLand(tester);
    await tapAndWait(tester, find.text('Brezel'));
    await drag(tester, back: true, from: const Offset(5, 500));
    expect(find.byType(FocusPlate), findsNothing);
    expect(find.byType(TrainingView), findsOneWidget);
    await drag(tester, back: true, from: const Offset(5, 500));
    expect(find.byType(TrainingView), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a word\'s plate holds the dots: a fling on it steps the word, '
      'not the step', (tester) async {
    await open(tester);
    await tapAndWait(tester, find.text('Brezel'));
    expect(find.text('2 von 8'), findsOneWidget);
    await tester.fling(find.byType(FocusPlate), const Offset(-200, 0), 1000);
    await tester.pump();
    await frames(tester, 700);
    expect(find.text('3 von 8'), findsOneWidget);
    expect(marks(tester).first, StepMark.current);
    // A dot does nothing while the plate is open.
    await tester.tap(dotOf(2), warnIfMissed: false);
    await tester.pump();
    await frames(tester, 700);
    expect(marks(tester).first, StepMark.current);
    expect(find.byType(FocusPlate), findsOneWidget);
  });

  // (No "Merken" since 2026-12-17, on a plate or on Fertig: a finished
  // topic's words go into the notebook by themselves.)
  testWidgets('nothing to keep, on a word\'s plate or on Fertig: the words '
      'are listed there as they are', (tester) async {
    final detail = await open(tester);
    await tapAndWait(tester, find.text('Brezel'));
    expect(find.byType(FocusPlate), findsOneWidget);
    expect(find.byIcon(Icons.bookmark_border_rounded), findsNothing);
    expect(find.byIcon(Icons.bookmark_rounded), findsNothing);
    await tester.tap(find.byIcon(Icons.close_rounded).last);
    await tester.pump();
    await frames(tester, 700);
    // On Fertig too.
    final last = detail.steps.length - 1;
    await toStep(tester, last);
    await answer(tester, detail.steps[last]);
    await onFrom(tester, last);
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
