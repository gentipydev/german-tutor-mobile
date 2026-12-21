// Grammar's turn in Heute (2026-12-21) is a round on a grammar card. A rule
// answered in the review, or a round left half way, is no round: it takes
// nothing from the turn. Four weeks as a learner lives them, on the rules
// Heute, the review and the kept cards work with.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/course_desk.dart';
import 'package:german_tutor_mobile/course/personal_order.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/path.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';

import '../grammar/fake_grammar.dart';
import '../grammar/own_practice.dart';
import '../topics/fake_topics.dart';
import 'fake_course_state.dart';

void main() {
  const first = 'conjugation.sein_haben', slips = 'case.accusative';
  late DateTime now;
  late FakeCourseState state;
  late TopicStore store;

  setUp(() async {
    now = DateTime(2026, 12, 21, 18);
    state = FakeCourseState(now: () => now);
    GrammarSet.current = practising({
      for (final card in fixtureStages().cards) card.key: accusativePractice(),
    });
    GrammarPath.current = fixturePath();
    store = TopicStore(FakeTopics(), ownerId: 'mia')..setCourse(true);
    await store.load();
  });
  tearDown(() {
    GrammarSet.current = GrammarSet.none;
    GrammarPath.current = GrammarPath.none;
    store.dispose();
  });

  CourseDesk desk() => CourseDesk(
    topics: store,
    state: state,
    learner: const CourseLearner(),
    level: CefrLevel.a1,
    now: now,
  );
  TodayItem? suggested() =>
      desk().today.plan.items.where((item) => item is! TodayReview).firstOrNull;
  Future<void> practise({int days = 0, int seconds = 300}) => state.addPractice(
    TodayProgress.dayOf(now.subtract(Duration(days: days))),
    seconds: seconds,
  );
  List<RuleCard> reviewed() => [
    for (final turn in desk().review.turns)
      if (turn.item case final RuleCard card) card,
  ];
  void recall(RuleCard card, Recall how) => state.recalled(
    card.pattern,
    card.askedWith(ReviewKind.choose, 1).item.mark,
    how,
  );
  void round(String rule) {
    for (final item in accusativePractice().take(6)) {
      state.answered(rule, item.mark, right: true);
    }
    state.practisedNow(rule, how: Recall.knew);
  }

  test(
    'a rule in the review leaves grammar its turn; a round ends it',
    () async {
      round(first);
      now = now.add(const Duration(days: 4));
      await practise();
      expect(suggested(), isA<TodayGrammar>());
      recall(reviewed().single, Recall.knew);
      expect(suggested(), isA<TodayGrammar>());
      round('gender.noun');
      expect(suggested(), isNot(isA<TodayGrammar>()));
    },
  );

  test('a round left half way is no round', () async {
    round(first);
    now = now.add(const Duration(days: 4));
    await practise();
    state.answered(first, accusativePractice().first.mark, right: true);
    expect(suggested(), isA<TodayGrammar>());
  });

  test('a rule that slipped in a conversation stays the suggestion when it is '
      'missed in the review, too', () async {
    round(slips);
    now = now.add(const Duration(days: 6));
    state = FakeCourseState(
      now: () => now,
      cards: state.cards,
      patterns: [
        PracticePattern(
          key: slips,
          labelDe: 'Akkusativ',
          status: PatternStatus.active,
          occurrences: 3,
          lastSeenAt: now.subtract(const Duration(hours: 2)),
        ),
      ],
    );
    await practise();
    String? rule() => switch (suggested()) {
      TodayGrammar(:final card) => card.key,
      _ => null,
    };
    expect(rule(), slips);
    recall(reviewed().single, Recall.notYet);
    now = now.add(const Duration(minutes: 3));
    expect(rule(), slips);
    round(slips);
    expect(rule(), isNot(slips));
  });

  test('four weeks of the review, a unit and what Heute says: a rule on every '
      'day until all of them are learnt', () async {
    final rules = GrammarSet.current.cards
        .where((card) => card.level.index <= TopicLevel.a1.index)
        .length;
    expect(rules, inInclusiveRange(20, 27));
    var turns = 0;
    for (var day = 0; day < 28; day++) {
      now = DateTime(2026, 12, 21 + day, 18);
      for (final card in reviewed()) {
        recall(card, Recall.knew);
      }
      await practise();
      if (suggested() case TodayGrammar(:final card)) {
        turns++;
        round(card.key);
      }
      expect(turns, math.min(day + 1, rules), reason: 'day $day');
    }
  });

  test('a card of an older app is a round of the day it was written, and stays '
      'that when the review writes into it', () {
    final written = now.subtract(const Duration(days: 9));
    state.cards['g:$first'] = KeptCard(const {'n': 2, 'r': 'abcdef'}, written);
    expect(state.practisedAt(first), written);
    state.recalled(first, 'fedcba', Recall.knew);
    expect(state.cards['g:$first']!.at, now);
    expect(state.practisedAt(first)!.isAtSameMomentAs(written), isTrue);
    // (What the card says of it is small, and an older app passes over it.)
    expect(PracticeMarks.fromState(state.cards['g:$first']!.state).times, 2);
  });
}
