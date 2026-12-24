// The course's pages beside Themen (phase 4): the Stufen-Check passed and
// not, the Grammatik list, the course in the notebook's Üben, what the desk
// makes of the phone's state (the review's units, the Spickzettel's own
// items, the tutor's silent reactions).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/cheatsheet/cheat_sheet_items.dart';
import 'package:german_tutor_mobile/course/course_desk.dart';
import 'package:german_tutor_mobile/course/level_check.dart';
import 'package:german_tutor_mobile/course/personal_order.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/rule_groups.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/review/review_cards.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';
import 'package:german_tutor_mobile/screens/grammar_screen.dart';
import 'package:german_tutor_mobile/screens/level_check_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/practice_ring.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/rule_group_card.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/rule_tile.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';

import '../grammar/fake_grammar.dart';
import '../review/review_engine_test.dart' show pattern, unit;
import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'course_harness.dart';
import 'fake_course_state.dart';
import 'fake_today.dart';

void main() {
  group('the Stufen-Check', () {
    final items = LevelCheck.draw([
      for (final id in unitsOf('A1')) unit(id, {}),
    ], math.Random(3));

    Future<List<Object>> open(
      WidgetTester tester, {
      bool passedBefore = false,
      ThemeData? theme,
      CefrLevel level = CefrLevel.a1,
    }) async {
      final log = <Object>[];
      await show(
        tester,
        LevelCheckScreen(
          level: level,
          items: items,
          passedBefore: passedBefore,
          titleOf: titleOf,
          help: true,
          onResult: log.add,
          onNextLevel: log.add,
          onTopic: log.add,
          onClose: () => log.add('closed'),
        ),
        theme: theme,
      );
      await frames(tester, 1200);
      return log;
    }

    Future<void> go(WidgetTester tester, {required int wrong}) async {
      await tester.tap(find.text(LevelCheckScreen.start));
      for (final (i, item) in items.indexed) {
        await frames(tester, 1400);
        final bad = i < wrong;
        await answer(tester, item.step, wrong: bad);
        await frames(tester, 1800);
        final on = find.text('Weiter').hitTestable();
        if (bad && on.evaluate().isNotEmpty) {
          await tester.tap(on.first);
          await tester.pump();
        }
      }
      await frames(tester, 1500);
    }

    testWidgets('passed (9 of 12): the next level is offered, and the '
        'learner decides', (tester) async {
      final log = await open(tester);
      expect(find.text('Stufen-Check A1'), findsOneWidget);
      await go(tester, wrong: 3);
      expect(log, [true]);
      expect(find.text('Geschafft: A1!'), findsOneWidget);
      // No score.
      expect(find.textContaining(RegExp(r'\d+ ?(von|/|%)')), findsNothing);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/check_passed_light.png'),
      );
      await tester.tap(find.text('Weiter mit A2'));
      expect(log, [true, CefrLevel.a2]);
      await frames(tester, 600);
    });

    testWidgets('not passed (8 of 12): which units help, nothing harsh, any '
        'time again', (tester) async {
      final log = await open(tester, theme: AppTheme.dark);
      await go(tester, wrong: 4);
      expect(log, [false]);
      expect(find.text(LevelCheckScreen.notYet), findsOneWidget);
      expect(find.text(LevelCheckScreen.anytime), findsOneWidget);
      expect(find.textContaining('Weiter mit'), findsNothing);
      expect(
        find.textContaining(RegExp('[Ff]ehler|falsch|nicht bestanden')),
        findsNothing,
      );
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/check_not_yet_dark.png'),
      );
      final first = {for (final i in items.take(4)) i.topicId};
      final shown = first.firstWhere(
        (id) => find.text(titleOf(id)).evaluate().isNotEmpty,
      );
      await tester.tap(find.text(titleOf(shown)));
      expect(log, [false, shown]);
      await frames(tester, 600);
    });

    testWidgets('"Später" leaves it; another day it opens at the offer', (
      tester,
    ) async {
      final log = await open(tester, passedBefore: true);
      expect(find.text('Weiter mit A2'), findsOneWidget);
      await tester.tap(find.text('Später'));
      expect(log, ['closed']);
      await frames(tester, 1000);
    });

    testWidgets('after A2 the next level is B1', (tester) async {
      await open(tester, passedBefore: true, level: CefrLevel.a2);
      expect(find.text('Weiter mit B1'), findsOneWidget);
    });
  });

  group('the Grammatik page', () {
    Future<List<String>> open(
      WidgetTester tester, {
      CefrLevel level = CefrLevel.a2,
      String? openAt,
      FakeCourseState? state,
      ThemeData? theme,
      GrammarSet? cards,
    }) async {
      final log = <String>[];
      await show(
        tester,
        GrammarScreen(
          cards: cards ?? fixtureStages(),
          level: level,
          learner: state ?? FakeCourseState(),
          openAt: openAt,
          onClose: () => log.add('closed'),
        ),
        theme: theme,
      );
      await frames(tester, 1500);
      return log;
    }

    /// Opens the group of rule [key], so that its tile is there.
    Future<void> openGroupOf(WidgetTester tester, String key) async {
      final name = RuleGroup.of(key).de;
      await tester.ensureVisible(find.text(name));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text(name));
      await frames(tester, 1200);
    }

    testWidgets('the rules, how far each has come and what came up; a '
        'rule opens out of its tile and back leads to the page', (
      tester,
    ) async {
      final state = FakeCourseState(
        cards: {
          // Asked the second way by now, and going well.
          CourseStateRepository.ruleKey('word_order.verb_second'): KeptCard(
            const RulePractice(
              right: 6,
              lately: '111111',
              stage: RuleStage.build,
            ).into(null),
            testNow,
          ),
        },
        patterns: [
          pattern('word_order.question', 'Wortstellung in Fragen', [
            ('Du kommst?', 'Kommst du?'),
          ]),
        ],
      );
      final log = await open(tester, state: state, level: CefrLevel.a1);
      expect(find.text(GrammarScreen.heading), findsOneWidget);
      expect(find.text(GrammarScreen.cameUp), findsOneWidget);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/grammar_list_light.png'),
      );
      // How far each rule has come: its four marks.
      await openGroupOf(tester, 'word_order.verb_second');
      RuleStanding standingOf(String key) => tester
          .widget<RuleMarks>(
            find.descendant(
              of: find.byKey(ValueKey('grammar-$key')),
              matching: find.byType(RuleMarks),
            ),
          )
          .standing;
      final second = standingOf('word_order.verb_second');
      expect((second.full, second.now, second.sits), (1, true, false));
      expect(standingOf('word_order.question').unmet, isTrue);
      // No ring and no percentage on this page.
      expect(find.byType(PracticeRing), findsNothing);
      await tester.tap(find.text('Verb an Position 2'));
      await frames(tester, 1500);
      expect(find.byType(GrammarCardView), findsOneWidget);
      await tester.binding.handlePopRoute();
      await frames(tester, 800);
      expect(find.byType(GrammarCardView), findsNothing);
      expect(find.text('Verb an Position 2'), findsOneWidget);
      expect(log, isEmpty);
      await tester.tap(find.byIcon(Icons.close_rounded));
      expect(log, ['closed']);
      await frames(tester, 600);
    });

    testWidgets('opened at a card, it leaves from there; practised, it is '
        'marked', (tester) async {
      final state = FakeCourseState();
      final log = await open(
        tester,
        openAt: 'negation.nicht_kein',
        state: state,
      );
      expect(find.byType(GrammarCardView), findsOneWidget);
      GrammarSet.current = fixtureGrammar();
      addTearDown(() => GrammarSet.current = GrammarSet.none);
      await answer(tester, const GrammarStep('negation.nicht_kein'));
      expect(state.practised('negation.nicht_kein'), isTrue);
      await tester.tap(find.text('Fertig'));
      expect(log, ['closed']);
      await frames(tester, 1000);
    });

    /// The levels of the rules on the page: every tile there is, each group
    /// opened in its turn.
    Future<List<String>> levels(WidgetTester tester) async {
      final all = fixtureStages();
      final seen = <String>{};
      void look() {
        for (final card in all.cards) {
          if (find
              .byKey(ValueKey('grammar-${card.key}'), skipOffstage: false)
              .evaluate()
              .isNotEmpty) {
            seen.add(card.key);
          }
        }
      }

      look();
      final groups = [
        for (final g in tester.widgetList<RuleGroupCard>(
          find.byType(RuleGroupCard, skipOffstage: false),
        ))
          g.group,
      ];
      for (final group in groups) {
        await tester.ensureVisible(find.text(group.de));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.text(group.de));
        await frames(tester, 1200);
        look();
      }
      return [for (final key in seen) all[key]!.level.code];
    }

    testWidgets('the learner\'s own level alone, nothing before or after it; '
        'a beginner has what is practised at A0; with English', (tester) async {
      await open(tester, level: CefrLevel.a0);
      expect(find.text(GrammarScreen.headingEn), findsOneWidget);
      // (Four: the sample delivery has an A1 rule with exercises for A0.)
      expect(await levels(tester), unorderedEquals(['A0', 'A0', 'A0', 'A1']));
      for (final (level, count) in [(CefrLevel.a1, 26), (CefrLevel.a2, 13)]) {
        await tester.pumpWidget(const SizedBox());
        await open(tester, level: level);
        expect(await levels(tester), List.filled(count, level.code));
        expect(find.byType(SectionHeading), findsNothing);
      }
      expect(find.text(GrammarScreen.headingEn), findsNothing);
    });

    testWidgets('from an older backend\'s set (no scenes, so no words to '
        'show): each rule a tile with its title, and it opens', (tester) async {
      await open(
        tester,
        cards: fixtureGrammar(),
        state: FakeCourseState(
          cards: {
            'g:conjugation.sein_haben': KeptCard(const {'n': 1}, testNow),
          },
        ),
        level: CefrLevel.a0,
      );
      expect(find.text(GrammarScreen.heading), findsOneWidget);
      final tiles = tester.widgetList<RuleTile>(find.byType(RuleTile)).toList();
      expect(tiles, isNotEmpty);
      for (final tile in tiles) {
        expect(tile.layout.words, isNull);
        expect(find.text(tile.rule.card.titleDe), findsOneWidget);
      }
      expect(find.byType(PracticeRing), findsNothing);
      await tester.tap(find.byType(RuleTile).first);
      await frames(tester, 1500);
      expect(find.byType(GrammarCardView), findsOneWidget);
      await tester.binding.handlePopRoute();
      await frames(tester, 800);
      expect(find.byType(GrammarCardView), findsNothing);
    });

    testWidgets('looks: dark, at A2', (tester) async {
      await open(tester, theme: AppTheme.dark);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/grammar_list_dark.png'),
      );
    });
  });

  group('the desk', () {
    setUp(() => GrammarSet.current = fixtureGrammar());
    tearDown(() => GrammarSet.current = GrammarSet.none);

    Future<CourseDesk> desk({
      Map<String, Set<Station>> stations = const {},
      FakeCourseState? state,
      CefrLevel level = CefrLevel.a1,
      Set<String> opened = const {},
    }) async {
      final source = FakeTopics();
      source.stations.addAll(stations.map((k, v) => MapEntry(k, {...v})));
      final store = TopicStore(source, ownerId: 'mia')..setCourse(true);
      addTearDown(store.dispose);
      await store.load();
      for (final id in opened) {
        await store.open(id);
      }
      return CourseDesk(
        topics: store,
        state: state ?? FakeCourseState(),
        learner: CourseLearner(level: level),
        level: level,
        now: testNow,
      );
    }

    test('the review keeps what a lower level taught', () async {
      final d = await desk(
        stations: {
          'cafe': {Station.words},
          'baecker': {Station.words},
          'arzt': {Station.words}, // above their level
        },
        opened: {'cafe', 'baecker', 'arzt'},
      );
      expect(d.review.fresh, 6);
      expect(d.review.turns.map((t) => t.item.topicId).toSet(), {'cafe'});
      final later = await desk(
        stations: {
          'baecker': {Station.words},
        },
        opened: {'baecker'},
      );
      expect(later.review.turns.first.item.topicId, 'baecker');
    });

    test('a free conversation\'s Spickzettel: words due, each in a sentence, '
        'and the pattern being practised', () async {
      final met = reviewItems(
        units: [
          unit('baecker', {Station.words}),
        ],
      );
      final due = {
        for (final item in met)
          item.key: KeptCard(
            ReviewScheduler()
                .review(
                  item.key,
                  null,
                  Recall.notYet,
                  testNow.subtract(const Duration(days: 4)),
                )
                .toJson(),
            testNow,
          ),
      };
      final stations = {
        'baecker': {Station.words},
      };
      final d = await desk(
        stations: stations,
        opened: {'baecker'},
        state: FakeCourseState(
          cards: due,
          patterns: [pattern('case.accusative', 'Akkusativ', const [])],
        ),
      );
      final items = d.sheetItems;
      final words = items.where((i) => i is WordItem || i is PhraseItem);
      expect(words.length, inInclusiveRange(1, 3));
      for (final w in words.whereType<WordItem>()) {
        expect(w.example.de.toLowerCase(), contains(w.word.de.toLowerCase()));
      }
      final muster = items.last as PatternItem;
      // (A sentence to lean on, not the rule's name.)
      expect(muster.rule.de, 'Ich habe einen Bruder.');
      expect(muster.example.de, contains(muster.moved));
      // Nothing due and no pattern: nothing of their own.
      expect(
        (await desk(stations: stations, opened: {'baecker'})).sheetItems,
        isEmpty,
      );
    });

    test('every grammar card can stand on the Spickzettel', () async {
      for (final card in GrammarSet.current.cards) {
        final d = await desk(
          state: FakeCourseState(
            patterns: [pattern(card.key, card.titleDe, const [])],
          ),
        );
        final item = d.sheetItems.single as PatternItem;
        expect(item.moved, isNotEmpty);
        expect(item.example.de, contains(item.moved), reason: card.key);
      }
    });

    test('the tutor\'s reaction: a station, a unit, the level; nothing new, '
        'nothing said', () async {
      final ids = unitsOf('A1');
      Future<MenuMoment?> from(
        Map<String, Set<Station>> was,
        Map<String, Set<Station>> now,
      ) async =>
          (await desk(stations: now))
              .momentSince((await desk(stations: was)).doneNow);
      final all = {for (final s in (await desk()).units.first.stations) s};
      Set<Station> full(String id) => {...all, ...Station.values};
      expect(await from({}, {}), isNull);
      expect(
        await from({}, {
          ids[0]: {Station.words},
        }),
        MenuMoment.nod,
      );
      expect(await from({}, {ids[0]: full(ids[0])}), MenuMoment.encouraging);
      expect(
        await from(
          {for (final id in ids.take(3)) id: full(id)},
          {for (final id in ids) id: full(id)},
        ),
        MenuMoment.proud,
      );
      // Done already when they left: not again.
      expect(
        await from(
          {for (final id in ids) id: full(id)},
          {for (final id in ids) id: full(id)},
        ),
        isNull,
      );
    });
  });
}
