// The grammar cards (the course, phase 4; the stage and the rounds since
// 2026-12-21, the rule to press since 2026-12-23): what the phone reads of the
// set, and a card from its rule through a round to "Geübt"; the same from an
// older backend's set; how it looks, light and dark.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/grammar/showcase.dart';
import 'package:german_tutor_mobile/grammar/showcase_table.g.dart';
import 'package:german_tutor_mobile/pieces/piece_source_line.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/course/course_page.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_example_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/practice_ring.dart';
import 'package:german_tutor_mobile/widgets/grammar/round_end.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase/showcase_painters.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase_foot.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/rule_scene_view.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart';
import '../topics/topic_harness.dart';
import 'fake_grammar.dart';

void main() {
  /// The set of an older backend, and today's.
  final set = fixtureGrammar(), stages = fixtureStages();

  group('the set', () {
    test('every card is read whole, and can be shown', () {
      expect(set.cards, hasLength(42));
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

    test('with a scene each, and their practice', () {
      expect(stages.cards, hasLength(42));
      expect(stages.plays, isTrue);
      expect(set.plays, isFalse);
      for (final card in stages.cards) {
        expect(card.scene, isNotNull, reason: card.key);
        // Every state of it shows its rule, or stands plain on purpose.
        expect(card.scene!.frames.any((f) => f.show != null), isTrue);
        expect(card.pieces.first.type, 'grammar.scene');
      }
      // (The catalog's sample delivery: at least one of every kind.)
      expect(stages.cards.expand((c) => c.practice), hasLength(14));
      expect(
        stages.cards.expand((c) => c.practice).every((i) => i.step != null),
        isTrue,
      );
    });

    test('a scene the app can\'t play leaves the card its examples', () {
      final card = {
        ...(grammarJson()['cards'] as List).first as Map<String, dynamic>,
        'scene': {'type': 'grammar.scene', 'v': 1, 'frames': <Object>[]},
        'practice': 'later',
      };
      expect(GrammarCard.maybe({...card, 'practice': null})!.scene, isNull);
      // (And one whose practice is no list is no card of this app's.)
      expect(GrammarCard.maybe(card), isNull);
    });

    test('the list is the learner\'s own level alone', () {
      for (final (level, count) in [
        (TopicLevel.a0, 3),
        (TopicLevel.a1, 26),
        (TopicLevel.a2, 13),
      ]) {
        final list = set.listFor(level);
        expect(list, hasLength(count));
        expect({for (final c in list) c.level}, {level});
      }
      // The set ends at A2: above it, A2's.
      expect(set.listFor(TopicLevel.c1), set.listFor(TopicLevel.a2));
      expect(GrammarSet.none.listFor(TopicLevel.a1), isEmpty);
    });

    test('what they can practise goes on with the levels before', () {
      List<String> levels(TopicLevel level) => [
        for (final c in set.reachOf(level)) c.level.code,
      ];
      expect(levels(TopicLevel.a0), List.filled(3, 'A0'));
      expect(levels(TopicLevel.a2), [
        ...List.filled(13, 'A2'),
        ...List.filled(26, 'A1'),
        ...List.filled(3, 'A0'),
      ]);
    });

    test('a beginner finds under A0 what can be practised there', () {
      final a0 = stages.listFor(TopicLevel.a0);
      expect(
        [for (final c in a0) c.key],
        [
          'conjugation.sein_haben',
          'question.word',
          'pronoun.subject',
          // (An A1 card with exercises for A0 in the sample delivery.)
          'gender.noun',
        ],
      );
      expect(stages.listFor(TopicLevel.a1), contains(stages['gender.noun']));
    });
  });

  Future<(FakeGrammarLearner, List<String>)> open(
    WidgetTester tester,
    String key, {
    FakeGrammarLearner? learner,
    GrammarSet? from,
    TopicLevel? level,
    int seed = 1,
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
          card: (from ?? set)[key]!,
          help: help,
          level: level,
          seed: seed,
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

  /// A card with [count] gaps to practise at A1, besides its own exercises;
  /// with the [scene] of its rule, or an older one with its examples.
  GrammarSet withGaps(
    int count, {
    bool scene = false,
  }) => GrammarSet.fromItems('gaps', [
    {
      ...((scene ? stagesJson() : grammarJson())['cards'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((c) => c['key'] == 'case.accusative'),
      'practice': [
        for (var i = 0; i < count; i++)
          {
            'sentence':
                'Ich sehe ___ Hund Nummer ${'ein zwei drei vier fünf sechs sieben acht neun zehn elf zwölf'.split(' ')[i]}.',
            'options': ['den', 'der', 'dem'],
            'en': '',
            'show': {
              'sign': 'light',
              'words': [
                {'at': 2, 'word': 'd[en]'},
              ],
              'de': 'Akkusativ: der, den',
              'en': 'Accusative: der, den',
            },
            'id': 'x.gap.$i',
            'type': 'gap',
            'v': 1,
            'rev': 1,
            'level': 'A1',
            'source': {
              'attribution': 'Tatoeba (tatoeba.org): CK',
              'licence': 'CC-BY-2.0-FR',
            },
          },
      ],
    },
  ]);

  testWidgets('a card with a stage: it plays, then six exercises, each kept '
      'as it is answered, and the ring at the end', (tester) async {
    final cards = withGaps(12);
    final (who, log) = await open(tester, 'case.accusative', from: cards);
    await frames(tester, 1500);
    expect(find.byType(PracticeRing), findsNothing); // nothing practised yet
    await until(tester, find.text('Üben'));
    await tester.tap(find.text('Üben'));
    await tester.pump();
    final first = await playRound(tester, wrong: {2});
    expect(first, hasLength(6));
    expect(who.answers, hasLength(6));
    expect([for (final (_, right) in who.answers) right].where((r) => !r), [
      false,
    ]);
    expect(who.practisedCards, ['case.accusative']);
    expect(log, ['done']);
    expect(find.text(GrammarCardView.practised), findsOneWidget);
    expect(find.text(RoundEnd.again), findsOneWidget);
    // (With one miss the rule goes on, and the end says that, too.)
    final goesOn = find.text(GrammarCardView.nextTime[RuleStage.build]!.$1);
    expect(goesOn, findsOneWidget);
    // Five of twelve: where the ring stands once it has grown there.
    await frames(tester, 1200);
    double share() =>
        tester.widget<PracticeRing>(find.byType(PracticeRing)).share;
    expect(share(), closeTo(5 / 12, 0.001));
    // No score: no number anywhere.
    expect(find.textContaining(RegExp(r'\d')), findsNothing);

    // Another round: the one that was missed, and five not met yet.
    await tester.tap(find.text(GrammarCardView.anotherRound));
    await tester.pump();
    final second = await playRound(tester);
    expect(second, hasLength(6));
    // (By their marks: a round after a good one asks some of them another way,
    // as sentences to build.)
    final marks = [for (final (mark, _) in who.answers) mark];
    final before = marks.take(6).toList(), now = marks.skip(6).toList();
    expect(now.toSet(), hasLength(6));
    expect(now.where(before.contains), [before[2]]);
    await frames(tester, 1200);
    expect(share(), closeTo(11 / 12, 0.001));
    expect(find.text(RoundEnd.again), findsNothing);
    // (One step a day: next time it is asked as it was now.)
    expect(goesOn, findsOneWidget);
    expect(who.marksOf('case.accusative').missed, isEmpty);
    expect(who.marksOf('case.accusative').times, 2);
    await tester.tap(find.text('Weiter'));
    expect(log, ['done', 'done', 'next']);
    await frames(tester, 1000);
    expect(tester.takeException(), isNull);
  });

  testWidgets('how a round went goes to the review, for A0 to A2 alone', (
    tester,
  ) async {
    for (final (level, wrong, how) in [
      (TopicLevel.a1, <int>{}, Recall.knew),
      (TopicLevel.a2, {0, 1, 2}, Recall.nearly),
      (TopicLevel.b1, <int>{}, null),
    ]) {
      final (who, _) = await open(
        tester,
        'case.accusative',
        from: withGaps(6),
        level: level,
      );
      await frames(tester, 1500);
      await tester.tap(find.text('Üben'));
      await tester.pump();
      await playRound(tester, wrong: wrong);
      expect(who.outcomes, [how], reason: level.code);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 500);
    }
  });

  testWidgets('its page: a sentence to press; the rule in words, and what the '
      'learner said themselves, behind "Regel lesen"', (tester) async {
    await open(
      tester,
      'case.accusative',
      from: stages,
      learner: FakeGrammarLearner(
        own: {
          'case.accusative': (
            said: 'Ich habe ein Bruder',
            correct: 'Ich habe einen Bruder',
          ),
        },
      ),
    );
    await frames(tester, 1000);
    expect(find.byType(RuleSceneView), findsOneWidget);
    expect(find.byType(GrammarExampleView), findsNothing);
    final rule = find.textContaining('Das Objekt nach');
    expect(rule, findsNothing);
    expect(find.text(GrammarCardView.own), findsNothing);
    await tester.tap(find.text(GrammarCardView.read));
    await frames(tester, 800);
    expect(rule, findsOneWidget);
    expect(find.textContaining('The object after verbs'), findsOneWidget);
    expect(find.text(GrammarCardView.own), findsOneWidget);
    expect(find.text('Ich habe einen Bruder'), findsOneWidget);
    expect(
      tester.getBottomLeft(rule).dy,
      lessThan(tester.getTopLeft(find.text(GrammarCardView.own)).dy),
    );
    // A tap beside it takes it away.
    await tester.tapAt(const Offset(195, 100));
    await frames(tester, 800);
    expect(rule, findsNothing);
    expect(find.byType(RuleSceneView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    // Without help (above A1) there is no English there either.
    await open(tester, 'case.accusative', from: stages, help: false);
    await frames(tester, 1000);
    await tester.tap(find.text(GrammarCardView.read));
    await frames(tester, 800);
    expect(rule, findsOneWidget);
    expect(find.textContaining('The object'), findsNothing);
    expect(find.text(GrammarCardView.own), findsNothing);
  });

  /// The keys of a rule's showcase.
  final keys = find.byWidgetPredicate(
    (w) =>
        w is Semantics &&
        w.properties.button == true &&
        w.properties.selected != null,
  );
  ShowcaseFoot foot(WidgetTester tester) =>
      tester.widget<ShowcaseFoot>(find.byType(ShowcaseFoot));

  testWidgets('it opens with 30 words at the most', (tester) async {
    var most = 0;
    for (final card in stages.cards) {
      await open(tester, card.key, from: stages);
      await frames(tester, 1000);
      // What is a text of its own: the title, the reason, "EN", "Üben",
      // "Regel lesen". And what is painted: the sentence, the keys and the
      // words in the picture.
      final scene = card.scene!;
      final words =
          [
                for (final t in tester.widgetList<Text>(find.byType(Text)))
                  t.data ?? t.textSpan!.toPlainText(),
                scene.frames.first.text,
                for (final f in scene.frames) f.chip,
                ...switch (showcaseTable[card.key]!.picture) {
                  WhoPicture(:final says) => [says.first],
                  DayPicture() => DayPicture.names,
                  _ => const <String>[],
                },
              ]
              .expand((t) => t.split(RegExp(r'\s+')))
              .where((w) => w.contains(RegExp('[A-Za-zÄÖÜäöüß0-9]')));
      expect(
        words.length,
        lessThanOrEqualTo(30),
        reason: '${card.key}: $words',
      );
      if (words.length > most) most = words.length;
      await tester.pumpWidget(const SizedBox());
    }
    // ignore: avoid_print
    print('at most $most words');
  });

  testWidgets('"Üben" works from the start, and fills once every key has its '
      'form', (tester) async {
    await open(tester, 'case.accusative', from: stages);
    await frames(tester, 1000);
    expect(foot(tester).filled, isFalse);
    // From the first tap on the stage on.
    final stage = tester.getRect(find.byType(RuleSceneView)).topCenter;
    for (var i = 1; i < stages['case.accusative']!.scene!.frames.length; i++) {
      expect(foot(tester).filled, isFalse);
      await tester.tapAt(stage + const Offset(0, 60));
      await frames(tester, 3200);
    }
    expect(foot(tester).filled, isTrue);
    await tester.pumpWidget(const SizedBox());

    // Without a tap: it can be left at once.
    await open(tester, 'case.accusative', from: withGaps(12, scene: true));
    await frames(tester, 1000);
    await tester.tap(find.text('Üben'));
    await tester.pump();
    await frames(tester, 1500);
    expect(find.byType(SingleStepView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await frames(tester, 500);
  });

  testWidgets('practised before, or back from its exercises: the keys are the '
      'table of the rule, and nothing plays by itself', (tester) async {
    bool filled() =>
        tester.widget<RuleSceneView>(find.byType(RuleSceneView)).filled;
    final cards = withGaps(12, scene: true);
    await open(
      tester,
      'case.accusative',
      from: cards,
      learner: FakeGrammarLearner(
        marks: {
          'case.accusative': PracticeMarks(
            times: 1,
            right: {PracticeItem.markOf('x.gap.1')},
          ),
        },
      ),
    );
    await frames(tester, 6000);
    expect(filled(), isTrue);
    expect(foot(tester).filled, isTrue);
    expect(tester.widget<Semantics>(keys.first).properties.selected, isTrue);
    await tester.pumpWidget(const SizedBox());

    final back = InnerBack();
    await show(
      tester,
      page(
        GrammarCardView(
          card: cards['case.accusative']!,
          help: true,
          seed: 1,
          learner: FakeGrammarLearner(),
          cues: StepCues.alone(back: back),
          onDone: () {},
        ),
      ),
    );
    await frames(tester, 1000);
    expect(filled(), isFalse);
    await tester.tap(find.text('Üben'));
    await frames(tester, 1500);
    expect(find.byType(RuleSceneView), findsNothing);
    expect(back.pop(), isTrue);
    await frames(tester, 1500);
    expect(filled(), isTrue);
    await tester.pumpWidget(const SizedBox());
    await frames(tester, 500);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('on the smallest phone, text ×$scale: the sentence, its keys '
        'and "Üben" are on the screen', (tester) async {
      const phone = Size(320, 568);
      for (final card in stages.cards) {
        await show(
          tester,
          CoursePageFrame(
            onClose: () {},
            child: GrammarCardView(
              card: card,
              help: true,
              seed: 1,
              cues: StepCues.alone(onNext: () {}),
              onDone: () {},
            ),
          ),
          size: phone,
          textScale: scale,
          reduceMotion: true,
        );
        tester.view.padding = const FakeViewPadding(top: 20 * 3);
        await frames(tester, 200);
        expect(tester.takeException(), isNull, reason: card.key);
        expect(find.text('Üben').hitTestable(), findsOneWidget);
        expect(find.text(GrammarCardView.read).hitTestable(), findsOneWidget);
        final view = tester.getRect(find.byType(RuleSceneView));
        final foot = tester.getRect(find.byType(ShowcaseFoot));
        expect(foot.bottom, lessThanOrEqualTo(phone.height));
        // Nothing but the keys scrolls, and they only with large text.
        final sentence = tester.getRect(
          find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is SentencePainter,
          ),
        );
        expect(sentence.top, greaterThanOrEqualTo(view.top), reason: card.key);
        expect(sentence.bottom, lessThan(foot.top), reason: card.key);
        final scrolls = find.descendant(
          of: find.byType(RuleSceneView),
          matching: find.byType(Scrollable),
        );
        final n = card.scene!.frames.length;
        if (scale == 1) {
          expect(scrolls, findsNothing, reason: card.key);
          for (var i = 0; i < n; i++) {
            final key = tester.getRect(keys.at(i));
            expect(key.height, greaterThanOrEqualTo(38), reason: card.key);
            expect(key.bottom, lessThanOrEqualTo(view.bottom + 0.5));
          }
        } else if (scrolls.evaluate().isNotEmpty) {
          expect(
            find.descendant(of: scrolls, matching: keys),
            findsNWidgets(n),
            reason: card.key,
          );
          expect(
            find.descendant(
              of: scrolls,
              matching: find.byWidgetPredicate(
                (w) => w is CustomPaint && w.painter is SentencePainter,
              ),
            ),
            findsNothing,
            reason: '${card.key}: all of it scrolls',
          );
        }
        // Every key can be reached.
        for (var i = 0; i < n; i++) {
          await tester.ensureVisible(keys.at(i));
          await tester.pump();
          await tester.tap(keys.at(i));
          await tester.pump();
          expect(
            tester.widget<Semantics>(keys.at(i)).properties.selected,
            isTrue,
            reason: '${card.key}, key $i',
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('no source line under the exercises', (tester) async {
    await open(tester, 'case.accusative', from: withGaps(8));
    await frames(tester, 1500);
    expect(find.byType(PieceSourceLine), findsNothing);
    await tester.tap(find.text('Üben'));
    await frames(tester, 1500);
    // (The exercise's sentence has a source, and the page doesn't show it.)
    expect(find.byType(SingleStepView), findsOneWidget);
    expect(find.byType(PieceSourceLine), findsNothing);
    expect(find.textContaining('Quelle'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await frames(tester, 500);
  });

  testWidgets('left in the middle of a round, its answers are kept, and it '
      'doesn\'t count as practised', (tester) async {
    final who = FakeGrammarLearner();
    await open(tester, 'case.accusative', from: withGaps(12), learner: who);
    await frames(tester, 1500);
    await tester.tap(find.text('Üben'));
    await frames(tester, 1500);
    await answer(
      tester,
      tester.widget<SingleStepView>(find.byType(SingleStepView)).step,
      wrong: true,
    );
    await tester.pumpWidget(const SizedBox());
    expect(who.marksOf('case.accusative').missed, hasLength(1));
    expect(who.practised('case.accusative'), isFalse);
    // Opened again: what was missed is in the round.
    await open(
      tester,
      'case.accusative',
      from: withGaps(12),
      learner: who,
      seed: 9,
    );
    await frames(tester, 1500);
    await tester.tap(find.text('Üben'));
    await tester.pump();
    final round = await playRound(tester);
    expect(round, hasLength(6));
    expect(who.marksOf('case.accusative').missed, isEmpty);
    expect(who.marksOf('case.accusative').right, hasLength(6));
  });

  testWidgets('the ring on a card opened again: how much was practised', (
    tester,
  ) async {
    await open(
      tester,
      'case.accusative',
      from: withGaps(12),
      learner: FakeGrammarLearner(
        marks: {
          'case.accusative': PracticeMarks(
            times: 1,
            right: {
              for (var i = 0; i < 6; i++) PracticeItem.markOf('x.gap.$i'),
            },
          ),
        },
      ),
    );
    await frames(tester, 1500);
    expect(tester.widget<PracticeRing>(find.byType(PracticeRing)).share, 0.5);
  });

  testWidgets('an older backend\'s card: the rule, its exercises one by one, '
      'then Geübt', (tester) async {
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
    for (final from in [set, stages]) {
      for (final card in from.cards) {
        await open(
          tester,
          card.key,
          from: from,
          textScale: 1.6,
          reduceMotion: true,
        );
        await frames(tester, 200);
        expect(tester.takeException(), isNull, reason: card.key);
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  for (final (name, key, from, theme, scale) in [
    ('stage_light', 'word_order.verb_second', stages, AppTheme.light, 1.0),
    ('stage_dark', 'separable.prefix', stages, AppTheme.dark, 1.0),
    ('stage_light_large', 'gender.noun', stages, AppTheme.light, 1.5),
    // From an older backend's set, as they were.
    ('move_light', 'word_order.verb_second', set, AppTheme.light, 1.0),
    ('light_dark', 'conjugation.ending', set, AppTheme.dark, 1.0),
    ('article_light', 'gender.noun', set, AppTheme.light, 1.0),
    ('article_dark_large', 'gender.noun', set, AppTheme.dark, 1.5),
  ]) {
    testWidgets('looks: $name', (tester) async {
      await open(tester, key, from: from, theme: theme, textScale: scale);
      // (Played through, and at rest.)
      await frames(tester, 13000);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/card_$name.png'),
      );
    });
  }

  testWidgets('looks: "Regel lesen", with something they said themselves', (
    tester,
  ) async {
    WidgetsApp.debugAllowBannerOverride = false;
    addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
    await open(
      tester,
      'case.accusative',
      from: stages,
      learner: FakeGrammarLearner(
        own: {
          'case.accusative': (
            said: 'Ich habe ein Bruder',
            correct: 'Ich habe einen Bruder',
          ),
        },
        done: {'case.accusative'},
      ),
    );
    await frames(tester, 1000);
    await tester.tap(find.text(GrammarCardView.read));
    await frames(tester, 1000);
    // (All of the screen with the card over it, a pixel for a point.)
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(390, 844)
      ..padding = const FakeViewPadding(top: 47, bottom: 34);
    await tester.pump();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/card_own_light.png'),
    );
  });

  testWidgets('looks: the end of a round', (tester) async {
    await open(tester, 'case.accusative', from: withGaps(12));
    await frames(tester, 1500);
    await tester.tap(find.text('Üben'));
    await tester.pump();
    await playRound(tester, wrong: {0});
    await frames(tester, 1500);
    await expectLater(
      find.byType(AmbientWash),
      matchesGoldenFile('goldens/card_done_light.png'),
    );
  });
}

extension on GrammarStep {
  /// The step with its card from [set] (as the app has it at that time).
  GrammarStep in_(GrammarSet set) {
    GrammarSet.current = set;
    addTearDown(() => GrammarSet.current = GrammarSet.none);
    return this;
  }
}
