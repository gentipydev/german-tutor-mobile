// B1 as a course (2027): a unit after A2 on its whole way through the app, from
// what the backend sends to Themen, its page, Heute, the review and the
// Stufen-Check. B1 also has eight topics to discuss: they stay what they were, and
// nothing waits for them. Without the course a learner sees the app as it was.
// (The unit is made up: b1_course.dart. Who gets the course: course_gate_test.)
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/course_desk.dart';
import 'package:german_tutor_mobile/course/level_check.dart';
import 'package:german_tutor_mobile/course/personal_order.dart';
import 'package:german_tutor_mobile/course/sprechzeit.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/rule_memory.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart' show Recall;
import 'package:german_tutor_mobile/screens/level_check_screen.dart';
import 'package:german_tutor_mobile/screens/review_screen.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/topics/exercise_view.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';

import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'b1_course.dart';
import 'course_harness.dart';
import 'fake_course_state.dart';
import 'fake_sound.dart';
import 'fake_today.dart';

void main() {
  final talks = unitsOf('B1');
  final four = b1UnitIds();

  setUp(() {
    rememberB1();
    UnitClips.current = b1Clips(units: LevelCheck.coreUnits);
  });
  tearDown(() {
    forgetB1();
    UnitClips.current = UnitClips.none;
  });

  Future<TopicStore> storeOf(B1Topics source, {bool course = true}) async {
    final store = TopicStore(source, ownerId: 'mia')..setCourse(course);
    addTearDown(store.dispose);
    await store.load();
    return store;
  }

  Future<CourseDesk> desk({
    int units = LevelCheck.coreUnits,
    Map<String, Set<Station>> stations = const {},
    FakeCourseState? state,
    CefrLevel? placed,
  }) async => CourseDesk(
    topics: await storeOf(B1Topics(units: units)..stations.addAll(stations)),
    state: state ?? FakeCourseState(),
    learner: CourseLearner(level: CefrLevel.b1, placement: placed),
    level: CefrLevel.b1,
    now: testNow,
  );

  test('read as a unit, with every station a unit has', () {
    final detail = b1Detail();
    expect(detail.topic.level, TopicLevel.b1);
    expect((detail.topic.isUnit, detail.topic.needsCourse), (true, true));
    expect(detail.topic.stations, [
      Station.words,
      Station.listen,
      Station.dialogue,
      Station.exercises,
      Station.grammar,
    ]);
    // Five places to answer, and a conversation of five minutes at the end.
    expect(
      detail.dialogue!.lines.where((line) => line.asks),
      hasLength(inInclusiveRange(4, 5)),
    );
    expect(SprechzeitOffer.defaultMinutes(TopicLevel.b1), 5);
    // What there is to discuss is no unit, and was there without a course.
    for (final json in topicsAt('B1')) {
      final topic = TopicDetail.fromJson(json).topic;
      expect((topic.isUnit, topic.needsCourse), (false, false));
    }
  });

  group('the desk', () {
    test('its units are the trainings, in the course\'s order; nothing waits '
        'for what there is to discuss', () async {
      final d = await desk();
      expect([for (final unit in d.units) unit.id], four);
      expect(d.topics.list!.at(TopicLevel.b1), hasLength(4 + talks.length));
    });

    test('Heute: the unit station by station, then the next one', () async {
      Future<(String?, Station?)> next(Map<String, Set<Station>> done) async =>
          switch ((await desk(stations: done)).today.plan.next) {
            TodayStation(:final topic, :final station) => (topic.id, station),
            _ => (null, null),
          };
      expect(await next({}), (b1Unit, Station.words));
      expect(
        await next({
          b1Unit: {Station.words, Station.listen},
        }),
        (b1Unit, Station.dialogue),
      );
      expect(await next(b1Done([b1Unit])), (four[1], Station.words));
    });

    test('its first unit alone, done to the end: no check, no topic to discuss '
        'in its place', () async {
      final d = await desk(units: 1, stations: b1Done([b1Unit]));
      expect(d.check, CheckStanding.closed);
      expect(
        d.today.plan.items.where(
          (item) => item is TodayStation || item is TodayLevelCheck,
        ),
        isEmpty,
      );
    });

    test('its rule has its turn in Heute, once something else was done that '
        'day', () async {
      final d = await desk(
        state: FakeCourseState(
          days: {'2026-12-17': const PracticeDay(seconds: 300)},
        ),
      );
      final first = d.today.plan.next;
      expect(first, isA<TodayGrammar>());
      expect((first! as TodayGrammar).card.key, b1Rule);
    });

    test('its words and its rule come back in the review', () async {
      final state = FakeCourseState(now: () => testNow)
        ..practisedNow(b1Rule, how: Recall.knew);
      final d = await desk(
        stations: {
          b1Unit: {Station.words, Station.dialogue, Station.grammar},
        },
        state: state,
      );
      expect(d.review.turns.map((t) => t.item.topicId).toSet(), {b1Unit});
      expect(
        RuleMemory.fromState(
          state.cards[CourseStateRepository.ruleKey(b1Rule)]?.state,
        ).schedule,
        isNotNull,
      );
      final later = CourseDesk(
        topics: d.topics,
        state: state,
        learner: d.learner,
        level: d.level,
        now: testNow.add(const Duration(days: 30)),
      );
      expect(
        later.review.turns.map((t) => t.item).whereType<RuleCard>().single.key,
        contains(b1Rule),
      );
    });
  });

  group('the Stufen-Check', () {
    test('is there once all four units are, and done', () async {
      for (var there = 1; there < four.length; there++) {
        final d = await desk(
          units: there,
          stations: b1Done(four.take(there)),
          placed: CefrLevel.b2,
        );
        expect(d.check, CheckStanding.closed, reason: '$there of four units');
      }
      expect(
        (await desk(stations: b1Done(four.take(3)))).check,
        CheckStanding.closed,
      );
      final whole = await desk(stations: b1Done(four));
      expect(whole.check, CheckStanding.open);
      expect(whole.today.plan.items, contains(isA<TodayLevelCheck>()));
    });

    test('asks from the four units and their rules, nothing of what there is '
        'to discuss', () async {
      final d = await desk(stations: b1Done(four));
      for (var seed = 0; seed < 10; seed++) {
        final items = d.checkItems(math.Random(seed));
        expect({for (final item in items) item.topicId}, four.toSet());
        expect(
          [
            for (final item in items)
              if (item.core) item.rule,
          ],
          [b1Rule],
        );
        expect(items.every((item) => SingleStepView.shows(item.step)), isTrue);
      }
    });

    testWidgets('its page, from the start to what comes after B1', (
      tester,
    ) async {
      useSound(clips: b1Clips(units: 4));
      final d = await desk(stations: b1Done(four));
      final items = d.checkItems(math.Random(1));
      final log = <Object>[];
      await show(
        tester,
        LevelCheckScreen(
          level: CefrLevel.b1,
          items: items,
          titleOf: (id) => d.topics.topicOf(id)!.titleDe,
          help: false,
          grammar: GrammarSet.current,
          onResult: log.add,
          onNextLevel: log.add,
          onTopic: log.add,
          onClose: () {},
        ),
      );
      await frames(tester, 1200);
      expect(find.text('Stufen-Check B1'), findsOneWidget);
      await tester.tap(find.text(LevelCheckScreen.start));
      for (final item in items) {
        await frames(tester, 1400);
        await answer(tester, item.step);
        await frames(tester, 1800);
        final on = find.text('Weiter').hitTestable();
        if (on.evaluate().isNotEmpty) {
          await tester.tap(on.first);
          await tester.pump();
        }
      }
      await frames(tester, 4500);
      expect(log, [true]);
      await tester.tap(find.text('Weiter mit B2'));
      expect(log, [true, CefrLevel.b2]);
      await frames(tester, 600);
    });
  });

  group('Themen', () {
    Finder heading(String text) => find.text(text);

    testWidgets('as the course: its unit first, as a unit; then, under a '
        'heading of their own, the topics to discuss as they are', (
      tester,
    ) async {
      await openCourse(tester, source: B1Topics(), level: CefrLevel.b1);
      expect(
        {
          for (final card in tester.widgetList<TopicCard>(
            find.byType(TopicCard),
          ))
            card.topic.id,
        },
        {b1Unit, ...talks},
      );
      expect(upNextOn(tester), [b1Unit]);
      expect(marksOn(tester, b1Unit), isNotNull);
      for (final id in talks) {
        expect(marksOn(tester, id), isNull, reason: id);
        expect(spokenOf(tester, id), isNot(contains(TopicCard.upNextLabel)));
      }
      expect(heading(TopicsScreen.ownLevel(TopicLevel.b1)), findsOneWidget);
      expect(heading(TopicsScreen.more), findsNothing);
      expect(heading(TopicsScreen.talks), findsOneWidget);
      // (Two columns, the right one lower: each group under its heading.)
      final talksAt = tester.getTopLeft(heading(TopicsScreen.talks)).dy;
      expect(tester.getBottomLeft(unitCard(b1Unit)).dy, lessThan(talksAt));
      for (final id in talks) {
        expect(tester.getTopLeft(unitCard(id)).dy, greaterThan(talksAt));
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('a topic to discuss opens as it always did', (tester) async {
      await openCourse(tester, source: B1Topics(), level: CefrLevel.b1);
      await openUnit(tester, talks.first);
      expect(training(tester).course, isFalse);
      expect(training(tester).detail.topic.id, talks.first);
    });

    testWidgets('without the course: the page a B1 learner always had', (
      tester,
    ) async {
      Future<List<String>> shown(FakeTopics source) async {
        await openCourse(
          tester,
          source: source,
          level: CefrLevel.b1,
          course: false,
        );
        expect(find.byType(StationMarks), findsNothing);
        expect(heading(TopicsScreen.talks), findsNothing);
        expect(heading(TopicsScreen.subtitle), findsOneWidget);
        expect(upNextOn(tester), isEmpty);
        return shownOrder(tester);
      }

      // (The unit is on the phone: the learner had the course, and it was
      // switched off again.)
      final now = await shown(B1Topics());
      await tester.pumpWidget(const SizedBox());
      expect(now, await shown(FakeTopics()));
      expect(now.toSet(), talks.toSet());
    });

    testWidgets('the course on, its units not on the phone yet: what there is '
        'to discuss, with no heading over it', (tester) async {
      await openCourse(tester, source: FakeTopics(), level: CefrLevel.b1);
      expect(shownOrder(tester).toSet(), talks.toSet());
      expect(heading(TopicsScreen.talks), findsNothing);
      expect(find.byType(StationMarks), findsNothing);
      expect(upNextOn(tester), isEmpty);
    });

    for (final (name, theme, scale) in [
      ('light', AppTheme.light, 1.0),
      ('dark', AppTheme.dark, 1.0),
      ('large_text', AppTheme.light, 1.6),
    ]) {
      testWidgets('looks: $name', (tester) async {
        await openCourse(
          tester,
          source: B1Topics(units: 2)..stations.addAll(b1Done([b1Unit])),
          level: CefrLevel.b1,
          theme: theme,
          textScale: scale,
        );
        await frames(tester, 1500);
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(AmbientWash),
          matchesGoldenFile('goldens/b1_topics_$name.png'),
        );
      });
    }
  });

  group('its page', () {
    Future<CoursePage> open(WidgetTester tester, {required bool sound}) async {
      useSound(clips: sound ? b1Clips() : UnitClips.none);
      final source = B1Topics();
      final store = TopicStore(source, ownerId: 'mia');
      addTearDown(store.dispose);
      await show(
        tester,
        TopicsScreen(
          store: store,
          level: CefrLevel.b1,
          course: true,
          random: math.Random(1),
          onClose: () {},
          speaking: SpeakingBridge(
            tutorId: 'emma',
            tutorName: 'Emma',
            onSprechzeit: (_) {},
            onProbe: (_) {},
          ),
        ),
      );
      await frames(tester, 2000);
      await openUnit(tester, b1Unit);
      return CoursePage(source, store);
    }

    for (final sound in [true, false]) {
      testWidgets('from its card to Fertig, ${sound ? 'with' : 'without'} its '
          'recordings', (tester) async {
        final page = await open(tester, sound: sound);
        expect(training(tester).course, isTrue);
        final steps = training(tester).detail.steps;
        expect(steps.whereType<ListenStep>(), hasLength(sound ? 1 : 0));
        expect(
          steps.where((s) => s is HearPickStep || s is HearBuildStep),
          hasLength(sound ? 3 : 0),
        );
        for (final (i, step) in steps.indexed) {
          expect(pageOf(tester), i, reason: 'step $i (${step.runtimeType})');
          if (step is ListenStep) await frames(tester, 90000);
          await answer(tester, step);
          await onFrom(tester, i);
        }
        expect(onFertig(tester), isTrue);
        final fertig = tester.widget<FinishView>(find.byType(FinishView));
        expect(fertig.correct, fertig.total);
        expect(page.source.stations[b1Unit], {
          Station.words,
          if (sound) Station.listen,
          Station.dialogue,
          Station.exercises,
          Station.grammar,
        });
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a wrong answer is told why, as in every unit', (tester) async {
      await open(tester, sound: false);
      final steps = training(tester).detail.steps;
      final at = steps.indexWhere((s) => s is GapStep);
      await toStep(tester, at);
      await answer(tester, steps[at], wrong: true);
      await frames(tester, 900);
      expect(
        tester
            .widgetList<ExerciseStepView>(find.byType(ExerciseStepView))
            .every((view) => view.explains),
        isTrue,
      );
      // It stays until the learner goes on.
      expect(pageOf(tester), at);
      expect(find.byType(ExercisePage), findsWidgets);
    });
  });

  testWidgets('the review\'s page: a word of the unit, and its rule', (
    tester,
  ) async {
    useSound(clips: b1Clips());
    final state = FakeCourseState(
      now: () => testNow.subtract(const Duration(days: 20)),
    )..practisedNow(b1Rule, how: Recall.knew);
    final d = await desk(
      stations: {
        b1Unit: {Station.words, Station.grammar},
      },
      state: state,
    );
    final plan = d.review;
    expect(plan.turns.map((t) => t.item), contains(isA<RuleCard>()));
    expect(plan.turns.map((t) => t.item), contains(isA<UnitWordCard>()));
    await show(
      tester,
      ReviewScreen(
        plan: plan,
        cards: state.cards,
        help: false,
        level: CefrLevel.b1,
        grammar: GrammarSet.current,
        learner: state,
        clock: () => testNow,
        onAnswered: (_, _) {},
        onFinished: () {},
        onClose: () {},
      ),
    );
    await frames(tester, 1500);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await frames(tester, 300);
  });
}
