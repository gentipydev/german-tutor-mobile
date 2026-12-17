import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_run.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/dialogue_view.dart';
import 'package:german_tutor_mobile/widgets/topics/exercise_view.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/training_view.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';

import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'course_harness.dart';

/// A unit's go (2026-12-17): its stations reported as it goes on, for every
/// topic; and, as a unit of the course, kept between visits, taken up where
/// it was left, and sent only once every step is done.
///
/// The unit here is "Im Café" (A0): its words, a dialogue of two picks, and
/// three exercises (der/die/das, three pairs, a gap): five steps, seven
/// answers.
void main() {
  const cafe = 'cafe';

  /// The go the phone keeps for [id], read back; null: none.
  TopicRun? keptOf(TopicStore store, String id) => TopicRun.restore(
    store.runs.runOf(id),
    [for (final s in store.detailOf(id)!.steps) s.questions],
  );

  /// The dialogue's [n]th pick, the right reply (or the other one).
  Future<void> pick(
    WidgetTester tester,
    TopicDetail detail,
    int n, {
    bool wrong = false,
  }) async {
    final dialogue = detail.steps.whereType<DialogueStep>().single;
    final asks = dialogue.lines.where((l) => l.asks).toList();
    final reply = asks[n].choices![wrong ? 1 : 0].de;
    await until(tester, replyOf(reply));
    await tester.tap(replyOf(reply).hitTestable().first);
    await tester.pump();
    await frames(tester, wrong ? 1800 : 600);
  }

  group('stations, as the go goes on (any topic)', () {
    testWidgets('the words count once the learner has moved on from them, '
        'not while they look', (tester) async {
      final page = await openCourse(tester, course: false);
      await openUnit(tester, cafe);
      expect(find.byType(WordsStepView), findsOneWidget);
      await frames(tester, 3000);
      expect(page.source.stationsSent, isEmpty);
      expect(page.store.topicOf(cafe)!.done, isEmpty);

      await swipe(tester);
      expect(pageOf(tester), 1);
      expect(page.source.stationsSent, [(cafe, Station.words)]);
      expect(page.store.topicOf(cafe)!.done, {Station.words});
    });

    testWidgets('leaving the training from the words leaves them: reported '
        'then', (tester) async {
      final page = await openCourse(tester, course: false);
      await openUnit(tester, cafe);
      expect(page.source.stationsSent, isEmpty);
      await leave(tester);
      expect(find.byType(TrainingView), findsNothing);
      expect(page.source.stationsSent, [(cafe, Station.words)]);
      // The list is the same without the course: no marks to fill.
      expect(marksOn(tester, cafe), isNull);
    });

    testWidgets('a dot is a way on from the words too', (tester) async {
      final page = await openCourse(tester, course: false);
      await openUnit(tester, cafe);
      await toStep(tester, 3);
      expect(pageOf(tester), 3);
      expect(page.source.stationsSent, [(cafe, Station.words)]);
    });

    testWidgets('the dialogue counts once every pick is made, not before', (
      tester,
    ) async {
      final page = await openCourse(tester, course: false);
      final detail = page.store.detailOf(cafe)!;
      await openUnit(tester, cafe);
      await swipe(tester);
      await pick(tester, detail, 0);
      expect(page.source.stationsSent, [(cafe, Station.words)]);
      await pick(tester, detail, 1, wrong: true);
      // Answered is answered: right or not.
      expect(page.source.stationsSent, [
        (cafe, Station.words),
        (cafe, Station.dialogue),
      ]);
    });

    testWidgets('the exercises count once the last of them is answered; '
        'nothing is reported twice, back and forth or in a second go', (
      tester,
    ) async {
      final page = await openCourse(tester, course: false);
      final detail = page.store.detailOf(cafe)!;
      await openUnit(tester, cafe);
      await swipe(tester);
      await doStep(tester, detail, 1);
      await doStep(tester, detail, 2);
      await doStep(tester, detail, 3);
      expect(page.source.stationsSent, [
        (cafe, Station.words),
        (cafe, Station.dialogue),
      ]);
      expect(pageOf(tester), 4);
      await answer(tester, detail.steps[4]);
      expect(page.source.stationsSent, [
        (cafe, Station.words),
        (cafe, Station.dialogue),
        (cafe, Station.exercises),
      ]);
      await onFrom(tester, 4);
      expect(onFertig(tester), isTrue);
      expect(page.source.finished, [(cafe, 7, 7)]);

      // Back over every step and on again.
      for (var i = 0; i < 5; i++) {
        await swipe(tester, back: true);
      }
      expect(pageOf(tester), 0);
      for (var i = 0; i < 5; i++) {
        await swipe(tester);
      }
      // "Nochmal": a second go, through the words and the dialogue.
      await tester.tap(find.text('Nochmal'));
      await tester.pump();
      await frames(tester, 900);
      expect(pageOf(tester), 0);
      await swipe(tester);
      await doStep(tester, detail, 1);
      await leave(tester);
      expect(page.source.stationsSent, hasLength(3));
      expect(page.source.finished, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a step skipped leaves its station open, until it is done', (
      tester,
    ) async {
      final page = await openCourse(tester, course: false);
      final detail = page.store.detailOf(cafe)!;
      await openUnit(tester, cafe);
      // Over the dialogue and der/die/das, to the pairs and the gap.
      await toStep(tester, 3);
      await doStep(tester, detail, 3);
      await answer(tester, detail.steps[4]);
      await frames(tester, 400);
      expect(page.source.stationsSent, [(cafe, Station.words)]);
      expect(page.store.topicOf(cafe)!.next, Station.dialogue);

      // Back to der/die/das: the last of the exercises.
      await toStep(tester, 2);
      await answer(tester, detail.steps[2]);
      expect(page.source.stationsSent, [
        (cafe, Station.words),
        (cafe, Station.exercises),
      ]);
      // The dialogue is still to do.
      expect(page.store.topicOf(cafe)!.next, Station.dialogue);
      expect(page.store.topicOf(cafe)!.finished, isFalse);
    });

    testWidgets('a preparation (B1): Lesen, Ausdrücke, Übungen, Argumente, '
        'each as it is done; then its result', (tester) async {
      const id = 'homeoffice';
      final page = await openCourse(tester, level: CefrLevel.b1, course: false);
      final detail = page.store.detailOf(id)!;
      expect(detail.topic.stations, Station.ofPreparation);
      await openUnit(tester, id);
      final sent = page.source.stationsSent;

      // Lesen: both questions.
      expect(detail.steps[0], isA<ReadingStep>());
      await answer(tester, detail.steps[0]);
      expect(sent, [(id, Station.reading)]);
      await onFrom(tester, 0);

      // Ausdrücke ask nothing: done once moved on from.
      expect(detail.steps[1], isA<ExpressionsStep>());
      await frames(tester, 1200);
      expect(sent, [(id, Station.reading)]);
      await swipe(tester);
      expect(sent, [(id, Station.reading), (id, Station.expressions)]);

      // The four exercises.
      for (var i = 2; i < 6; i++) {
        expect(sent, hasLength(2), reason: 'before exercise $i');
        await doStep(tester, detail, i);
      }
      expect(sent.last, (id, Station.exercises));
      expect(sent, hasLength(3));

      // Argumente: three points, two statements.
      expect(detail.steps[6], isA<ArgueStep>());
      await answer(tester, detail.steps[6]);
      expect(sent, [
        (id, Station.reading),
        (id, Station.expressions),
        (id, Station.exercises),
        (id, Station.argue),
      ]);
      expect(page.store.topicOf(id)!.finished, isTrue);
      await onFrom(tester, 6);
      expect(onFertig(tester), isTrue);
      expect(page.source.finished, [(id, 11, 11)]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a station the learner had done before is not sent again', (
      tester,
    ) async {
      final source = FakeTopics()..stations[cafe] = {Station.words};
      final page = await openCourse(tester, source: source, course: false);
      await openUnit(tester, cafe);
      await swipe(tester);
      await swipe(tester, back: true);
      await leave(tester);
      expect(page.source.stationsSent, isEmpty);
    });
  });

  group('as a unit of the course', () {
    testWidgets('left midway, it opens again on the step it was left at, '
        'the steps before it done; the phone keeps the go', (tester) async {
      final page = await openCourse(tester);
      final detail = page.store.detailOf(cafe)!;
      await openUnit(tester, cafe);
      expect(training(tester).course, isTrue);
      expect(pageOf(tester), 0);
      await swipe(tester);
      await pick(tester, detail, 0);
      await pick(tester, detail, 1);
      await leave(tester);
      expect(find.byType(TrainingView), findsNothing);

      // On the list: two of three marks, and still the unit after "Hallo!".
      expect(filledOn(tester, cafe), 2);
      final kept = keptOf(page.store, cafe)!;
      expect(kept.open, [2, 3, 4]);
      expect((kept.answerOf(1, 0), kept.answerOf(1, 1)), (true, true));
      expect(page.source.finished, isEmpty);

      await openUnit(tester, cafe);
      expect(pageOf(tester), 2);
      expect(marks(tester), [
        StepMark.done,
        StepMark.done,
        StepMark.current,
        StepMark.waiting,
        StepMark.waiting,
      ]);
      expect(find.byType(ExerciseStepView).hitTestable(), findsOneWidget);
      expect(page.source.stationsSent, [
        (cafe, Station.words),
        (cafe, Station.dialogue),
      ]);
    });

    testWidgets('left in the middle of a step, it opens on that step, and '
        'what was answered there still stands', (tester) async {
      final page = await openCourse(tester);
      final detail = page.store.detailOf(cafe)!;
      await openUnit(tester, cafe);
      await swipe(tester);
      await pick(tester, detail, 0);
      await leave(tester);
      final kept = keptOf(page.store, cafe)!;
      expect((kept.answerOf(1, 0), kept.answerOf(1, 1)), (true, null));
      expect(kept.firstOpen, 1);
      // Half a dialogue is no station.
      expect(page.source.stationsSent, [(cafe, Station.words)]);

      await openUnit(tester, cafe);
      expect(pageOf(tester), 1);
      expect(marks(tester).first, StepMark.done);
      expect(find.byType(DialogueStepView).hitTestable(), findsOneWidget);
      // The talk starts over on the page; the first pick's answer is the
      // one from before, whatever is picked now.
      await pick(tester, detail, 0, wrong: true);
      await pick(tester, detail, 1);
      final now = keptOf(page.store, cafe)!;
      expect((now.answerOf(1, 0), now.answerOf(1, 1)), (true, true));
      expect(page.source.stationsSent.last, (cafe, Station.dialogue));
    });

    testWidgets('done over two visits: one result, with every answer of '
        'both, and the kept go is forgotten', (tester) async {
      final page = await openCourse(tester);
      final detail = page.store.detailOf(cafe)!;
      await openUnit(tester, cafe);
      await swipe(tester);
      await pick(tester, detail, 0, wrong: true);
      await pick(tester, detail, 1);
      await leave(tester);
      expect(page.source.finished, isEmpty);
      expect(page.store.runs.runOf(cafe), isNotNull);

      await openUnit(tester, cafe);
      expect(pageOf(tester), 2);
      await doStep(tester, detail, 2);
      await doStep(tester, detail, 3);
      expect(page.source.finished, isEmpty);
      await doStep(tester, detail, 4);
      expect(onFertig(tester), isTrue);
      // Seven answers, the first pick of the dialogue not right.
      expect(page.source.finished, [(cafe, 6, 7)]);
      expect(page.store.runs.runOf(cafe), isNull);
      expect(page.source.stationsSent, [
        (cafe, Station.words),
        (cafe, Station.dialogue),
        (cafe, Station.exercises),
      ]);

      // "Fertig": back on the list, finished; nothing more is sent.
      await tester.tap(find.text('Fertig').hitTestable().last);
      await tester.pump();
      await frames(tester, 1500);
      expect(find.byType(TrainingView), findsNothing);
      expect(page.source.finished, hasLength(1));
      expect(page.store.runs.runOf(cafe), isNull);
      expect(filledOn(tester, cafe), 3);
      expect(page.store.topicOf(cafe)!.finished, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('every step done, then left before Fertig came (the last '
        'answer waits for "Weiter"): the go is over, its result is sent, '
        'once', (tester) async {
      final page = await openCourse(tester);
      final detail = page.store.detailOf(cafe)!;
      await openUnit(tester, cafe);
      await swipe(tester);
      for (var i = 1; i < 4; i++) {
        await doStep(tester, detail, i);
      }
      // The gap, not right: the page waits for the learner.
      await answer(tester, detail.steps[4], wrong: true);
      await frames(tester, 2500);
      expect(pageOf(tester), 4);
      expect(onFertig(tester), isFalse);
      expect(page.source.finished, isEmpty);
      expect(page.source.stationsSent, hasLength(3));

      await leave(tester);
      expect(find.byType(TrainingView), findsNothing);
      // Nothing of it is lost: the phone has forgotten the go, so the
      // backend has its result.
      expect(page.store.runs.runOf(cafe), isNull);
      expect(page.source.finished, [(cafe, 6, 7)]);
      await frames(tester, 1500);
      expect(page.source.finished, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the same by system back, and by the app going to the '
        'background: sent once, and Fertig still says it was the first time', (
      tester,
    ) async {
      final page = await openCourse(tester);
      final detail = page.store.detailOf(cafe)!;
      await openUnit(tester, cafe);
      await swipe(tester);
      for (var i = 1; i < 4; i++) {
        await doStep(tester, detail, i);
      }
      await answer(tester, detail.steps[4], wrong: true);
      await frames(tester, 2500);
      expect(pageOf(tester), 4);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await frames(tester, 300);
      expect(page.source.finished, [(cafe, 6, 7)]);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await frames(tester, 300);

      // Back in the app, on to Fertig: nothing is sent again, and the go is
      // not measured against itself.
      await onFrom(tester, 4);
      expect(onFertig(tester), isTrue);
      expect(tester.widget<FinishView>(find.byType(FinishView)).before, isNull);
      await tester.binding.handlePopRoute();
      await frames(tester, 1500);
      expect(find.byType(TrainingView), findsNothing);
      expect(page.source.finished, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a topic without the course, left before Fertig: not sent, '
        'as before', (tester) async {
      final page = await openCourse(tester, course: false);
      final detail = page.store.detailOf(cafe)!;
      await openUnit(tester, cafe);
      await swipe(tester);
      for (var i = 1; i < 4; i++) {
        await doStep(tester, detail, i);
      }
      await answer(tester, detail.steps[4], wrong: true);
      await frames(tester, 2500);
      await leave(tester);
      await frames(tester, 1000);
      expect(page.source.finished, isEmpty);
      expect(page.source.stationsSent, hasLength(3));
    });

    testWidgets('Fertig reached with steps open, then left: nothing is sent '
        'for half a unit, and the go is kept', (tester) async {
      final page = await openCourse(tester);
      final detail = page.store.detailOf(cafe)!;
      await openUnit(tester, cafe);
      await toStep(tester, 4);
      await doStep(tester, detail, 4);
      expect(onFertig(tester), isTrue);
      expect(find.text(FinishView.skippedLine(3)), findsOneWidget);
      expect(page.source.finished, isEmpty);
      await leave(tester);
      await frames(tester, 1000);
      expect(page.source.finished, isEmpty);
      final kept = keptOf(page.store, cafe)!;
      expect(kept.open, [1, 2, 3]);
      expect(kept.answerOf(4, 0), isTrue);

      // The next visit takes it up at the first step still to do.
      await openUnit(tester, cafe);
      expect(pageOf(tester), 1);
      expect(marks(tester), [
        StepMark.done,
        StepMark.current,
        StepMark.waiting,
        StepMark.waiting,
        StepMark.done,
      ]);
    });

    testWidgets('the app going to the background on Fertig with steps open '
        'sends nothing for a unit either', (tester) async {
      final page = await openCourse(tester);
      await openUnit(tester, cafe);
      await toStep(tester, 4);
      await swipe(tester);
      expect(onFertig(tester), isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await frames(tester, 300);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await frames(tester, 300);
      expect(page.source.finished, isEmpty);
    });

    testWidgets('the same topic without the course: a go that reached Fertig '
        'is sent as it is left, steps open or not', (tester) async {
      final page = await openCourse(tester, course: false);
      final detail = page.store.detailOf(cafe)!;
      await openUnit(tester, cafe);
      expect(training(tester).course, isFalse);
      await toStep(tester, 4);
      await doStep(tester, detail, 4);
      expect(onFertig(tester), isTrue);
      expect(page.source.finished, isEmpty);
      await leave(tester);
      expect(page.source.finished, [(cafe, 1, 7)]);
      // And no go is kept: the next visit starts at the words.
      expect(page.store.runs.runOf(cafe), isNull);
      await openUnit(tester, cafe);
      expect(pageOf(tester), 0);
      await frames(tester, 1000);
      expect(page.source.finished, hasLength(1));
    });

    testWidgets('"Nochmal" forgets the kept go: a fresh one, from the words', (
      tester,
    ) async {
      final page = await openCourse(tester);
      final detail = page.store.detailOf(cafe)!;
      await openUnit(tester, cafe);
      await toStep(tester, 4);
      await doStep(tester, detail, 4);
      expect(onFertig(tester), isTrue);
      expect(keptOf(page.store, cafe)!.answered, 1);

      await tester.tap(find.text('Nochmal'));
      await tester.pump();
      await frames(tester, 900);
      expect(pageOf(tester), 0);
      expect(find.byType(WordsStepView).hitTestable(), findsOneWidget);
      final fresh = keptOf(page.store, cafe)!;
      expect(fresh.answered, 0);
      expect(fresh.open, [1, 2, 3, 4]);
      // Nothing of the old go shows: the gap's dot is open again.
      expect(marks(tester), [
        StepMark.current,
        StepMark.waiting,
        StepMark.waiting,
        StepMark.waiting,
        StepMark.waiting,
      ]);
      // Half a unit was never sent.
      expect(page.source.finished, isEmpty);

      // Leaving and coming back takes up the fresh go, not the old one.
      await leave(tester);
      await openUnit(tester, cafe);
      expect(pageOf(tester), 1);
      expect(keptOf(page.store, cafe)!.answered, 0);
    });

    testWidgets('a unit with a result from before the course, and no kept '
        'go, opens at Fertig (its Sprechzeit), its words a swipe back', (
      tester,
    ) async {
      final source = FakeTopics()
        ..progress[cafe] = progressJson(5, 5, total: 7);
      final page = await openCourse(tester, source: source);
      expect(page.store.topicOf(cafe)!.finished, isTrue);
      expect(page.store.runs.runOf(cafe), isNull);
      await openUnit(tester, cafe);
      expect(training(tester).course, isTrue);
      // Since phase 3 a finished unit whose Sprechzeit is still to do opens
      // at Fertig, where its Sprechzeit card is (the station's way from
      // the card); its words are a swipe back.
      expect(pageOf(tester), 5);
      expect(find.byType(FinishView).hitTestable(), findsOneWidget);
      await toStep(tester, 0);
      expect(find.byType(WordsStepView).hitTestable(), findsOneWidget);
      final kept = keptOf(page.store, cafe)!;
      expect(kept.answered, 0);
      expect(kept.open, [1, 2, 3, 4]);
      // Done before: its steps show as done.
      expect(marks(tester).skip(1), everyElement(StepMark.done));
      expect(page.source.finished, isEmpty);
    });

    testWidgets('a fresh go on a unit whose words and dialogue are done '
        'opens at its first exercise', (tester) async {
      final source = FakeTopics()
        ..stations[cafe] = {Station.words, Station.dialogue};
      final page = await openCourse(tester, source: source);
      final detail = page.store.detailOf(cafe)!;
      expect(page.store.runs.runOf(cafe), isNull);
      await openUnit(tester, cafe);
      expect(pageOf(tester), detail.firstStepOf(Station.exercises));
      expect(pageOf(tester), 2);
      expect(find.byType(ExerciseStepView).hitTestable(), findsOneWidget);
      expect(marks(tester), [
        StepMark.done,
        StepMark.done,
        StepMark.current,
        StepMark.waiting,
        StepMark.waiting,
      ]);
      // Any station is a swipe or a dot away: nothing is locked.
      await toStep(tester, 0);
      expect(find.byType(WordsStepView).hitTestable(), findsOneWidget);
      // Nothing done before is sent again.
      expect(page.source.stationsSent, isEmpty);
    });

    testWidgets('a kept go whose steps the topic no longer has is not taken '
        'up: a fresh one', (tester) async {
      final page = await openCourse(tester);
      await page.store.runs.keepRun(
        cafe,
        (TopicRun([0, 2, 1])
              ..show(0)
              ..answer(1, 0, right: true))
            .toJson(),
      );
      await openUnit(tester, cafe);
      expect(pageOf(tester), 0);
      expect(keptOf(page.store, cafe)!.answered, 0);
    });
  });

  group('the store is told after the frame, never within it', () {
    /// Every time the store notifies: whether the tree was being built or
    /// taken apart then.
    List<String> watch(WidgetTester tester, TopicStore store) {
      final within = <String>[];
      void heard() {
        final phase = SchedulerBinding.instance.schedulerPhase;
        if (phase == SchedulerPhase.persistentCallbacks ||
            tester.binding.buildOwner!.debugBuilding) {
          within.add('${phase.name} ${store.topicOf(cafe)?.reported}');
        }
      }

      store.addListener(heard);
      addTearDown(() {
        if (!store.isDisposed) store.removeListener(heard);
      });
      return within;
    }

    testWidgets('system back from the words: their station is reported as '
        'the training goes, without an error', (tester) async {
      final page = await openCourse(tester);
      final within = watch(tester, page.store);
      await openUnit(tester, cafe);
      await tester.binding.handlePopRoute();
      await frames(tester, 1200);
      expect(tester.takeException(), isNull);
      expect(find.byType(TrainingView), findsNothing);
      expect(page.source.stationsSent, [(cafe, Station.words)]);
      expect(filledOn(tester, cafe), 1);
      expect(page.store.runs.runOf(cafe), isNotNull);
      expect(within, isEmpty);
      expect(page.closed, isEmpty, reason: 'the page stays');
    });

    testWidgets('system back right after the dialogue\'s last pick', (
      tester,
    ) async {
      final page = await openCourse(tester);
      final detail = page.store.detailOf(cafe)!;
      final within = watch(tester, page.store);
      await openUnit(tester, cafe);
      await swipe(tester);
      await pick(tester, detail, 0);
      final dialogue = detail.steps.whereType<DialogueStep>().single;
      final last = dialogue.lines.where((l) => l.asks).last.choices!.first.de;
      await until(tester, replyOf(last));
      await tester.tap(replyOf(last).hitTestable().first);
      // No frame between the pick and back.
      await tester.binding.handlePopRoute();
      await frames(tester, 1500);
      expect(tester.takeException(), isNull);
      expect(find.byType(TrainingView), findsNothing);
      expect(page.source.stationsSent, [
        (cafe, Station.words),
        (cafe, Station.dialogue),
      ]);
      expect(filledOn(tester, cafe), 2);
      expect(within, isEmpty);
    });

    testWidgets('a non-course go that reached Fertig, closed by system back: '
        'its result goes after the page is gone, without an error', (
      tester,
    ) async {
      final page = await openCourse(tester, course: false);
      final within = watch(tester, page.store);
      await openUnit(tester, cafe);
      await toStep(tester, 4);
      await swipe(tester);
      expect(onFertig(tester), isTrue);
      await tester.binding.handlePopRoute();
      await frames(tester, 1500);
      expect(tester.takeException(), isNull);
      expect(page.source.finished, [(cafe, 0, 7)]);
      expect(within, isEmpty);
    });

    testWidgets('the training taken out of the tree in one frame (the page '
        'itself going): told after it, and nothing is thrown', (tester) async {
      final source = FakeTopics();
      final store = TopicStore(source, ownerId: 'mia');
      addTearDown(store.dispose);
      await store.load();
      final within = watch(tester, store);
      // A page that listens to the store, as the topics page does.
      var builds = 0;
      Widget pageWith(Widget child) => page(
        ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            builds++;
            return child;
          },
        ),
      );
      await show(
        tester,
        pageWith(
          TrainingView(
            detail: store.detailOf(cafe)!,
            store: store,
            course: true,
            random: math.Random(1),
            onClose: () {},
          ),
        ),
      );
      await frames(tester, 1200);
      expect(source.stationsSent, isEmpty);
      final before = builds;
      await show(tester, pageWith(const SizedBox()));
      await frames(tester, 200);
      expect(tester.takeException(), isNull);
      expect(source.stationsSent, [(cafe, Station.words)]);
      expect(store.runs.runOf(cafe), isNotNull);
      expect(builds, greaterThan(before), reason: 'the page heard of it');
      expect(within, isEmpty);
    });

    testWidgets('a store gone by then (a sign-out) is told nothing', (
      tester,
    ) async {
      final source = FakeTopics();
      final store = TopicStore(source, ownerId: 'mia');
      await store.load();
      await show(
        tester,
        page(
          TrainingView(
            detail: store.detailOf(cafe)!,
            store: store,
            course: true,
            firstStep: 5,
            random: math.Random(1),
            onClose: () {},
          ),
        ),
      );
      await frames(tester, 600);
      store.dispose();
      await show(tester, page(const SizedBox()));
      await frames(tester, 200);
      expect(tester.takeException(), isNull);
      expect(source.stationsSent, isEmpty);
      expect(source.finished, isEmpty);
    });
  });
}
