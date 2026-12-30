// The Stufen-Check since 2026-12-21: every core rule of the level is asked
// once, beside words and listening, and one area can't make up for another.
// What is missed is named, and counts for its rule. (Without the path it is the
// check it was: today_rules_test.dart, course_places_test.dart.)
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/course_desk.dart';
import 'package:german_tutor_mobile/course/level_check.dart';
import 'package:german_tutor_mobile/course/personal_order.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/path.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/level_check_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';

import '../grammar/fake_grammar.dart';
import '../review/review_engine_test.dart' show unit;
import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'course_harness.dart';
import 'fake_course_state.dart';
import 'fake_sound.dart';

void main() {
  final cards = fixtureStages(), path = fixturePath();
  const levels = {
    CefrLevel.a0: TopicLevel.a0,
    CefrLevel.a1: TopicLevel.a1,
    CefrLevel.a2: TopicLevel.a2,
  };

  setUp(() {
    GrammarSet.current = cards;
    GrammarPath.current = path;
    UnitClips.current = FakeUnitClips();
  });
  tearDown(() {
    GrammarSet.current = GrammarSet.none;
    GrammarPath.current = GrammarPath.none;
    UnitClips.current = UnitClips.none;
  });

  /// The core rules that [units] teach, as the desk picks them.
  Iterable<PathStep> taught(TopicLevel level, List<String> units) =>
      path.coreOf(level).where((step) => units.contains(step.unit));

  /// A draw from [units]: the level's core unless said otherwise.
  List<CheckItem> draw(TopicLevel level, {int seed = 1, List<String>? units}) {
    final asked = units ?? coreOf(level.code);
    return LevelCheck.draw(
      [for (final id in asked) unit(id, {})],
      math.Random(seed),
      rules: [
        for (final step in taught(level, asked))
          (card: cards[step.pattern]!, topicId: step.unit),
      ],
      level: level,
    );
  }

  group('the draw', () {
    // From the level's core, and from all its units once they are finished.
    // (Which preposition a verb takes comes with the last unit of A2.)
    for (final (level, units, many) in [
      (TopicLevel.a0, coreOf('A0'), 6),
      (TopicLevel.a0, unitsOf('A0'), 6),
      (TopicLevel.a1, coreOf('A1'), 16),
      (TopicLevel.a1, unitsOf('A1'), 16),
      (TopicLevel.a2, coreOf('A2'), 9),
      (TopicLevel.a2, unitsOf('A2'), 10),
    ]) {
      test('${level.code}, ${units.length} units: every core rule once, three '
          'at least of words and of listening', () {
        final core = {for (final s in taught(level, units)) s.pattern};
        expect(core, hasLength(many));
        for (var seed = 0; seed < 20; seed++) {
          final items = draw(level, seed: seed, units: units);
          final rules = [
            for (final i in items)
              if (i.area == CheckArea.grammar) i.rule,
          ];
          expect(rules.toSet(), core);
          expect(rules, hasLength(many));
          int of(CheckArea area) => items.where((i) => i.area == area).length;
          expect(of(CheckArea.words), greaterThanOrEqualTo(3));
          expect(of(CheckArea.listening), greaterThanOrEqualTo(3));
          expect(items, hasLength(many + LevelCheck.rest));
          expect(items.every((i) => SingleStepView.shows(i.step)), isTrue);
          // From every one of the units.
          expect({
            for (final i in items)
              if (i.area != CheckArea.grammar) i.topicId,
          }, hasLength(units.length));
        }
        expect(
          draw(level, units: units).map((i) => i.topicId),
          isNot(draw(level, seed: 2, units: units).map((i) => i.topicId)),
        );
      });
    }

    test('without recordings on the phone: words instead', () {
      UnitClips.current = UnitClips.none;
      final items = draw(TopicLevel.a1);
      expect(items.any((i) => i.area == CheckArea.listening), isFalse);
      expect(
        items.where((i) => i.area == CheckArea.words).length,
        greaterThanOrEqualTo(3),
      );
    });
  });

  test('70 % passes, and half in every area', () {
    CheckScore score(Map<CheckArea, (int, int)> areas) {
      final out = CheckScore();
      for (final MapEntry(key: area, value: (right, of)) in areas.entries) {
        for (var i = 0; i < of; i++) {
          out.add(area, right: i < right);
        }
      }
      return out;
    }

    const grammar = CheckArea.grammar, words = CheckArea.words;
    const listening = CheckArea.listening;
    final good = score({grammar: (10, 14), words: (4, 5), listening: (2, 3)});
    expect(good.passes(eachArea: true), isTrue);
    // Sixteen of 22 is more than 70 %, but nothing was understood by ear.
    final deaf = score({grammar: (12, 14), words: (5, 5), listening: (0, 3)});
    expect((deaf.right, deaf.of), (17, 22));
    expect(deaf.passes(eachArea: true), isFalse);
    expect(deaf.passes(eachArea: false), isTrue);
    // Half in each isn't 70 % in all.
    final half = score({grammar: (7, 14), words: (3, 5), listening: (2, 3)});
    expect(half.passes(eachArea: true), isFalse);
    expect(CheckScore().passes(eachArea: true), isFalse);
  });

  test(
    'a learner\'s check asks the rules of their level\'s core, and of the '
    'units after it once they are finished, on the phone that has them',
    () async {
      final source = FakeTopics();
      final store = TopicStore(source, ownerId: 'mia')..setCourse(true);
      addTearDown(store.dispose);
      await store.load();
      for (final level in ['A0', 'A1', 'A2']) {
        for (final id in unitsOf(level)) {
          await store.open(id);
        }
      }
      List<CheckItem> items(CefrLevel level) => CourseDesk(
        topics: store,
        state: FakeCourseState(),
        learner: const CourseLearner(),
        level: level,
        now: DateTime(2026, 12, 21),
      ).checkItems(math.Random(1));
      void asks(List<String> Function(String level) units) {
        for (final MapEntry(key: level, value: topics) in levels.entries) {
          expect(
            {
              for (final i in items(level))
                if (i.area == CheckArea.grammar) i.rule,
            },
            {for (final s in taught(topics, units(topics.code))) s.pattern},
          );
        }
      }

      asks(coreOf);
      for (final level in ['A0', 'A1', 'A2']) {
        for (final id in unitsOf(level)) {
          source.stations[id] = {...Station.values};
        }
      }
      await store.load();
      asks(unitsOf);
      for (final topics in levels.values) {
        expect(taught(topics, unitsOf(topics.code)), path.coreOf(topics));
      }
      // An older backend, or a phone without the path yet: as it was.
      GrammarPath.current = GrammarPath.none;
      expect(items(CefrLevel.a1), hasLength(LevelCheck.size));
      expect(items(CefrLevel.a1).every((i) => i.rule == null), isTrue);
    },
  );

  group('the page', () {
    late List<CheckItem> items;
    late List<Object> log;
    final rules = <(String, bool)>[];

    Future<void> open(WidgetTester tester, {ThemeData? theme}) async {
      useSound();
      items = draw(TopicLevel.a0, seed: 3);
      log = [];
      rules.clear();
      await show(
        tester,
        LevelCheckScreen(
          level: CefrLevel.a0,
          items: items,
          titleOf: titleOf,
          help: true,
          grammar: cards,
          onResult: log.add,
          onNextLevel: log.add,
          onTopic: (id) => log.add('topic $id'),
          onRule: (rule) => log.add('rule $rule'),
          onRuleAnswered: (rule, right) => rules.add((rule, right)),
          onClose: () => log.add('closed'),
        ),
        theme: theme,
      );
      await frames(tester, 1200);
    }

    Future<void> go(
      WidgetTester tester, {
      required bool Function(CheckItem) wrong,
    }) async {
      await tester.tap(find.text(LevelCheckScreen.start));
      for (final item in items) {
        await frames(tester, 1400);
        final bad = wrong(item);
        await answer(tester, item.step, wrong: bad);
        await frames(tester, 1800);
        final on = find.text('Weiter').hitTestable();
        if (on.evaluate().isNotEmpty) {
          await tester.tap(on.first);
          await tester.pump();
        }
      }
      await frames(tester, 4500);
    }

    testWidgets('says what it asks and how long it takes; every answer counts '
        'for its rule', (tester) async {
      await open(tester);
      expect(find.text(LevelCheckScreen.introWithRules(14, 3)), findsOneWidget);
      await go(tester, wrong: (_) => false);
      expect(log, [true]);
      expect(find.text('Geschafft: A0!'), findsOneWidget);
      expect(rules.toSet(), {
        for (final i in items)
          if (i.rule != null) (i.rule!, true),
      });
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 300);
    });

    testWidgets('without core rules nothing is asked of each area, though the '
        'units\' own exercises test rules', (tester) async {
      useSound();
      // (As the backend serves them now, each exercise with its id.)
      final topics =
          (jsonDecode(
                    File('test/pieces/topics.json').readAsStringSync(),
                  )['topics']
                  as List)
              .cast<Map<String, dynamic>>();
      final own = LevelCheck.draw([
        for (final topic in topics)
          if (unitsOf('A1').contains(topic['id']))
            if (TopicDetail.fromJson(topic) case final detail)
              (topic: detail.topic, detail: detail),
      ], math.Random(4));
      expect(own, hasLength(LevelCheck.size));
      expect(own.where((i) => i.rule != null), isNotEmpty);
      expect(own.where((i) => i.core), isEmpty);
      log = [];
      await show(
        tester,
        LevelCheckScreen(
          level: CefrLevel.a1,
          items: items = own,
          titleOf: titleOf,
          help: true,
          onResult: log.add,
          onNextLevel: log.add,
          onTopic: log.add,
          onClose: () {},
        ),
      );
      await frames(tester, 1200);
      expect(find.text(LevelCheckScreen.intro(own.length)), findsOneWidget);
      // The one thing heard is missed: eleven of twelve are enough, as before.
      final heard = own.where((i) => i.area == CheckArea.listening).toList();
      await go(tester, wrong: (i) => heard.isNotEmpty && i == heard.first);
      expect(log, [true]);
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 300);
    });

    testWidgets('all but listening right: not yet, and the units that help', (
      tester,
    ) async {
      await open(tester);
      await go(tester, wrong: (i) => i.area == CheckArea.listening);
      expect(log, [false]);
      expect(find.text(LevelCheckScreen.notYet), findsOneWidget);
      final missed = {
        for (final i in items)
          if (i.area == CheckArea.listening) titleOf(i.topicId),
      };
      expect(
        missed.where((t) => find.text(t).evaluate().isNotEmpty),
        isNotEmpty,
      );
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 300);
    });

    testWidgets('rules missed: their cards are named and open', (tester) async {
      await open(tester, theme: AppTheme.dark);
      await go(tester, wrong: (i) => i.area == CheckArea.grammar);
      expect(log, [false]);
      final first = rules.firstWhere((r) => !r.$2).$1;
      expect(find.text(cards[first]!.titleDe), findsOneWidget);
      expect(find.textContaining(RegExp(r'\d')), findsNothing); // no score
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/check_rules_dark.png'),
      );
      await tester.tap(find.text(cards[first]!.titleDe));
      expect(log, [false, 'rule $first']);
      await frames(tester, 600);
    });
  });
}
