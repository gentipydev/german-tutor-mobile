// The grammar cards (the course, phase 4): what the phone reads of the set,
// how an example shows its rule, and a card from its rule through its
// exercises to "Geübt"; how it looks, light and dark.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_example_view.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart';
import '../topics/topic_harness.dart';
import 'fake_grammar.dart';

void main() {
  final set = fixtureGrammar();

  group('the set', () {
    test('every card is read whole, and can be shown', () {
      expect(set.cards, hasLength(26));
      expect(set.cards, hasLength((grammarJson()['cards'] as List).length));
      for (final card in set.cards) {
        expect(card.examples, hasLength(2), reason: card.key);
        expect(card.exercises.length, inInclusiveRange(3, 4));
        expect(card.exercises.every(SingleStepView.shows), isTrue);
        for (final e in card.examples) {
          switch (e.motion) {
            case GrammarMotion.move:
              expect(e.moving, greaterThanOrEqualTo(0), reason: e.de);
              expect(e.from, inInclusiveRange(0, e.tokens.length - 1));
              expect(e.from, isNot(e.moving));
            case GrammarMotion.light:
              final lit = e.parts.where((w) => w.any((p) => p.lit));
              expect(lit, hasLength(e.focus.length), reason: e.de);
            case GrammarMotion.article:
              expect(e.articles, hasLength(e.focus.length), reason: e.de);
          }
          // The parts are the sentence, letter by letter.
          expect(
            e.parts.map((w) => w.map((p) => p.text).join()).join(' '),
            e.de,
          );
        }
      }
    });

    test('a part in brackets lights alone, punctuation never', () {
      const e = GrammarExample(
        de: 'Du gehst, ich gehe.',
        en: '',
        motion: GrammarMotion.light,
        focus: ['geh[st]', 'geh[e]'],
      );
      expect(e.parts[1], [
        (text: 'geh', lit: false),
        (text: 'st', lit: true),
        (text: ',', lit: false),
      ]);
      expect(e.parts[3].where((p) => p.lit).single.text, 'e');
    });

    test('a card the app can\'t show whole is left out, the rest stay', () {
      final items = [
        for (final c in (grammarJson()['cards'] as List).take(2))
          {...c as Map<String, dynamic>},
      ];
      items[0]['examples'] = [
        {
          'de': 'x',
          'en': 'y',
          'motion': 'dance',
          'focus': ['x'],
        },
      ];
      expect(GrammarSet.fromItems('1', items).cards, hasLength(1));
    });

    test('the list by level: A1\'s for a beginner, then A2\'s too', () {
      expect(set.upTo(TopicLevel.a0), hasLength(18));
      expect(set.upTo(TopicLevel.a1), hasLength(18));
      expect(set.upTo(TopicLevel.a2), hasLength(26));
    });
  });

  Future<(FakeGrammarLearner, List<String>)> open(
    WidgetTester tester,
    String key, {
    FakeGrammarLearner? learner,
    bool help = true,
    ThemeData? theme,
    double textScale = 1,
    bool reduceMotion = false,
  }) async {
    final who = learner ?? FakeGrammarLearner();
    final log = <String>[];
    await show(
      tester,
      page(
        GrammarCardView(
          card: set[key]!,
          help: help,
          learner: who,
          cues: StepCues.alone(onNext: () => log.add('next')),
          onDone: () => log.add('done'),
        ),
      ),
      theme: theme,
      textScale: textScale,
      reduceMotion: reduceMotion,
    );
    return (who, log);
  }

  testWidgets('a card: the rule, its exercises one by one, then Geübt', (
    tester,
  ) async {
    final (who, log) = await open(tester, 'case.accusative');
    await frames(tester, 2500);
    expect(find.text('Akkusativ'), findsOneWidget);
    expect(find.textContaining('Das Objekt nach Verben'), findsOneWidget);
    expect(find.textContaining('The object after verbs'), findsOneWidget);
    expect(find.byType(GrammarExampleView), findsNWidgets(2));
    expect(find.text(GrammarCardView.own), findsNothing);
    expect(find.text('geübt'), findsNothing);
    await answer(tester, const GrammarStep('case.accusative').in_(set));
    expect(log, ['done']);
    expect(who.practisedCards, ['case.accusative']);
    expect(find.text(GrammarCardView.practised), findsOneWidget);
    // No score anywhere.
    expect(find.textContaining(RegExp(r'\d')), findsNothing);
    await tester.tap(find.text('Weiter'));
    expect(log, ['done', 'next']);
    await frames(tester, 1500);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a wrong answer waits to be read, and the card still ends', (
    tester,
  ) async {
    final (who, log) = await open(tester, 'negation.nicht_kein');
    await frames(tester, 1500);
    await tester.tap(find.text('Üben'));
    for (final x in set['negation.nicht_kein']!.exercises) {
      await frames(tester, 1500);
      await answer(tester, x, wrong: true);
      await frames(tester, 2500);
      expect(who.practisedCards, isEmpty);
      await tester.tap(find.text('Weiter').hitTestable());
      await tester.pump();
    }
    expect(log, ['done']);
    await frames(tester, 1500);
  });

  testWidgets('an example of the learner\'s own, and the mark once practised', (
    tester,
  ) async {
    await open(
      tester,
      'case.accusative',
      learner: FakeGrammarLearner(
        own: {
          'case.accusative': (
            said: 'Ich habe ein Bruder',
            correct: 'Ich habe einen Bruder',
          ),
        },
        done: {'case.accusative'},
      ),
      help: false,
    );
    await frames(tester, 2500);
    expect(find.text(GrammarCardView.own), findsOneWidget);
    expect(find.text('Ich habe ein Bruder'), findsOneWidget);
    expect(find.text('Ich habe einen Bruder'), findsOneWidget);
    expect(find.text('geübt'), findsOneWidget);
    // Without help: no English, and never a word of blame.
    expect(find.textContaining('The object'), findsNothing);
    expect(find.textContaining(RegExp('[Ff]ehler|falsch')), findsNothing);
  });

  testWidgets('a word travels into its place and stays marked', (tester) async {
    await open(tester, 'word_order.verb_second');
    // While the card comes in, the sentence stands as it is.
    final at = find.text('gehe');
    await frames(tester, 400);
    final home = tester.getTopLeft(at);
    await frames(tester, 500);
    var highest = 0.0, furthest = 0.0;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      final now = tester.getTopLeft(at);
      if (home.dy - now.dy > highest) highest = home.dy - now.dy;
      if ((now.dx - home.dx).abs() > furthest) {
        furthest = (now.dx - home.dx).abs();
      }
    }
    expect(highest, greaterThan(20));
    expect(furthest, greaterThan(20));
    await frames(tester, 2000);
    expect((tester.getTopLeft(at) - home).distance, lessThan(12));
  });

  testWidgets('with reduce motion nothing travels', (tester) async {
    await open(tester, 'word_order.verb_second', reduceMotion: true);
    await tester.pump();
    final home = tester.getTopLeft(find.text('gehe'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getTopLeft(find.text('gehe')), home);
    }
  });

  testWidgets('every card fits a small phone at large text', (tester) async {
    for (final card in set.cards) {
      await open(tester, card.key, textScale: 1.6, reduceMotion: true);
      await frames(tester, 200);
      expect(tester.takeException(), isNull, reason: card.key);
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final (name, key, theme, scale) in [
    ('move_light', 'word_order.verb_second', AppTheme.light, 1.0),
    ('light_dark', 'conjugation.ending', AppTheme.dark, 1.0),
    ('article_light', 'gender.noun', AppTheme.light, 1.0),
    ('article_dark_large', 'gender.noun', AppTheme.dark, 1.5),
    ('own_light', 'case.accusative', AppTheme.light, 1.0),
  ]) {
    testWidgets('looks: $name', (tester) async {
      await open(
        tester,
        key,
        theme: theme,
        textScale: scale,
        learner: name.startsWith('own')
            ? FakeGrammarLearner(
                own: {
                  key: (
                    said: 'Ich habe ein Bruder',
                    correct: 'Ich habe einen Bruder',
                  ),
                },
                done: {key},
              )
            : null,
      );
      await frames(tester, 6500);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/card_$name.png'),
      );
    });
  }
}

extension on GrammarStep {
  /// The step with its card from [set] (as the app has it at that time).
  GrammarStep in_(GrammarSet set) {
    GrammarSet.current = set;
    addTearDown(() => GrammarSet.current = GrammarSet.none);
    return this;
  }
}
