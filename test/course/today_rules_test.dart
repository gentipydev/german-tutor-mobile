// Heute's rules (the course, phase 4): what a new learner, a returning one,
// a day with nothing due, one without minutes, one offline get; the daily
// goal and the days in a row; the learner's own order, each rule shown by
// the difference it makes.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/level_check.dart';
import 'package:german_tutor_mobile/course/personal_order.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/learner/learner_patch.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/places/place.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';

import '../grammar/fake_grammar.dart';
import '../review/review_engine_test.dart' show pattern, unit;
import '../topics/fake_topics.dart';
import 'course_harness.dart';
import 'fake_today.dart';

const speaking = {...allThree, Station.sprechzeit};

List<Topic> units(String level, Map<String, Set<Station>> stations) =>
    TopicList.fromJson(listJson(stations: stations))
        .at(TopicLevel.fromWire(level)!);

/// [level]'s units, all finished ([but] their Sprechzeit, when false).
List<Topic> finished(String level, {bool spoken = false}) => units(level, {
  for (final id in unitsOf(level)) id: spoken ? speaking : allThree,
});

LiveAllowance left(int seconds) => LiveAllowance(
  limited: true,
  period: MinutesPeriod.week,
  totalSeconds: 600,
  leftSeconds: seconds,
  minCallSeconds: 45,
  missionSeconds: 240,
  freeSeconds: 900,
  startsAt: DateTime(2026, 12, 11),
  renewsAt: DateTime(2026, 12, 18),
  today: '2026-12-17',
  todaySeconds: 0,
);

ReviewPlan review({int due = 0, int fresh = 0}) =>
    ReviewPlan(const [], due: due, fresh: fresh);

List<Type> kinds(TodayPlan plan) => [for (final i in plan.items) i.runtimeType];

void main() {
  final grammar = fixtureGrammar();
  final accusative = [
    pattern('case.accusative', 'Akkusativ', [('ein', 'einen')]),
  ];

  group('Heute', () {
    test('a new learner: their first unit, and nothing else', () {
      final plan = planOver(units('A0', {}), level: CefrLevel.a0);
      expect(kinds(plan), [TodayStation]);
      expect(plan.line.de, 'Hallo! · Wörter');
    });

    test('a returning one: what is due first, then the next station, the '
        'Sprechzeit, the grammar card; three things at most', () {
      final plan = planOver(
        units('A1', {'baecker': allThree}),
        level: CefrLevel.a1,
        review: review(due: 5),
        allowance: left(400),
        patterns: accusative,
        grammar: grammar,
      );
      expect(kinds(plan), [TodayReview, TodayStation, TodaySprechzeit]);
      expect(plan.items[1].line.de, 'Im Supermarkt · Wörter');
      expect(plan.items[2].line.de, startsWith('Sprechzeit: Beim Bäcker'));
    });

    test('a day with nothing due: new cards come after everything else', () {
      final plan = planOver(
        units('A1', {
          'baecker': {Station.words},
        }),
        review: review(fresh: 6),
      );
      expect(kinds(plan), [TodayStation, TodayReview]);
    });

    test('without minutes, or offline: no Sprechzeit, the rest stays', () {
      TodayPlan plan({LiveAllowance? allowance, bool offline = false}) =>
          planOver(
            units('A1', {'baecker': allThree}),
            allowance: allowance,
            offline: offline,
          );
      expect(kinds(plan(allowance: left(400))), [
        TodayStation,
        TodaySprechzeit,
      ]);
      expect(kinds(plan(allowance: left(20))), [TodayStation]);
      expect(kinds(plan(allowance: left(400), offline: true)), [TodayStation]);
    });

    group('what a feature\'s own page suggests', () {
      TodayPlace offer(TodayTurn turn, {String place = 'walk'}) => TodayPlace(
        place,
        TodayOffer(line: (de: '$place · ${turn.name}', en: ''), turn: turn),
      );
      TodayPlan plan(List<TodayPlace> offers, {List<Topic>? of, int due = 0}) =>
          planOver(
            of ?? units('A1', {}),
            review: review(due: due),
            offers: offers,
          );

      test('first of all, even while the units aren\'t known yet', () {
        final today = offer(TodayTurn.first);
        expect(plan([today], due: 5).suggestion, today);
        expect(plan([today], due: 5).items[1], isA<TodayReview>());
        expect(plan([today], of: const []).suggestion, today);
        expect(plan([offer(TodayTurn.turn)], of: const []).items, isEmpty);
      });

      test('in turn: after the review, before the course goes on', () {
        final turn = offer(TodayTurn.turn);
        expect(plan([turn]).suggestion, turn);
        expect(kinds(plan([turn], due: 5)), [
          TodayReview,
          TodayPlace,
          TodayStation,
        ]);
      });

      test('last: only with nothing else there, before a unit once more', () {
        final last = offer(TodayTurn.last);
        expect(plan([last]).suggestion, isA<TodayStation>());
        final done = finished('A1', spoken: true);
        final checked = {
          LevelCheck.keyOf(CefrLevel.a1): KeptCard(const {
            'passed': false,
          }, DateTime(2026, 12, 17, 9)),
        };
        TodayPlan after(List<TodayPlace> offers) =>
            planOver(done, cards: checked, offers: offers);
        expect(after(const []).suggestion, isA<TodayAgain>());
        expect(after([last]).suggestion, last);
      });

      test('two of the same turn keep the menu\'s order', () {
        final a = offer(TodayTurn.first, place: 'a');
        final b = offer(TodayTurn.first, place: 'b');
        expect(plan([a, b]).items.take(2), [a, b]);
      });
    });

    test(
      'a grammar card while its pattern is fresh, until it is practised',
      () {
        TodayPlan plan({
          List<PracticePattern>? patterns,
          Map<String, KeptCard> cards = const {},
          DateTime? now,
        }) => planOver(
          units('A1', {}),
          patterns: patterns ?? accusative,
          grammar: grammar,
          cards: cards,
          now: now,
        );
        final seen = accusative.single.lastSeenAt;
        expect(kinds(plan(now: seen)), [TodayStation, TodayGrammar]);
        expect(plan(now: seen).items.last.line.de, 'Grammatik · Akkusativ');
        KeptCard mark(Duration after) =>
            KeptCard(const {'n': 1}, seen.add(after));
        // Practised since: gone; practised before it came up again: there.
        expect(
          kinds(
            plan(
              now: seen,
              cards: {'g:case.accusative': mark(const Duration(hours: 1))},
            ),
          ),
          [TodayStation],
        );
        expect(
          kinds(
            plan(
              now: seen,
              cards: {'g:case.accusative': mark(const Duration(hours: -1))},
            ),
          ),
          [TodayStation, TodayGrammar],
        );
        // Long ago, or without its card on the phone: not offered.
        expect(kinds(plan(now: seen.add(const Duration(days: 15)))), [
          TodayStation,
        ]);
        expect(
          kinds(
            plan(
              now: seen,
              patterns: [pattern('relative.pronoun', 'Relativpronomen', [])],
            ),
          ),
          [TodayStation],
        );
      },
    );

    test('every unit done: the check; passed, the next level; tried today, '
        'a unit once more until tomorrow', () {
      final done = finished('A1', spoken: true);
      TodayPlan plan(Map<String, KeptCard> cards, {DateTime? now}) =>
          planOver(done, level: CefrLevel.a1, cards: cards, now: now);
      expect(plan(const {}).line.de, 'Stufen-Check A1');
      final passed = KeptCard(const {'passed': true}, testNow);
      expect(plan({'check:a1': passed}).line.de, 'Weiter mit A2');
      final tried = KeptCard(const {'passed': false}, testNow);
      expect(kinds(plan({'check:a1': tried})), [TodayAgain]);
      expect(
        kinds(
          plan({'check:a1': tried}, now: testNow.add(const Duration(days: 1))),
        ),
        [TodayLevelCheck],
      );
    });

    test('its words never say du or Sie', () {
      final all = [
        TodayStation(topic: units('A1', {}).first, station: Station.listen),
        TodayReview(review(due: 1)),
        TodayGrammar(grammar.cards.first),
        const TodayLevelCheck(CefrLevel.a1, passed: false),
        const TodayLevelCheck(CefrLevel.a1, passed: true),
        TodayAgain(units('A1', {}).first),
      ];
      for (final item in all) {
        expect(
          item.line.de,
          isNot(matches(RegExp(r'\b(du|dein\w*|Sie|Ihr\w*)\b'))),
        );
        expect(item.line.en, isNotEmpty);
      }
    });
  });

  group('the goal and the days', () {
    TodayProgress at(
      Map<String, int> days, {
      int goal = 10,
      int live = 0,
      DateTime? now,
    }) => TodayProgress.of(
      days.map((k, v) => MapEntry(k, PracticeDay(seconds: v))),
      goalMinutes: goal,
      now: now ?? testNow,
      liveToday: live,
    );

    test('practice and live minutes fill the ring together', () {
      expect(at({}).share, 0);
      expect(at({'2026-12-17': 300}).share, 0.5);
      expect(at({'2026-12-17': 300}, live: 180).share, 0.8);
      expect(at({'2026-12-17': 900}).share, 1);
      expect(at({'2026-12-17': 300}, goal: 5).reached, isTrue);
    });

    test('days in a row: today counts once practised; before that, '
        'yesterday\'s run stands', () {
      final run = {'2026-12-14': 300, '2026-12-15': 80, '2026-12-16': 600};
      expect(at(run).streak, 3);
      expect(at({...run, '2026-12-17': 120}).streak, 4);
      expect(at({...run, '2026-12-17': 20}).streak, 3);
      expect(at({'2026-12-14': 300, '2026-12-16': 300}).streak, 1);
      expect(at({'2026-12-15': 300}).streak, 0);
      // Small and calm: from two on; a missed day is never mentioned.
      expect(at(run).streakLine!.de, '3 Tage in Folge');
      expect(at({'2026-12-16': 300}).streakLine, isNull);
      expect(at({'2026-12-01': 300}).streakLine, isNull);
    });

    test('a run over the change of a year and of the clocks', () {
      final days = {
        for (var i = 0; i < 400; i++)
          TodayProgress.dayOf(DateTime(2026, 12, 17 - i, 12)): 100,
      };
      expect(at(days).streak, 400);
    });
  });

  group('the learner\'s own order', () {
    PersonalOrder order(CourseLearner learner) =>
        PersonalOrder(learner, now: testNow);
    setUp(() => UnitClips.current = UnitClips.none);

    final items = reviewItems(
      units: [
        for (final id in unitsOf('A2')) unit(id, {Station.words}),
      ],
      patterns: accusative,
    );
    final cards = {
      for (final item in items)
        item.key: KeptCard(
          ReviewScheduler()
              .review(
                item.key,
                null,
                Recall.notYet,
                testNow.subtract(const Duration(days: 3)),
              )
              .toJson(),
          testNow,
        ),
    };
    ReviewItem first(CourseLearner learner) => ReviewPlan.of(
      items: items,
      cards: cards,
      order: order(learner),
      now: testNow,
    ).turns.first.item;

    test('review: the units a learner cares about come first', () {
      expect(first(const CourseLearner()).topicId, unitsOf('A2').first);
      expect(first(const CourseLearner(goals: {'travel'})).topicId, 'bahnhof');
      expect(
        first(const CourseLearner(interests: {'technology'})).topicId,
        'telefon',
      );
    });

    test('review: with an exam close, their own patterns first', () {
      CourseLearner exam(int days) =>
          CourseLearner(examDate: testNow.add(Duration(days: days)));
      expect(first(exam(30)), isA<MistakeCard>());
      expect(first(exam(200)), isNot(isA<MistakeCard>()));
      expect(first(exam(-5)), isNot(isA<MistakeCard>()));
    });

    test('an exam in six weeks, as onboarding saves it, is close', () {
      PersonalOrder saved(int days) => PersonalOrder(
        CourseLearner.fromMe(
          LearnerPatch.applyPatch(
            const {},
            LearnerProfile(
              cefrLevel: CefrLevel.a2,
              goals: const [LearningGoal.exam],
              learningStyles: const [],
              exam: TargetExam.dtz,
              examDate: testNow.add(Duration(days: days)),
            ).toPatch(),
          ),
        ),
        now: testNow,
      );
      expect(saved(42).examSoon, isTrue);
      expect(saved(70).examSoon, isFalse);
    });

    test('grammar: what came up last; with an exam close, what comes up '
        'most', () {
      final active = [
        (key: 'a.one', lastSeen: testNow, occurrences: 2),
        (
          key: 'b.two',
          lastSeen: testNow.subtract(const Duration(days: 4)),
          occurrences: 9,
        ),
      ];
      expect(order(const CourseLearner()).grammarFor(active), 'a.one');
      expect(
        order(CourseLearner(examDate: testNow.add(const Duration(days: 20))))
            .grammarFor(active),
        'b.two',
      );
    });

    test('after a level\'s four: the unit for their life', () {
      final done = finished('A2', spoken: true);
      expect(
        order(const CourseLearner(goals: {'travel'})).unitAfterLevel(done)!.id,
        'bahnhof',
      );
      expect(
        order(const CourseLearner(interests: {'health'}))
            .unitAfterLevel(done)!
            .id,
        'arzt',
      );
    });

    test('a placement above the level opens the check a unit earlier; below '
        'it, fewer new cards', () {
      final three = units('A1', {
        for (final id in unitsOf('A1').take(3)) id: allThree,
      });
      CheckStanding standing(CefrLevel? placed) => LevelCheck.standing(
        level: CefrLevel.a1,
        units: three,
        cards: const {},
        order: order(CourseLearner(level: CefrLevel.a1, placement: placed)),
      );
      expect(standing(null), CheckStanding.closed);
      expect(standing(CefrLevel.a2), CheckStanding.open);
      int fresh(CefrLevel? placed) =>
          order(CourseLearner(level: CefrLevel.a1, placement: placed))
              .newPerSession;
      expect(fresh(CefrLevel.a0), lessThan(fresh(null)));
    });

    test('who they are, read from the profile as it comes', () {
      final me = CourseLearner.fromMe({
        'level': 'A1',
        'goals': ['travel'],
        'exam': 'goethe',
        'target_date': '2027-01-20',
        'topics': ['health'],
        'daily_goal_minutes': 15,
        'preferences': {
          'placement': {'status': 'done', 'estimate': 'A2'},
        },
      });
      expect(me.goals, {'travel', 'exam'});
      expect((me.level, me.placement), (CefrLevel.a1, CefrLevel.a2));
      expect(me.goalMinutes, 15);
      expect(order(me).examSoon, isTrue);
      final none = CourseLearner.fromMe({
        'preferences': {
          'placement': {'status': 'declined', 'estimate': 'A2'},
        },
        'goals': null,
      });
      expect((none.placement, none.goalMinutes), (null, 10));
    });
  });

  group('the Stufen-Check\'s draw', () {
    for (final level in ['A0', 'A1', 'A2']) {
      test('$level: twelve mixed exercises, as many from each '
          'unit of the core', () {
        final all = [for (final id in coreOf(level)) unit(id, {})];
        for (var seed = 0; seed < 20; seed++) {
          final items = LevelCheck.draw(all, math.Random(seed));
          expect(items, hasLength(12));
          for (final id in coreOf(level)) {
            expect(items.where((i) => i.topicId == id), hasLength(3));
          }
          expect(items.every((i) => SingleStepView.shows(i.step)), isTrue);
          expect(
            items.map((i) => i.step.runtimeType).toSet().length,
            greaterThanOrEqualTo(3),
          );
        }
        expect(
          LevelCheck.draw(all, math.Random(1)).map((i) => i.topicId),
          isNot(LevelCheck.draw(all, math.Random(2)).map((i) => i.topicId)),
        );
      });
    }

    test('70 % passes', () {
      expect(LevelCheck.passes(9, 12), isTrue);
      expect(LevelCheck.passes(8, 12), isFalse);
      expect(LevelCheck.after(CefrLevel.a2), CefrLevel.b1);
      expect(LevelCheck.after(CefrLevel.c1), isNull);
    });
  });
}
