// The path through the rules of A0 to A2 (2026-12-21), as the backend serves
// it: the order they are learnt in, which comes next, where to begin when one
// goes wrong because of another, and which rule a unit's Grammatik shows.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/next_rule.dart';
import 'package:german_tutor_mobile/grammar/path.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/grammar_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import '../course/course_harness.dart';
import '../course/fake_today.dart';
import '../course/grammar_turn_test.dart' show practised, units;
import '../review/review_engine_test.dart' show pattern;
import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'fake_grammar.dart';

const a0 = TopicLevel.a0, a1 = TopicLevel.a1, a2 = TopicLevel.a2;

RulePractice lately(String answers) =>
    [for (final a in answers.split('')) a == '1'].fold(
      RulePractice.none,
      (p, right) => p.answered(right: right, today: '2026-12-17'),
    );

void main() {
  final cards = fixtureStages();
  final path = fixturePath();
  setUp(() => GrammarPath.current = path);
  tearDown(() {
    GrammarPath.current = GrammarPath.none;
    GrammarSet.current = GrammarSet.none;
  });

  NextRule rules(
    TopicLevel level, {
    Set<String> done = const {},
    Map<String, String> answers = const {},
  }) => NextRule(
    cards: cards,
    level: level,
    practised: done.contains,
    practice: (rule) => lately(answers[rule] ?? ''),
  );

  group('the path', () {
    test('has every card once, each after the rules it needs', () {
      expect(path.steps, hasLength(42));
      expect(
        {for (final s in path.steps) s.pattern},
        {for (final c in cards.cards) c.key},
      );
      for (final (i, step) in path.steps.indexed) {
        for (final need in step.needs) {
          expect(path.placeOf(need), lessThan(i), reason: step.pattern);
        }
      }
      expect(path['case.pronoun']!.unit, 'arzt');
      expect(path['case.pronoun']!.station, isTrue);
      expect(path['nothing.here'], isNull);
      expect(path.placeOf('nothing.here'), 42);
    });

    test('what can\'t be read is passed over', () {
      final some = GrammarPath.fromJson({
        'steps': [
          {'pattern': 'a.one', 'level': 'A0', 'after': 'hallo'},
          {'pattern': 'a.two', 'level': 'Z9', 'after': 'hallo'},
          {'pattern': 'a.three', 'level': 'A1'},
          'x',
          {
            'pattern': 'a.four',
            'level': 'A1',
            'unit': 'baecker',
            'needs': ['a.one', 3],
          },
        ],
      });
      expect(some.steps.map((s) => s.pattern), ['a.one', 'a.four']);
      expect(some['a.four']!.needs, ['a.one']);
      expect(some.grammarOf('baecker'), 'a.four');
    });
  });

  group('the next rule', () {
    test('a beginner starts with "ich, er, wir", then "sein und haben", then '
        'der, die, das', () {
      expect(rules(a0).next!.key, 'pronoun.subject');
      expect(
        rules(a0, done: {'pronoun.subject'}).next!.key,
        'conjugation.sein_haben',
      );
      expect(
        rules(
          a0,
          done: {'pronoun.subject', 'conjugation.sein_haben'},
        ).next!.key,
        'gender.noun',
      );
    });

    test('at A1 and A2 it is one of their own level, in the path\'s order', () {
      expect(rules(a1).next!.key, 'gender.noun');
      expect(rules(a2).next!.key, 'case.pronoun');
      expect(rules(a2).order.map((c) => c.key), [
        for (final s in path.steps)
          if (s.level == a2) s.pattern,
      ]);
    });

    test('followed to its end, every rule of the level comes, and none before one of its '
        'own level that it needs', () {
      for (final level in [a0, a1, a2]) {
        final done = <String>{};
        while (true) {
          final next = rules(level, done: done).next;
          if (next == null) break;
          for (final need in path[next.key]!.needs) {
            final before = cards[need]!;
            if (before.levelFor(level) == next.levelFor(level)) {
              expect(done, contains(need), reason: '${next.key} at $level');
            }
          }
          expect(done.add(next.key), isTrue);
        }
        expect(done, {
          for (final c in cards.cards)
            if (c.levelFor(level) == level) c.key,
        });
      }
    });

    test('without the path, the cards keep their own order', () {
      GrammarPath.current = GrammarPath.none;
      expect(rules(a1).next!.key, 'conjugation.ending');
      expect(
        rules(a1).order.map((c) => c.key).take(3),
        [
          for (final c in cards.cards)
            if (c.level == a1) c.key,
        ].take(3),
      );
    });
  });

  group('where to begin', () {
    test('a rule that goes wrong because of one it needs: that one first', () {
      // "mich oder mir?" needs the Akkusativ, which needs der, die, das.
      expect(
        rules(a2, answers: {'case.pronoun': '000'}).troubled!.key,
        'case.pronoun',
      );
      expect(
        rules(
          a2,
          answers: {'case.pronoun': '000', 'case.accusative': '0011'},
        ).troubled!.key,
        'case.accusative',
      );
      expect(
        rules(
          a2,
          answers: {
            'case.pronoun': '000',
            'case.accusative': '10',
            'gender.noun': '10',
          },
        ).troubled!.key,
        'gender.noun',
      );
    });

    test('one of a level before theirs still comes back when it goes '
        'wrong', () {
      expect(
        rules(a1, answers: {'question.word': '000'}).troubled!.key,
        'question.word',
      );
    });

    test('Heute asks it too, for what came up in a conversation', () {
      String? suggested(List<String> keys) => switch (planOver(
        units('A2'),
        level: CefrLevel.a2,
        grammar: cards,
        days: practised({0: 200}),
        patterns: [
          for (final k in keys) pattern(k, k, [('a', 'b')]),
        ],
      ).suggestion) {
        TodayGrammar(:final card) => card.key,
        _ => null,
      };
      expect(suggested(['case.dative_verb']), 'case.dative_verb');
      expect(suggested(['case.dative_verb', 'case.pronoun']), 'case.pronoun');
    });
  });

  group('a unit\'s Grammatik', () {
    test('is only for a learner with the course (A0 to A2)', () {
      GrammarSet.current = cards;
      final unit = TopicDetail.fromJson(detailJson('arzt'));
      expect(unit.steps.whereType<GrammarStep>(), hasLength(1));
      expect(unit.outsideCourse().steps.whereType<GrammarStep>(), isEmpty);
    });

    GrammarStep? grammarOf(String id) =>
        TopicDetail.fromJson(detailJson(id)).steps
            .whereType<GrammarStep>()
            .firstOrNull;

    setUp(() => GrammarSet.current = cards);

    test('is the path\'s rule: no A1 rule for the first time in an A2 '
        'unit', () {
      for (final (id, rule) in [
        ('arzt', 'case.pronoun'),
        ('bahnhof', 'word_order.verb_final'),
        ('wohnung', 'adjective.ending'),
        ('telefon', 'case.dative_verb'),
        ('baecker', 'case.accusative'),
        ('woher', 'conjugation.ending'),
      ]) {
        expect(grammarOf(id)!.pattern, rule, reason: id);
        expect(grammarOf(id)!.card, isNotNull);
      }
      // A unit without one stays without one.
      expect(grammarOf('hallo'), isNull);
    });

    test('is the one its topic names without the path, or while the path\'s '
        'card isn\'t on the phone', () {
      GrammarSet.current = GrammarSet('x', [
        for (final c in cards.cards)
          if (c.key != 'word_order.verb_final') c,
      ]);
      expect(grammarOf('bahnhof')!.pattern, 'conjugation.modal');
      GrammarSet.current = cards;
      GrammarPath.current = GrammarPath.none;
      expect(grammarOf('bahnhof')!.pattern, 'conjugation.modal');
      GrammarSet.current = GrammarSet.none;
      GrammarPath.current = path;
      expect(grammarOf('bahnhof'), isNull);
      expect(
        Topic.fromJson(detailJson('bahnhof')).stations,
        isNot(contains(Station.grammar)),
      );
    });
  });

  group('the Grammatik page', () {
    Future<void> open(
      WidgetTester tester, {
      CefrLevel level = CefrLevel.a1,
      Set<String> done = const {},
    }) async {
      await show(
        tester,
        Material(
          type: MaterialType.transparency,
          child: GrammarScreen(
            cards: cards,
            level: level,
            learner: FakeGrammarLearner(
              marks: {
                for (final key in done) key: const PracticeMarks(times: 1),
              },
            ),
            onClose: () {},
          ),
        ),
      );
      await frames(tester, 1500);
    }

    testWidgets('marks the next rule, once: on a card of its own, with the '
        'rule\'s title', (tester) async {
      await open(tester, done: {'gender.noun'});
      expect(find.text(GrammarScreen.nextUp), findsOneWidget);
      final next = find.byKey(const ValueKey('grammar-next'));
      expect(
        find.descendant(of: next, matching: find.text(GrammarScreen.nextUp)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: next,
          matching: find.text(cards['conjugation.ending']!.titleDe),
        ),
        findsOneWidget,
      );
      expect(find.text(GrammarScreen.nextUpEn), findsOneWidget);
    });

    testWidgets('not above A2, nor without the path', (tester) async {
      await open(tester, level: CefrLevel.b1);
      expect(find.text(GrammarScreen.nextUp), findsNothing);
      GrammarPath.current = GrammarPath.none;
      await open(tester);
      expect(find.text(GrammarScreen.nextUp), findsNothing);
    });
  });

  test('the units the path names are the course\'s', () {
    for (final step in path.steps) {
      expect(
        unitsOf(step.level.code),
        contains(step.unit),
        reason: step.pattern,
      );
    }
  });
}
