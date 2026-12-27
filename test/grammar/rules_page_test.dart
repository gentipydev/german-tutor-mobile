// The page of the rules (2026-12-24): a quiet list of groups, a page for each
// group, and a rule that opens from there; × and back, one page at a time.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/path.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_groups.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/grammar_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/practice_ring.dart';
import 'package:german_tutor_mobile/widgets/grammar/rule_ask_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/example_line.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/group_page.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/rule_flight.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/rule_rows.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase/showcase_painters.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/rule_scene_view.dart';

import '../course/fake_sound.dart';
import '../topics/topic_harness.dart';
import 'fake_grammar.dart';

const sits = RulePractice(
  right: 9,
  lately: '1111',
  stage: RuleStage.say,
  day: '2026-12-24',
);

/// The day it is on the page.
final today = DateTime(2026, 12, 25, 14);

/// The page of a learner at [level].
Future<void> open(
  WidgetTester tester, {
  CefrLevel level = CefrLevel.a1,
  FakeGrammarLearner? who,
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
  bool calm = false,
  List<String>? log,
}) async {
  useSound(sound: FakeUnitSound(canSay: true, tells: true));
  await show(
    tester,
    GrammarScreen(
      cards: fixtureStages(),
      level: level,
      learner: who ?? FakeGrammarLearner(),
      clock: () => today,
      onClose: () => log?.add('closed'),
    ),
    theme: dark ? AppTheme.dark : AppTheme.light,
    size: size,
    textScale: scale,
    reduceMotion: calm,
  );
  await run(tester, 1200);
}

/// [ms] in frames of 10 ms.
Future<void> run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 10) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

/// The page goes, and what still ticks runs out.
Future<void> leave(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 9));
}

final cross = find.byIcon(Icons.close_rounded);
Finder groupOf(RuleGroup group) =>
    find.byKey(ValueKey('grammar-group-${group.name}'));
Finder ruleOf(String rule) => find.byKey(ValueKey('grammar-$rule'));

Future<void> tapOn(WidgetTester tester, Finder row) async {
  await tester.ensureVisible(row);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tap(row);
  await tester.pump();
}

/// The words on their way between a row and its rule; null: none are.
RuleFlightPainter? flying(WidgetTester tester) =>
    tester
            .widgetList<CustomPaint>(
              find.byWidgetPredicate(
                (w) => w is CustomPaint && w.painter is RuleFlightPainter,
              ),
            )
            .firstOrNull
            ?.painter
        as RuleFlightPainter?;

/// The heading beside ×; null: none shows.
String? headingOf(WidgetTester tester) {
  final heading = find.byType(AnimatedSwitcher).first;
  final over = find.ancestor(
    of: heading,
    matching: find.byType(AnimatedOpacity),
  );
  if (tester.widget<AnimatedOpacity>(over.first).opacity == 0) return null;
  return tester
      .widget<Text>(
        find.descendant(of: heading, matching: find.byType(Text)).first,
      )
      .data;
}

double shareIn(WidgetTester tester, Finder row) => tester
    .widget<PracticeRing>(
      find.descendant(of: row, matching: find.byType(PracticeRing)),
    )
    .share;

void main() {
  final cards = fixtureStages();
  setUp(() => GrammarPath.current = fixturePath());
  tearDown(() => GrammarPath.current = GrammarPath.none);

  List<String> listed(TopicLevel level) => [
    for (final card in cards.listFor(level)) card.key,
  ];

  group('the list', () {
    testWidgets('A0: six rules or fewer, so the rules themselves; A1: all six '
        'groups; A2: five, and nothing else', (tester) async {
      await open(tester, level: CefrLevel.a0);
      expect(find.byType(GroupRow), findsNothing);
      expect([
        for (final row in tester.widgetList<RuleRow>(find.byType(RuleRow)))
          row.rule.card.key,
      ], listed(TopicLevel.a0));
      for (final (level, own, groups) in [
        (CefrLevel.a1, TopicLevel.a1, RuleGroup.values),
        (
          CefrLevel.a2,
          TopicLevel.a2,
          RuleGroup.values.where((g) => g != RuleGroup.words).toList(),
        ),
      ]) {
        await leave(tester);
        await open(tester, level: level);
        final rows = tester.widgetList<GroupRow>(find.byType(GroupRow));
        expect([for (final row in rows) row.group], groups);
        // Every rule of the level once, each group in the path's order.
        final order = listed(own);
        expect([
          for (final row in rows) ...row.rules.map((r) => r.card.key),
        ], unorderedEquals(order));
        for (final row in rows) {
          final keys = [for (final r in row.rules) r.card.key];
          expect(keys, order.where(keys.contains));
          expect(keys.map(RuleGroup.of).toSet(), {row.group});
        }
        // The rules are a tap away, their examples too.
        expect(find.byType(RuleRow), findsNothing);
        expect(find.byType(ExampleView), findsNothing);
      }
      await leave(tester);
    });

    testWidgets('a group says its name and what is inside, in English at A1, '
        'never how many rules; all of them fit on a large phone', (
      tester,
    ) async {
      await open(tester, size: const Size(440, 956));
      expect(find.text('Verben'), findsOneWidget);
      expect(
        find.text(
          'Verbs: endings, vowel changes, modal verbs, imperative, '
          'separable verbs',
        ),
        findsOneWidget,
      );
      expect(find.textContaining(RegExp('Regel|[0-9] rule')), findsNothing);
      expect(headingOf(tester), 'Grammatik');
      expect(find.text('Grammar'), findsOneWidget);
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      expect(position.maxScrollExtent, 0);
      await leave(tester);

      await open(tester, level: CefrLevel.a2);
      expect(find.text('Reflexive Verben'), findsOneWidget);
      expect(
        find.text('Sätze mit weil und dass, deshalb und trotzdem'),
        findsOneWidget,
      );
      expect(find.textContaining(RegExp('Regel|rule')), findsNothing);
      expect(find.text('Grammar'), findsNothing);
      await leave(tester);
    });

    testWidgets('every row says whether the learner has been there: how many '
        'exercises, and when last; a group its rules\' together', (
      tester,
    ) async {
      FakeGrammarLearner some() => FakeGrammarLearner()
        ..practice['conjugation.ending'] = sits
        ..practice['conjugation.modal'] = const RulePractice(
          right: 2,
          wrong: 1,
          lately: '011',
          day: '2026-12-20',
        );
      Finder said(Finder row, String text) =>
          find.descendant(of: row, matching: find.text(text));
      Color? inkOf(Finder row, String text) =>
          tester.widget<Text>(said(row, text)).style?.color;

      await open(tester, who: some());
      final verbs = groupOf(RuleGroup.verbs),
          tenses = groupOf(RuleGroup.tenses);
      const all = '12 exercises done, last practised yesterday';
      expect(said(verbs, all), findsOneWidget);
      expect(find.text('Not practised yet'), findsNWidgets(5));
      // Where they have been stands out, in the text's own ink.
      final scheme = AppTheme.light.colorScheme;
      expect(inkOf(verbs, all), scheme.onSurface);
      expect(inkOf(tenses, 'Not practised yet'), scheme.onSurfaceVariant);
      await tapOn(tester, verbs);
      await run(tester, 800);
      for (final (rule, text) in [
        ('conjugation.ending', '9 exercises done, last practised yesterday'),
        ('conjugation.modal', '3 exercises done, last practised 5 days ago'),
        ('separable.prefix', 'Not practised yet'),
      ]) {
        expect(said(ruleOf(rule), text), findsOneWidget, reason: rule);
      }
      await leave(tester);

      // From A2 on in German.
      await open(
        tester,
        level: CefrLevel.a2,
        who: FakeGrammarLearner()
          ..practice['tense.choice'] = const RulePractice(
            right: 1,
            lately: '1',
            day: '2026-12-25',
          ),
      );
      expect(
        said(groupOf(RuleGroup.tenses), '1 Übung gemacht, zuletzt heute'),
        findsOneWidget,
      );
      expect(find.text('Noch nicht geübt'), findsNWidgets(4));
      await leave(tester);
    });

    testWidgets('what was done in a rule stands on its row and its group\'s '
        'as soon as the learner is back', (tester) async {
      final who = FakeGrammarLearner()..today = '2026-12-25';
      await open(tester, who: who);
      await tapOn(tester, groupOf(RuleGroup.verbs));
      await run(tester, 800);
      await tapOn(tester, ruleOf('conjugation.ending'));
      await run(tester, 900);
      // (Both wrong: how far the rule is doesn't say so, but they were there.)
      who
        ..answered('conjugation.ending', 'aaaaaa', right: false)
        ..answered('conjugation.ending', 'bbbbbb', right: false)
        ..last['conjugation.ending'] = today;
      const done = '2 exercises done, last practised today';
      for (final row in [
        ruleOf('conjugation.ending'),
        groupOf(RuleGroup.verbs),
      ]) {
        await tester.tap(cross);
        await run(tester, 900);
        expect(
          find.descendant(of: row, matching: find.text(done)),
          findsOneWidget,
        );
      }
      await leave(tester);
    });

    testWidgets('nothing says what comes next, on the list or in a group: not '
        'at the start, nor with every rule done and one in trouble', (
      tester,
    ) async {
      final done =
          FakeGrammarLearner(
              marks: {
                for (final rule in listed(TopicLevel.a1))
                  rule: const PracticeMarks(times: 1),
              },
            )
            ..practice['conjugation.ending'] = const RulePractice(
              right: 1,
              wrong: 3,
              lately: '0100',
            );
      for (final who in [FakeGrammarLearner(), done]) {
        await open(tester, who: who);
        expect(find.byType(GroupRow), findsNWidgets(6));
        expect(find.text('Als Nächstes'), findsNothing);
        expect(find.text('Next'), findsNothing);
        await tapOn(tester, groupOf(RuleGroup.verbs));
        await run(tester, 800);
        expect(find.byType(RuleRow), findsNWidgets(5));
        expect(find.text('Als Nächstes'), findsNothing);
        expect(find.text('Next'), findsNothing);
        await leave(tester);
      }
    });

    testWidgets('a group\'s ring is its rules\' together', (tester) async {
      final who = FakeGrammarLearner()
        ..practice['conjugation.ending'] = sits
        ..practice['conjugation.modal'] = const RulePractice(
          right: 2,
          lately: '11',
        );
      await open(tester, who: who);
      expect(shareIn(tester, groupOf(RuleGroup.verbs)), (1 + 0.125) / 5);
      expect(shareIn(tester, groupOf(RuleGroup.tenses)), 0);
      await tapOn(tester, groupOf(RuleGroup.verbs));
      await run(tester, 800);
      expect(shareIn(tester, ruleOf('conjugation.ending')), 1);
      expect(shareIn(tester, ruleOf('conjugation.modal')), 0.125);
      await leave(tester);
    });

    testWidgets('what came up in the learner\'s conversations: on two groups '
        'at most, and in a group on each such rule', (tester) async {
      const one = (said: 'a', correct: 'b');
      await open(
        tester,
        who: FakeGrammarLearner(
          own: {
            for (final rule in [
              'conjugation.ending',
              'conjugation.modal',
              'conjugation.imperative',
              'case.accusative',
            ])
              rule: one,
          },
        ),
      );
      final note = find.text(CameUp.de);
      expect(note.evaluate().length, inInclusiveRange(1, 2));
      await tapOn(tester, groupOf(RuleGroup.verbs));
      await run(tester, 800);
      expect(note, findsNWidgets(3));
      await leave(tester);
      await open(tester);
      expect(note, findsNothing);
      await leave(tester);
    });

    testWidgets('what a screen reader hears: a group with how many of its '
        'rules sit; a rule with its example and how far it is', (tester) async {
      final handle = tester.ensureSemantics();
      final who = FakeGrammarLearner()..practice['conjugation.ending'] = sits;
      await open(tester, who: who);
      Finder heard(Pattern label) => find.bySemanticsLabel(label);
      final group = heard(
        RegExp(
          '^Verben, 1 von 5 sitzen, Verbs: endings, .*1 of 5 mastered, '
          r'9 exercises done, last practised yesterday$',
        ),
      );
      expect(group, findsOneWidget);
      expect(
        tester.getSemantics(group).getSemanticsData().flagsCollection.isButton,
        isTrue,
      );
      await tester.tap(group);
      await run(tester, 800);
      // (The list behind it is not read.)
      expect(group, findsNothing);
      final rule = heard(
        'Verbendungen, Du wohnst in Köln., sitzt, mastered, '
        '9 exercises done, last practised yesterday',
      );
      expect(rule, findsOneWidget);
      expect(
        heard(RegExp(r'^Modalverben, Ich kann .*\., Not practised yet$')),
        findsOneWidget,
      );
      await tester.tap(rule);
      await run(tester, 800);
      expect(find.byType(GrammarCardView), findsOneWidget);
      expect(rule, findsNothing);
      handle.dispose();
      await leave(tester);
    });
  });

  group('a group\'s page', () {
    testWidgets('grows out of its row to the whole screen: its name beside ×, '
        'and each rule with its example and what it says', (tester) async {
      await open(tester);
      final row = tester.getRect(groupOf(RuleGroup.verbs));
      await tapOn(tester, groupOf(RuleGroup.verbs));
      RRect clip() {
        final grown = find.byKey(const ValueKey('grown'));
        return tester
            .widget<ClipRRect>(grown)
            .clipper!
            .getClip(tester.getSize(grown));
      }

      expect(clip().height, closeTo(row.height, 1));
      var height = clip().height;
      for (var t = 0; t < 500; t += 50) {
        await run(tester, 50);
        expect(clip().height, greaterThanOrEqualTo(height));
        height = clip().height;
      }
      await run(tester, 300);
      expect(headingOf(tester), 'Verben');
      expect(find.byType(GroupRow), findsNothing);
      final rules = cards
          .listFor(TopicLevel.a1)
          .where((c) => RuleGroup.of(c.key) == RuleGroup.verbs);
      expect(find.byType(RuleRow), findsNWidgets(rules.length));
      for (final card in rules) {
        final row = ruleOf(card.key);
        for (final text in [card.titleDe, card.ruleEn]) {
          expect(
            find.descendant(of: row, matching: find.text(text)),
            findsOneWidget,
          );
        }
        final view = tester.widget<ExampleView>(
          find.descendant(of: row, matching: find.byType(ExampleView)),
        );
        expect(
          view.line.words.map((w) => w.word.text).join(' '),
          RuleExample.of(card.key, card.scene)!.text,
        );
      }
      await leave(tester);
    });

    testWidgets('says the rules in German from A2 on', (tester) async {
      await open(tester, level: CefrLevel.a2);
      await tapOn(tester, groupOf(RuleGroup.tenses));
      await run(tester, 800);
      expect(find.text(cards['tense.choice']!.ruleDe), findsOneWidget);
      expect(find.text(cards['tense.choice']!.ruleEn), findsNothing);
      await leave(tester);
    });

    testWidgets('× on its way turns it round, and it opens again', (
      tester,
    ) async {
      final log = <String>[];
      await open(tester, log: log);
      await tapOn(tester, groupOf(RuleGroup.order));
      await run(tester, 150);
      await tester.tap(cross);
      await run(tester, 600);
      expect(find.byType(GroupPage), findsNothing);
      expect(headingOf(tester), 'Grammatik');
      expect(log, isEmpty);
      await tapOn(tester, groupOf(RuleGroup.order));
      await run(tester, 800);
      expect(headingOf(tester), 'Satzbau');
      await leave(tester);
    });
  });

  group('one page back at a time', () {
    testWidgets('× leads from a rule to its group, as the learner left it, '
        'from there to the list, and only from the list out', (tester) async {
      final log = <String>[];
      await open(tester, log: log, size: const Size(390, 600));
      await tapOn(tester, groupOf(RuleGroup.order));
      await run(tester, 800);
      await tester.ensureVisible(ruleOf('negation.nicht_position'));
      await run(tester, 100);
      final row = tester.getRect(ruleOf('negation.nicht_position'));
      await tester.tap(ruleOf('negation.nicht_position'));
      await run(tester, 900);
      expect(find.byType(GrammarCardView), findsOneWidget);
      expect(find.byType(GroupPage), findsNothing);
      expect(headingOf(tester), isNull);

      await tester.tap(cross);
      await run(tester, 60);
      expect(flying(tester), isNotNull);
      // (An impatient second tap doesn't close the group as well.)
      await tester.tap(cross);
      await run(tester, 500);
      expect(find.byType(GrammarCardView), findsNothing);
      expect(headingOf(tester), 'Satzbau');
      expect(tester.getRect(ruleOf('negation.nicht_position')), row);

      await tester.tap(cross);
      await run(tester, 60);
      await tester.tap(cross);
      await run(tester, 500);
      expect(find.byType(GroupPage), findsNothing);
      expect(headingOf(tester), 'Grammatik');
      expect(log, isEmpty);

      await tester.tap(cross);
      expect(log, ['closed']);
      await leave(tester);
    });

    testWidgets('out of a round × leads to the group, back to the rule first', (
      tester,
    ) async {
      final log = <String>[];
      await open(tester, log: log);
      await tapOn(tester, groupOf(RuleGroup.verbs));
      await run(tester, 800);
      for (final byCross in [true, false]) {
        await tapOn(tester, ruleOf('conjugation.ending'));
        await run(tester, 900);
        await tester.tap(find.text('Üben'));
        await run(tester, 1200);
        expect(find.byType(RuleAskView), findsWidgets);
        if (byCross) {
          await tester.tap(cross);
        } else {
          await tester.binding.handlePopRoute();
          await run(tester, 1200);
          expect(find.byType(RuleSceneView), findsOneWidget);
          await tester.binding.handlePopRoute();
        }
        await run(tester, 900);
        expect(find.byType(GrammarCardView), findsNothing);
        expect(headingOf(tester), 'Verben');
      }
      await tester.binding.handlePopRoute();
      await run(tester, 600);
      expect(headingOf(tester), 'Grammatik');
      expect(log, isEmpty);
      await tester.binding.handlePopRoute();
      expect(log, ['closed']);
      await leave(tester);
    });

    testWidgets('at A0 a rule goes back to the list', (tester) async {
      final log = <String>[];
      await open(tester, level: CefrLevel.a0, log: log);
      await tapOn(tester, find.byType(RuleRow).first);
      await run(tester, 900);
      expect(find.byType(GrammarCardView), findsOneWidget);
      await tester.tap(cross);
      await run(tester, 600);
      expect(find.byType(GrammarCardView), findsNothing);
      expect(headingOf(tester), 'Grammatik');
      expect(log, isEmpty);
      await leave(tester);
    });

    testWidgets('with reduce motion each page is there at once, and gone at '
        'once', (tester) async {
      await open(tester, calm: true);
      Future<void> now() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
      }

      await tapOn(tester, groupOf(RuleGroup.verbs));
      await now();
      expect(find.byType(GroupRow), findsNothing);
      await tapOn(tester, ruleOf('conjugation.ending'));
      await now();
      expect(flying(tester), isNull);
      expect(find.byType(GroupPage), findsNothing);
      final scene = tester.widget<RuleSceneView>(find.byType(RuleSceneView));
      expect((scene.at, scene.play), (1, true));
      await tester.tap(cross);
      await now();
      expect(find.byType(GrammarCardView), findsNothing);
      await tester.tap(cross);
      await now();
      expect(find.byType(GroupPage), findsNothing);
      expect(groupOf(RuleGroup.verbs), findsOneWidget);
      await leave(tester);
    });
  });

  group('a rule out of its row', () {
    testWidgets('its example flies into the sentence of its stage, which '
        'leaves it out meanwhile; then the stage begins', (tester) async {
      await open(tester);
      await tapOn(tester, groupOf(RuleGroup.verbs));
      await run(tester, 800);
      final row = tester.getRect(ruleOf('conjugation.ending'));
      await tester.tap(ruleOf('conjugation.ending'));
      await run(tester, 40);
      ExampleView example() => tester.widget<ExampleView>(
        find.descendant(
          of: find.byKey(
            const ValueKey('grammar-conjugation.ending'),
            skipOffstage: false,
          ),
          matching: find.byType(ExampleView, skipOffstage: false),
        ),
      );
      SentencePainter sentence() =>
          tester
                  .widget<CustomPaint>(
                    find.byWidgetPredicate(
                      (w) => w is CustomPaint && w.painter is SentencePainter,
                    ),
                  )
                  .painter!
              as SentencePainter;
      var scene = tester.widget<RuleSceneView>(find.byType(RuleSceneView));
      expect((scene.at, scene.play), (1, false));
      expect(sentence().carried, hasLength(4));
      expect(example().shown, isFalse);

      // From where it stood in the row to where it stands in the sentence.
      final flight = flying(tester)!;
      final area = tester.getRect(find.byType(GrownPage).last);
      final from = flight.where(1, 0)!, to = flight.where(1, 1)!;
      expect(row.contains(area.topLeft + from.at), isTrue);
      final standing = flight.sentence()!;
      expect(to.at, standing.at + standing.words.words[1]!.box.topLeft);
      expect(to.size, standing.words.size);
      expect(to.size, greaterThan(from.size));

      await run(tester, 600);
      expect(flying(tester), isNull);
      expect(sentence().carried, isEmpty);
      expect(example().shown, isTrue);
      scene = tester.widget<RuleSceneView>(find.byType(RuleSceneView));
      expect(scene.play, isTrue);
      await leave(tester);
    });

    testWidgets('after a key was pressed the stage shows another sentence: '
        'only the page goes back', (tester) async {
      await open(tester);
      await tapOn(tester, groupOf(RuleGroup.verbs));
      await run(tester, 800);
      await tester.tap(ruleOf('conjugation.ending'));
      await run(tester, 900);
      // (The keys, in the order of the states: "wir" is the fourth.)
      await tester.tap(
        find
            .byWidgetPredicate(
              (w) =>
                  w is Semantics &&
                  w.properties.button == true &&
                  w.properties.selected != null,
            )
            .at(3),
      );
      await run(tester, 2500);
      await tester.tap(cross);
      await run(tester, 60);
      expect(flying(tester), isNull);
      expect(find.byType(GrammarCardView), findsOneWidget);
      await run(tester, 420);
      expect(find.byType(GrammarCardView), findsNothing);
      await leave(tester);
    });

    testWidgets('every live rule\'s stage has its example, word for word', (
      tester,
    ) async {
      useSound(sound: FakeUnitSound(canSay: true, tells: true));
      for (final card in cards.cards) {
        final example = RuleExample.of(card.key, card.scene)!;
        final showcase = ShowcaseController();
        await show(
          tester,
          Padding(
            padding: const EdgeInsets.all(24),
            child: RuleSceneView(
              key: ValueKey(card.key),
              scene: card.scene!,
              rule: card.key,
              help: true,
              at: example.state,
              play: false,
              controller: showcase,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(showcase.state, example.state, reason: card.key);
        final words = showcase.wordsAt(example.places)!;
        for (final word in example.words) {
          expect(
            words.words[word.place]?.letters.map((l) => l.text).join(),
            word.text,
            reason: card.key,
          );
        }
        showcase.dispose();
      }
      await leave(tester);
    });
  });

  group('it fits', () {
    for (final level in [CefrLevel.a0, CefrLevel.a1, CefrLevel.a2]) {
      for (final (size, scale) in [
        (const Size(320, 568), 1.0),
        (const Size(320, 568), 2.0),
        (const Size(390, 844), 1.6),
      ]) {
        testWidgets('${level.name} on ${size.width.round()} at $scale: the '
            'list, each group, and a rule out of its row', (tester) async {
          await open(
            tester,
            level: level,
            size: size,
            scale: scale,
            who: FakeGrammarLearner(
              own: {
                'case.accusative': (said: 'a', correct: 'b'),
                'case.pronoun': (said: 'a', correct: 'b'),
              },
            ),
          );
          expect(tester.takeException(), isNull);
          final groups = [
            for (final g in tester.widgetList<GroupRow>(find.byType(GroupRow)))
              g.group,
          ];
          for (final group in groups) {
            await tapOn(tester, groupOf(group));
            await run(tester, 800);
            expect(tester.takeException(), isNull, reason: group.de);
            await tester.tap(cross);
            await run(tester, 600);
          }
          if (groups.isNotEmpty) {
            await tapOn(tester, groupOf(groups.first));
            await run(tester, 800);
          }
          await tapOn(tester, find.byType(RuleRow).first);
          await run(tester, 900);
          expect(find.byType(GrammarCardView), findsOneWidget);
          await tester.tap(cross);
          await run(tester, 600);
          expect(tester.takeException(), isNull);
          await leave(tester);
        });
      }
    }
  });

  group('looks', () {
    Future<void> look(String name) => expectLater(
      find.byType(AmbientWash),
      matchesGoldenFile('goldens/$name.png'),
    );
    FakeGrammarLearner some() =>
        FakeGrammarLearner(own: {'case.accusative': (said: 'a', correct: 'b')})
          ..practice['conjugation.ending'] = sits
          ..practice['conjugation.stem_change'] = const RulePractice(
            right: 4,
            lately: '1111',
            stage: RuleStage.write,
            day: '2026-12-21',
          );

    testWidgets('A1: the list, a group, and its rule on the way', (
      tester,
    ) async {
      await open(tester, who: some());
      await look('rules_a1_light');
      await tapOn(tester, groupOf(RuleGroup.verbs));
      await run(tester, 900);
      await look('rules_a1_group_light');
      await tester.tap(ruleOf('separable.prefix'));
      await run(tester, 190);
      await look('rules_a1_flight_light');
      await leave(tester);
    });

    testWidgets('A2 dark: "Fälle"', (tester) async {
      await open(tester, level: CefrLevel.a2, dark: true, calm: true);
      await tapOn(tester, groupOf(RuleGroup.cases));
      await run(tester, 300);
      await look('rules_a2_cases_dark');
      await leave(tester);
    });

    testWidgets('A1 on a small phone with large text', (tester) async {
      await open(
        tester,
        who: some(),
        size: const Size(320, 568),
        scale: 1.6,
        calm: true,
      );
      await tapOn(tester, groupOf(RuleGroup.verbs));
      await run(tester, 300);
      await look('rules_a1_group_small_large');
      await leave(tester);
    });

    testWidgets('A0: the rules themselves', (tester) async {
      await open(tester, level: CefrLevel.a0, calm: true);
      await look('rules_a0_light');
      await leave(tester);
    });
  });
}
