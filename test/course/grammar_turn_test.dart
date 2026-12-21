// Grammar's turn in Heute (2026-12-21). Units and the level's check always
// have something next, so a grammar card behind them was never the one thing
// the card suggests. Now it has one turn on every day of practice.
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import '../grammar/fake_grammar.dart';
import '../review/review_engine_test.dart' show pattern;
import '../topics/fake_topics.dart';
import 'course_harness.dart';
import 'fake_today.dart';

List<Topic> units(String level, [Map<String, Set<Station>> done = const {}]) =>
    TopicList.fromJson(listJson(stations: done))
        .at(TopicLevel.fromWire(level)!);

/// The day [back] days before the tests' own.
String day([int back = 0]) =>
    TodayProgress.dayOf(testNow.subtract(Duration(days: back)));

Map<String, PracticeDay> practised(Map<int, int> seconds) => {
  for (final MapEntry(:key, :value) in seconds.entries)
    day(key): PracticeDay(seconds: value),
};

/// A round of [pattern]'s card, done [back] days ago.
Map<String, KeptCard> rounds(Map<String, int> back) => {
  for (final MapEntry(:key, :value) in back.entries)
    'g:$key': KeptCard(const {'n': 1}, testNow.subtract(Duration(days: value))),
};

void main() {
  final grammar = fixtureStages();

  TodayPlan plan({
    String level = 'A1',
    List<Topic>? of,
    Map<String, PracticeDay> days = const {},
    Map<String, KeptCard> cards = const {},
    ReviewPlan review = ReviewPlan.empty,
    bool cameUp = false,
  }) => planOver(
    of ?? units(level),
    level: CefrLevel.fromWire(level),
    grammar: grammar,
    days: days,
    cards: cards,
    review: review,
    patterns: [
      if (cameUp) pattern('case.accusative', 'Akkusativ', [('ein', 'einen')]),
    ],
  );

  String? suggested(TodayPlan plan) => switch (plan.suggestion) {
    TodayGrammar(:final card) => card.key,
    _ => null,
  };

  test('a new learner begins with their first unit', () {
    expect(plan().suggestion, isA<TodayStation>());
    expect(plan(level: 'A0').suggestion, isA<TodayStation>());
  });

  test('once something else was done today, it is grammar\'s turn', () {
    expect(plan(days: practised({0: 60})).suggestion, isA<TodayStation>());
    final due = plan(days: practised({0: 150}));
    expect(due.suggestion, isA<TodayGrammar>());
    // The unit is still there, right behind it.
    expect(due.items[1], isA<TodayStation>());
  });

  test('one turn a day: practised today, the units go on', () {
    final after = plan(
      days: practised({0: 600}),
      cards: rounds({'case.accusative': 0}),
    );
    expect(after.suggestion, isA<TodayStation>());
  });

  test('a day of practice without grammar: it comes first the next day', () {
    expect(plan(days: practised({1: 300})).suggestion, isA<TodayGrammar>());
    // (A minute is no day of practice.)
    expect(plan(days: practised({1: 30})).suggestion, isA<TodayStation>());
    // Grammar yesterday: the unit first today.
    expect(
      plan(
        days: practised({1: 300}),
        cards: rounds({'case.accusative': 1}),
      ).suggestion,
      isA<TodayStation>(),
    );
    // A day since then without it.
    expect(
      plan(
        days: practised({1: 300, 2: 300}),
        cards: rounds({'case.accusative': 2}),
      ).suggestion,
      isA<TodayGrammar>(),
    );
  });

  test('over two weeks of daily practice it is suggested every day', () {
    final days = <int, int>{};
    final cards = <String, KeptCard>{};
    final order = [
      for (final c in grammar.cards)
        if (c.level == TopicLevel.a1) c.key,
    ];
    final met = <String>[];
    for (var i = 0; i < 14; i++) {
      // The day so far: a few minutes in a unit.
      final now = testNow.add(Duration(days: i));
      days[-i] = 200;
      final due = planOver(
        units('A1'),
        level: CefrLevel.a1,
        grammar: grammar,
        cards: cards,
        days: practised(days),
        now: now,
      );
      final key = suggested(due);
      expect(key, isNotNull, reason: 'day $i');
      met.add(key!);
      cards['g:$key'] = KeptCard(const {'n': 1}, now);
    }
    // A new rule each time, in the cards' order.
    expect(met, order.take(14));
  });

  test('what came up in a conversation goes before the next new rule', () {
    final days = practised({0: 150});
    expect(suggested(plan(days: days, cameUp: true)), 'case.accusative');
    expect(suggested(plan(days: days)), isNot('case.accusative'));
  });

  test('what is due comes first, and the check waits a turn', () {
    final due = plan(
      days: practised({0: 150}),
      review: const ReviewPlan([], due: 4, fresh: 0),
    );
    expect(due.items.take(2), [isA<TodayReview>(), isA<TodayGrammar>()]);
    final done = units('A1', {
      for (final id in unitsOf('A1')) id: {...allThree, Station.sprechzeit},
    });
    final check = plan(of: done, days: practised({0: 150}));
    expect(check.suggestion, isA<TodayGrammar>());
    expect(check.items[1], isA<TodayLevelCheck>());
    // Without a turn, the check is first, as it was.
    expect(plan(of: done).suggestion, isA<TodayLevelCheck>());
  });

  test('a beginner gets a rule they can practise already', () {
    final key = suggested(plan(level: 'A0', days: practised({0: 150})));
    final card = grammar[key]!;
    expect(card.levelFor(TopicLevel.a0), TopicLevel.a0);
  });

  test('a rule begun and left is suggested again', () {
    final first = suggested(plan(days: practised({0: 150})))!;
    final left = {
      'g:$first': KeptCard(const {'n': 0, 'r': 'abcdef'}, testNow),
    };
    expect(suggested(plan(days: practised({0: 150}), cards: left)), first);
  });

  group('a rule that doesn\'t go well in practice', () {
    /// The rules' practice, each as its last answers.
    Map<String, KeptCard> lately(Map<String, String> answers) => {
      for (final MapEntry(:key, :value) in answers.entries)
        'rule:$key': KeptCard({
          'p': {
            'r': '1'.allMatches(value).length,
            'w': '0'.allMatches(value).length,
            'd': 1,
            'l': value,
          },
        }, testNow.subtract(const Duration(days: 1))),
    };
    final today = practised({0: 150});

    test('comes back before a new one: at A0, where the tutor hears nothing '
        'of it', () {
      expect(
        suggested(
          plan(level: 'A0', days: today, cards: lately({'gender.noun': '110'})),
        ),
        'gender.noun',
      );
    });

    test('and for a rule the tutor doesn\'t listen for', () {
      for (final rule in ['question.word', 'article.possessive']) {
        expect(
          suggested(plan(days: today, cards: lately({rule: '10100'}))),
          rule,
        );
      }
    });

    test('the one with the most slips first; one that goes well again isn\'t '
        'suggested', () {
      expect(
        suggested(
          plan(
            days: today,
            cards: lately({
              'gender.noun': '110',
              'plural.noun': '10010',
              'negation.nicht_kein': '0011111',
            }),
          ),
        ),
        'plural.noun',
      );
      final well = suggested(
        plan(days: today, cards: lately({'gender.noun': '00111111'})),
      );
      expect(well, isNot('gender.noun'));
    });

    test('after what came up in a conversation, and only at grammar\'s '
        'turn', () {
      expect(
        suggested(
          plan(
            days: today,
            cards: lately({'gender.noun': '000'}),
            cameUp: true,
          ),
        ),
        'case.accusative',
      );
      expect(
        plan(cards: lately({'gender.noun': '000'})).suggestion,
        isA<TodayStation>(),
      );
    });

    test('never a rule above their level', () {
      expect(
        suggested(
          plan(days: today, cards: lately({'adjective.ending': '0000'})),
        ),
        isNot('adjective.ending'),
      );
    });
  });

  test('above A2 nothing changed: no turn, only what came up', () {
    for (final level in [CefrLevel.b1, CefrLevel.b2, CefrLevel.c1]) {
      TodayPlan above({bool cameUp = false}) => planOver(
        units('A2'),
        level: level,
        grammar: grammar,
        days: practised({0: 900, 1: 900, 2: 900}),
        patterns: [
          if (cameUp)
            pattern('case.accusative', 'Akkusativ', [('ein', 'einen')]),
        ],
      );
      expect(above().items.whereType<TodayGrammar>(), isEmpty);
      expect(above(cameUp: true).suggestion, isA<TodayStation>());
      expect(above(cameUp: true).items.last, isA<TodayGrammar>());
    }
  });
}
