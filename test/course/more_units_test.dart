// More units than a level's core (2026-12-28): the first four are what the
// level is made of, those after them are extra ("Mehr Themen"). The Stufen-Check
// opens after the core and never waits for the rest; it asks from a further unit
// once that one is finished; and it comes before them, in Heute and on the
// Themen page.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/course_desk.dart';
import 'package:german_tutor_mobile/course/level_check.dart';
import 'package:german_tutor_mobile/course/personal_order.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/path.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_api.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/course/level_check_card.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';

import '../grammar/fake_grammar.dart';
import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'course_harness.dart';
import 'fake_course_state.dart';
import 'fake_sound.dart';
import 'fake_today.dart';

/// The level's own four units, and four more after them (A0's, moved up), so
/// that these tests don't hang on what the content has.
final core = unitsOf('A1').take(4).toList();
final extra = unitsOf('A0').take(4).toList();

class _EightUnits extends FakeTopics {
  _EightUnits({super.help, this.missing = const {}});

  /// Units whose steps the phone can't get.
  final Set<String> missing;

  @override
  Future<TopicDetail> topic(String id) => missing.contains(id)
      ? Future.error(const ApiException(ApiFailure.offline))
      : super.topic(id);

  static Topic _moved(Topic t) => Topic(
    id: t.id,
    level: TopicLevel.a1,
    titleDe: t.titleDe,
    titleEn: t.titleEn,
    blurbDe: t.blurbDe,
    blurbEn: t.blurbEn,
    drawing: t.drawing,
    minutes: t.minutes,
    stepCount: t.stepCount,
    questions: t.questions,
    progress: t.progress,
    course: TopicCourse(
      unit: LevelCheck.coreUnits + t.course!.unit,
      mission: t.course!.mission,
    ),
    stations: t.stations,
    reported: t.reported,
  );

  @override
  Future<TopicList> topics() async {
    final read = await super.topics();
    return TopicList(
      help: read.help,
      topics: [
        // (Not in the course's order, as a backend may send them.)
        for (final t in read.topics)
          if (extra.contains(t.id)) _moved(t),
        for (final t in read.topics)
          if (core.contains(t.id)) t,
      ],
    );
  }
}

/// Everything a unit has: finished, whatever the phone's recordings add.
const everything = {
  Station.words,
  Station.listen,
  Station.dialogue,
  Station.exercises,
  Station.grammar,
  Station.probe,
};

Map<String, Set<Station>> done(Iterable<String> ids) => {
  for (final id in ids) id: {...everything},
};

void main() {
  final key = LevelCheck.keyOf(CefrLevel.a1);

  Future<CourseDesk> desk({
    Map<String, Set<Station>> stations = const {},
    Map<String, KeptCard> cards = const {},
    CefrLevel? placed,
    Set<String> missing = const {},
  }) async {
    final source = _EightUnits(missing: missing);
    source.stations.addAll(stations);
    final store = TopicStore(source, ownerId: 'mia')..setCourse(true);
    addTearDown(store.dispose);
    await store.load();
    return CourseDesk(
      topics: store,
      state: FakeCourseState(cards: cards),
      learner: CourseLearner(level: CefrLevel.a1, placement: placed),
      level: CefrLevel.a1,
      now: testNow,
    );
  }

  KeptCard check({required bool passed, int daysAgo = 0}) =>
      KeptCard({'passed': passed}, testNow.subtract(Duration(days: daysAgo)));

  /// What Heute says of the course, in its order: a unit's next station by the
  /// unit's id, the check, the next level. (A Sprechzeit and new cards to review
  /// may come after them.)
  List<String> saysOf(CourseDesk desk) => [
    for (final item in desk.today.plan.items)
      ...switch (item) {
        TodayStation(:final topic) => [topic.id],
        TodayLevelCheck(:final passed) => [passed ? 'next level' : 'check'],
        _ => const [],
      },
  ];

  setUp(() {
    GrammarSet.current = fixtureStages();
    GrammarPath.current = fixturePath();
    UnitClips.current = FakeUnitClips();
  });
  tearDown(() {
    GrammarSet.current = GrammarSet.none;
    GrammarPath.current = GrammarPath.none;
    UnitClips.current = UnitClips.none;
  });

  test('the core is the first four units, by their number', () async {
    final units = (await desk()).units;
    expect([for (final u in units) u.id], [...core, ...extra]);
    expect(LevelCheck.coreUnits, 4);
    expect([
      for (final u in units)
        if (LevelCheck.isCore(u)) u.id,
    ], core);
  });

  group('Heute and the check\'s standing', () {
    test('not begun: the first unit, no check, none of the further '
        'units', () async {
      final fresh = await desk();
      expect(fresh.check, CheckStanding.closed);
      expect(saysOf(fresh), [core.first]);
    });

    test('a further unit done and the core open: the core goes on, the check '
        'stays closed', () async {
      final d = await desk(stations: done([...core.take(3), ...extra]));
      expect(d.check, CheckStanding.closed);
      expect(saysOf(d), [core.last]);
    });

    test('the four done: the check is open, before the fifth unit', () async {
      final d = await desk(stations: done(core));
      expect(d.check, CheckStanding.open);
      expect(saysOf(d), ['check', extra.first]);
      expect(d.today.plan.suggestion, isA<TodayLevelCheck>());
    });

    test(
      'five done: still open, before the sixth; so with all eight',
      () async {
        final five = await desk(stations: done([...core, extra.first]));
        expect(five.check, CheckStanding.open);
        expect(saysOf(five), ['check', extra[1]]);
        final all = await desk(stations: done([...core, ...extra]));
        expect(all.check, CheckStanding.open);
        expect(saysOf(all), ['check']);
      },
    );

    test('passed: the next level, then the further units', () async {
      final d = await desk(
        stations: done(core),
        cards: {key: check(passed: true, daysAgo: 2)},
      );
      expect(d.check, CheckStanding.passed);
      expect(saysOf(d), ['next level', extra.first]);
    });

    test('tried: today the further units, the check another day', () async {
      final today = await desk(
        stations: done(core),
        cards: {key: check(passed: false)},
      );
      expect(today.check, CheckStanding.tried);
      expect(saysOf(today), [extra.first]);
      final later = await desk(
        stations: done(core),
        cards: {key: check(passed: false, daysAgo: 1)},
      );
      expect(saysOf(later), ['check', extra.first]);
    });

    test('placed above the level: open after three of the four, and the fourth '
        'still first', () async {
      final d = await desk(stations: done(core.take(3)), placed: CefrLevel.a2);
      expect(d.check, CheckStanding.open);
      expect(saysOf(d), [core.last, 'check']);
      // Three units that aren't all of the core don't do.
      final mixed = await desk(
        stations: done([...core.take(2), extra.first]),
        placed: CefrLevel.a2,
      );
      expect(mixed.check, CheckStanding.closed);
    });
  });

  group('what the check asks', () {
    Set<String> unitsIn(List<CheckItem> items) => {
      for (final item in items) item.topicId,
    };

    test('with the core done: from the four alone', () async {
      final d = await desk(stations: done(core));
      for (var seed = 0; seed < 10; seed++) {
        expect(unitsIn(d.checkItems(math.Random(seed))), core.toSet());
      }
    });

    test(
      'and from each further unit that is finished, only from those',
      () async {
        for (var many = 1; many <= extra.length; many++) {
          final d = await desk(stations: done([...core, ...extra.take(many)]));
          for (var seed = 0; seed < 10; seed++) {
            final items = d.checkItems(math.Random(seed));
            final besides = items.where((i) => i.area != CheckArea.grammar);
            expect(unitsIn(besides.toList()), {
              ...core,
              ...extra.take(many),
            }, reason: '$many more, seed $seed');
            // No longer for it: the rules, and as many others as ever.
            expect(besides, hasLength(LevelCheck.rest));
          }
        }
      },
    );

    test('begun isn\'t finished: nothing is asked of it', () async {
      final d = await desk(
        stations: {
          ...done(core),
          extra.first: {Station.words, Station.dialogue},
        },
      );
      expect(unitsIn(d.checkItems(math.Random(1))), core.toSet());
    });

    test('without the recordings every unit still has its place', () async {
      UnitClips.current = UnitClips.none;
      final d = await desk(stations: done([...core, ...extra]));
      final besides = d
          .checkItems(math.Random(1))
          .where((i) => i.area != CheckArea.grammar);
      expect(unitsIn(besides.toList()), {...core, ...extra});
    });

    test('a core rule taught in a further unit is asked once that unit is '
        'finished', () async {
      final path = fixturePath();
      final rule = path.coreOf(TopicLevel.a1).first;
      GrammarPath.current = GrammarPath(
        version: 'moved',
        steps: [
          for (final step in path.steps)
            if (step.pattern == rule.pattern)
              PathStep(
                pattern: step.pattern,
                level: step.level,
                unit: extra.last,
                station: true,
                needs: step.needs,
                core: true,
              )
            else
              step,
        ],
        exercises: path.exercises,
      );
      Set<String?> asked(CourseDesk d) => {
        for (final item in d.checkItems(math.Random(1)))
          if (item.core) item.rule,
      };
      final all = {for (final s in path.coreOf(TopicLevel.a1)) s.pattern};
      expect(
        asked(await desk(stations: done(core))),
        all.difference({rule.pattern}),
      );
      expect(asked(await desk(stations: done([...core, ...extra]))), all);
    });

    test('it waits only for the steps of the units it asks', () async {
      Future<List<CheckItem>> items(Set<String> missing) async => (await desk(
        stations: done(core),
        missing: missing,
      )).checkItems(math.Random(1));
      expect(await items({core.last}), isEmpty);
      expect(await items({...extra}), isNotEmpty);
    });
  });

  test('the tutor is proud of the core, and once more of all eight', () async {
    Future<MenuMoment?> from(
      Iterable<String> was,
      Iterable<String> now,
    ) async =>
        (await desk(stations: done(now)))
            .momentSince((await desk(stations: done(was))).doneNow);
    expect(await from(core.take(3), core), MenuMoment.proud);
    expect(await from(core, [...core, extra.first]), MenuMoment.encouraging);
    expect(
      await from([...core, ...extra.take(3)], [...core, ...extra]),
      MenuMoment.proud,
    );
    // The last further unit while the core is open: a unit like any other.
    expect(
      await from(
        [...core.take(3), ...extra.take(3)],
        [...core.take(3), ...extra],
      ),
      MenuMoment.encouraging,
    );
    expect(await from([...core, ...extra], [...core, ...extra]), isNull);
  });

  group('the Themen page', () {
    Future<void> open(
      WidgetTester tester, {
      Iterable<String> finished = const [],
      bool? passed,
      bool course = true,
      bool help = true,
      double textScale = 1,
      Size size = const Size(390, 844),
      ThemeData? theme,
    }) async {
      final source = _EightUnits(help: help)..stations.addAll(done(finished));
      final store = TopicStore(source, ownerId: 'mia');
      addTearDown(store.dispose);
      await show(
        tester,
        TopicsScreen(
          store: store,
          onClose: () {},
          level: CefrLevel.a1,
          course: course,
          random: math.Random(1),
          below: passed == null
              ? null
              : (context) => LevelCheckCard(
                  level: CefrLevel.a1,
                  passed: passed,
                  help: help,
                  onTap: () {},
                ),
        ),
        size: size,
        textScale: textScale,
        theme: theme,
      );
      await frames(tester, 2000);
    }

    double topOf(WidgetTester tester, Finder finder) =>
        tester.getRect(finder).top;

    testWidgets('the four, then "Mehr Themen" with the rest, in their '
        'order', (tester) async {
      await open(tester);
      expect(find.byType(TopicCard), findsNWidgets(8));
      expect(find.text(TopicsScreen.more), findsOneWidget);
      expect(
        find.widgetWithText(HelpLine, TopicsScreen.moreEn),
        findsOneWidget,
      );
      final heading = topOf(tester, find.text(TopicsScreen.more));
      for (final id in core) {
        expect(tester.getRect(unitCard(id)).bottom, lessThan(heading));
      }
      for (final id in extra) {
        expect(topOf(tester, unitCard(id)), greaterThan(heading));
      }
      expect(
        topOf(tester, unitCard(extra[2])),
        greaterThan(topOf(tester, unitCard(extra[0]))),
      );
      expect(upNextOn(tester), [core.first]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the check\'s card stands between them, and none of the rest '
        'says "Als Nächstes"', (tester) async {
      await open(tester, finished: core, passed: false);
      final card = tester.getRect(find.byType(LevelCheckCard));
      for (final id in core) {
        expect(tester.getRect(unitCard(id)).bottom, lessThan(card.top));
      }
      expect(
        topOf(tester, find.text(TopicsScreen.more)),
        greaterThan(card.bottom),
      );
      expect(upNextOn(tester), isEmpty);
      expect(find.text(LevelCheckCard.line), findsOneWidget);
    });

    testWidgets('A2 has no English under it', (tester) async {
      await open(tester, help: false);
      expect(find.text(TopicsScreen.more), findsOneWidget);
      expect(find.text(TopicsScreen.moreEn), findsNothing);
    });

    testWidgets('outside the course: one list, no heading', (tester) async {
      await open(tester, course: false);
      expect(find.byType(TopicCard), findsNWidgets(8));
      expect(find.text(TopicsScreen.more), findsNothing);
    });

    for (final (name, size, scale, theme) in [
      ('a small phone', const Size(320, 568), 1.0, AppTheme.light),
      (
        'a small phone, large text, dark',
        const Size(320, 568),
        1.6,
        AppTheme.dark,
      ),
      ('a large phone', const Size(440, 956), 1.0, AppTheme.dark),
      ('a large phone, large text', const Size(440, 956), 1.6, AppTheme.light),
    ]) {
      testWidgets('every card can be reached on $name', (tester) async {
        await open(
          tester,
          finished: core,
          passed: false,
          size: size,
          textScale: scale,
          theme: theme,
        );
        for (final id in [...core, ...extra]) {
          await tester.ensureVisible(unitCard(id));
          await tester.pump();
          final rect = tester.getRect(unitCard(id));
          expect(rect.left, greaterThanOrEqualTo(0), reason: id);
          expect(rect.right, lessThanOrEqualTo(size.width), reason: id);
        }
        expect(tester.takeException(), isNull);
        // The last one opens like the first.
        await openUnit(tester, extra.last);
        expect(training(tester).detail.topic.id, extra.last);
      });
    }
  });
}
