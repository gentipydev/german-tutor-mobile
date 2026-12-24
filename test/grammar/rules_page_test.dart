// The page of the rules (2026-12-24): groups that open in place, tiles, the
// next rule's card, and a tile that becomes its rule.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/next_rule.dart';
import 'package:german_tutor_mobile/grammar/path.dart';
import 'package:german_tutor_mobile/grammar/rule_groups.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/grammar_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/rule_ask_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/next_rule_card.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/rule_flight.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/rule_group_card.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/rule_tile.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/scene_player.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase/showcase_painters.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/rule_scene_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_painter.dart';

import '../course/fake_sound.dart';
import '../topics/topic_harness.dart';
import 'fake_grammar.dart';

const sits = RulePractice(right: 9, lately: '1111', stage: RuleStage.say);

/// The page of a learner at [level].
Future<void> open(
  WidgetTester tester, {
  CefrLevel level = CefrLevel.a1,
  FakeGrammarLearner? who,
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
  bool calm = false,
  GrammarSet? cards,
  List<String>? log,
}) async {
  useSound(sound: FakeUnitSound(canSay: true, tells: true));
  await show(
    tester,
    GrammarScreen(
      cards: cards ?? fixtureStages(),
      level: level,
      learner: who ?? FakeGrammarLearner(),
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

Finder groupOf(RuleGroup group) =>
    find.byWidgetPredicate((w) => w is RuleGroupCard && w.group == group);
Finder tileOf(String rule) => find.byKey(ValueKey('grammar-$rule'));

Future<void> tapGroup(WidgetTester tester, RuleGroup group) async {
  await tester.ensureVisible(find.text(group.de));
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tap(find.text(group.de));
  await tester.pump();
}

/// The words of [group], wherever they are.
GroupWordsPainter wordsOf(WidgetTester tester, RuleGroup group) =>
    tester
            .widget<CustomPaint>(
              find.descendant(
                of: groupOf(group),
                matching: find.byWidgetPredicate(
                  (w) => w is CustomPaint && w.painter is GroupWordsPainter,
                ),
              ),
            )
            .painter!
        as GroupWordsPainter;

/// The words on their way between a tile and its rule; null: none are.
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

double scrolled(WidgetTester tester) => tester
    .state<ScrollableState>(find.byType(Scrollable, skipOffstage: false).first)
    .position
    .pixels;

void main() {
  final cards = fixtureStages();
  setUp(() => GrammarPath.current = fixturePath());
  tearDown(() => GrammarPath.current = GrammarPath.none);

  List<GrammarCard> listed(TopicLevel level) => cards.listFor(level);

  group('what is on the page', () {
    testWidgets('A0: six rules or fewer, so no groups, only tiles; A1: all six '
        'groups; A2: five; each with its rules in the path\'s order', (
      tester,
    ) async {
      await open(tester, level: CefrLevel.a0);
      expect(listed(TopicLevel.a0).length, lessThanOrEqualTo(6));
      expect(find.byType(RuleGroupCard), findsNothing);
      for (final card in listed(TopicLevel.a0)) {
        expect(tileOf(card.key), findsOneWidget, reason: card.key);
      }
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
        final shown = tester
            .widgetList<RuleGroupCard>(
              find.byType(RuleGroupCard, skipOffstage: false),
            )
            .toList();
        expect([for (final g in shown) g.group], groups);
        // Every rule of the level once, each group in the path's order.
        final order = [for (final card in listed(own)) card.key];
        expect({
          for (final g in shown) ...g.rules.map((r) => r.card.key),
        }, order.toSet());
        for (final g in shown) {
          final keys = [for (final r in g.rules) r.card.key];
          expect(keys, order.where(keys.contains).toList());
          expect(keys.map(RuleGroup.of).toSet(), {g.group});
          // All closed: no tile, the words of its rules in its line.
          expect(g.open, isFalse);
        }
        expect(find.byType(RuleTile), findsNothing);
      }
      await leave(tester);
    });

    testWidgets('"Grammatik" stands beside ×, with its English at A0 and A1 '
        'only; the two lines of the subtitle are gone', (tester) async {
      await open(tester);
      expect(find.text('Grammatik'), findsOneWidget);
      expect(find.text('Grammar'), findsOneWidget);
      expect(find.textContaining('Regeln zum'), findsNothing);
      expect(
        (tester.getCenter(find.text('Grammatik')).dy -
                tester.getCenter(find.byIcon(Icons.close_rounded)).dy)
            .abs(),
        lessThan(16),
      );
      await leave(tester);
      await open(tester, level: CefrLevel.a2);
      expect(find.text('Grammar'), findsNothing);
      await leave(tester);
    });

    testWidgets('at A1 on 390×844 the closed page is at most one and a third '
        'screens high, the line of what came up with it', (tester) async {
      await open(
        tester,
        who: FakeGrammarLearner(
          own: {'case.accusative': (said: 'a', correct: 'b')},
        ),
      );
      expect(find.text(GrammarScreen.cameUp), findsOneWidget);
      expect(find.byType(NextRuleCard), findsOneWidget);
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      final above = tester.getTopLeft(find.byType(Scrollable).first).dy;
      final page =
          above + position.viewportDimension + position.maxScrollExtent;
      expect(page, lessThanOrEqualTo(844 * 4 / 3));
      await leave(tester);
    });

    testWidgets('what a screen reader hears: a group as "Verben, 1 von 5 '
        'sitzen", open or closed; a tile as its title, its words and its '
        'stage', (tester) async {
      final handle = tester.ensureSemantics();
      final who = FakeGrammarLearner()
        ..practice['conjugation.ending'] = sits
        ..practice['conjugation.stem_change'] = const RulePractice(
          right: 4,
          lately: '1111',
          stage: RuleStage.write,
        );
      await open(tester, who: who);
      const label = 'Verben, 1 von 5 sitzen, Verbs, 1 of 5 mastered';
      var node = find.semantics.byLabel(label);
      expect(node, findsOne);
      var data = node.evaluate().single.getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.flagsCollection.isExpanded.toBoolOrNull(), isFalse);
      // Closed, its words are drawn only: the group's name says it.
      expect(find.semantics.byLabel(RegExp('Verbendungen')), findsNothing);

      tester.semantics.tap(node);
      await run(tester, 700);
      node = find.semantics.byLabel(label);
      expect(node, findsOne);
      data = node.evaluate().single.getSemanticsData();
      expect(data.flagsCollection.isExpanded.toBoolOrNull(), isTrue);
      for (final tile in [
        'Verbendungen, Du wohnst, sitzt, mastered',
        'Verben mit Vokalwechsel, Du fährst, schreiben, write',
        'Modalverben, Ich kann, noch nicht geübt, not practised yet',
        'Trennbare Verben, rufe, an, noch nicht geübt, not practised yet',
      ]) {
        final found = find.semantics.byLabel(tile);
        expect(found, findsOne, reason: tile);
        expect(
          found.evaluate().single.getSemanticsData().flagsCollection.isButton,
          isTrue,
        );
      }
      // A tile opens its rule for a screen reader too.
      tester.semantics.tap(
        find.semantics.byLabel('Verbendungen, Du wohnst, sitzt, mastered'),
      );
      // (The page of the rules behind it is not read, not on the way either.)
      await run(tester, 200);
      expect(flying(tester), isNotNull);
      expect(find.semantics.byLabel(label), findsNothing);
      await run(tester, 600);
      expect(find.byType(GrammarCardView), findsOneWidget);
      expect(find.semantics.byLabel(label), findsNothing);
      handle.dispose();
      await leave(tester);
    });

    testWidgets('without English above A1: the German alone', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, level: CefrLevel.a2);
      expect(find.semantics.byLabel('Fälle, 0 von 5 sitzen'), findsOne);
      handle.dispose();
      await leave(tester);
    });

    testWidgets('the marks of a tile and the dots of its group say the same', (
      tester,
    ) async {
      final who = FakeGrammarLearner()
        ..practice['conjugation.ending'] = sits
        ..practice['conjugation.modal'] = const RulePractice(
          right: 2,
          lately: '11',
        );
      await open(tester, who: who, calm: true);
      await tapGroup(tester, RuleGroup.verbs);
      await tester.pump();
      RuleStanding of(String rule) => tester
          .widget<RuleMarks>(
            find.descendant(of: tileOf(rule), matching: find.byType(RuleMarks)),
          )
          .standing;
      expect(of('conjugation.ending').sits, isTrue);
      expect(of('conjugation.modal').markAt(0), 0.5);
      expect(of('separable.prefix').unmet, isTrue);
      final dots = tester.widget<RuleDots>(
        find.descendant(
          of: groupOf(RuleGroup.verbs),
          matching: find.byType(RuleDots),
        ),
      );
      final group = tester.widget<RuleGroupCard>(groupOf(RuleGroup.verbs));
      expect(dots.rules, [for (final r in group.rules) r.standing]);
      expect(dots.rules.where((r) => r.sits), hasLength(1));
      expect(dots.rules.where((r) => r.unmet), hasLength(3));
      await leave(tester);
    });
  });

  group('a group opens in place', () {
    testWidgets('its words fly from the line into their tiles while the card '
        'grows and the tiles come in; 520 ms', (tester) async {
      await open(tester);
      const verbs = RuleGroup.verbs;
      final closed = tester.getSize(groupOf(verbs));
      var words = wordsOf(tester, verbs);
      expect(words.way.value, 0);
      // Where the first rule's first word stands in the line.
      final from = words.at(0, 0, 0)!, to = words.at(0, 0, 1)!;
      expect(from.size, 16);
      expect(to.size, 21);
      expect((to.base - from.base).distance, greaterThan(20));

      await tapGroup(tester, verbs);
      // From the first frame on its tiles are there, and can be tapped.
      await run(tester, 20);
      expect(tileOf('conjugation.ending'), findsOneWidget);
      var before = 0.0, height = closed.height;
      for (var t = 20; t < 520; t += 50) {
        await run(tester, 50);
        words = wordsOf(tester, verbs);
        final now = words.way.value;
        expect(now, greaterThan(before));
        before = now;
        // The word is on its way, and grows.
        final at = words.at(0, 0, now)!;
        expect(at.size, inInclusiveRange(16, 21));
        // The card grows with it.
        final high = tester.getSize(groupOf(verbs)).height;
        expect(high, greaterThanOrEqualTo(height));
        height = high;
      }
      await run(tester, 60);
      expect(wordsOf(tester, verbs).way.value, 1);
      expect(height, greaterThan(closed.height + 100));
      // Each rule's words stand on its tile.
      final group = tester.widget<RuleGroupCard>(groupOf(verbs));
      final card = tester.getRect(groupOf(verbs));
      for (final (i, rule) in group.rules.indexed) {
        final tile = tester.getRect(tileOf(rule.card.key));
        final word = wordsOf(tester, verbs).at(i, 0, 1)!;
        expect(tile.contains(card.topLeft + word.base), isTrue);
      }
      await leave(tester);
    });

    testWidgets('only one is open: opening another closes the first in the '
        'same movement; a tap on an open one closes it', (tester) async {
      await open(tester);
      RuleGroupCard card(RuleGroup g) => tester.widget(groupOf(g));
      await tapGroup(tester, RuleGroup.verbs);
      await run(tester, 600);
      expect(card(RuleGroup.verbs).open, isTrue);
      await tapGroup(tester, RuleGroup.tenses);
      await run(tester, 200);
      // Both are on their way at once.
      expect(
        wordsOf(tester, RuleGroup.verbs).way.value,
        inExclusiveRange(0, 1),
      );
      expect(
        wordsOf(tester, RuleGroup.tenses).way.value,
        inExclusiveRange(0, 1),
      );
      await run(tester, 800);
      expect(card(RuleGroup.verbs).open, isFalse);
      expect(card(RuleGroup.tenses).open, isTrue);
      expect(find.byType(RuleTile), findsNWidgets(3));
      await tapGroup(tester, RuleGroup.tenses);
      await run(tester, 600);
      expect(card(RuleGroup.tenses).open, isFalse);
      expect(find.byType(RuleTile), findsNothing);
      await leave(tester);
    });

    testWidgets('closed, a tap on its words opens it too', (tester) async {
      await open(tester);
      final box = tester.getRect(groupOf(RuleGroup.verbs));
      await tester.tapAt(box.bottomLeft + const Offset(60, -30));
      await run(tester, 600);
      expect(
        tester.widget<RuleGroupCard>(groupOf(RuleGroup.verbs)).open,
        isTrue,
      );
      await leave(tester);
    });

    testWidgets('a tap while it moves counts: a tile opens its rule', (
      tester,
    ) async {
      await open(tester);
      await tapGroup(tester, RuleGroup.verbs);
      await run(tester, 150);
      expect(
        wordsOf(tester, RuleGroup.verbs).way.value,
        inExclusiveRange(0, 1),
      );
      await tester.tap(tileOf('conjugation.ending'));
      await run(tester, 900);
      expect(find.byType(GrammarCardView), findsOneWidget);
      await leave(tester);
    });

    testWidgets('with reduce motion it is there at once', (tester) async {
      await open(tester, calm: true);
      await tapGroup(tester, RuleGroup.cases);
      await tester.pump();
      expect(wordsOf(tester, RuleGroup.cases).way.value, 1);
      expect(find.byType(RuleTile), findsNWidgets(3));
      expect(tester.getSize(groupOf(RuleGroup.cases)).height, greaterThan(200));
      await leave(tester);
    });

    testWidgets('opened far down, it comes into sight', (tester) async {
      await open(tester, size: const Size(320, 568));
      await tapGroup(tester, RuleGroup.words);
      await run(tester, 1200);
      final group = tester.getRect(groupOf(RuleGroup.words));
      final view = tester.getRect(find.byType(Scrollable).first);
      expect(group.top, greaterThanOrEqualTo(view.top - 1));
      await leave(tester);
    });
  });

  group('a tile becomes its rule', () {
    testWidgets('the rule opens at the state its tile shows; its words fly to '
        'their places in the sentence, which leaves them out meanwhile; '
        'then the stage begins', (tester) async {
      await open(tester);
      await tapGroup(tester, RuleGroup.verbs);
      await run(tester, 600);
      final tile = tester.getRect(tileOf('conjugation.ending'));
      await tester.tap(tileOf('conjugation.ending'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      // The rule's page is there from the start, held, at "Du wohnst".
      var scene = tester.widget<RuleSceneView>(find.byType(RuleSceneView));
      expect(scene.at, 1);
      expect(scene.play, isFalse);
      SentencePainter sentence() =>
          tester
                  .widget<CustomPaint>(
                    find.byWidgetPredicate(
                      (w) => w is CustomPaint && w.painter is SentencePainter,
                    ),
                  )
                  .painter!
              as SentencePainter;
      await run(tester, 30);
      expect(sentence().carried, hasLength(2));

      // Its words: from where they stood on the tile…
      final flight = flying(tester)!;
      expect(flight.tile.pieces.map((p) => p.text), ['Du', 'wohnst']);
      final area = tester.getRect(find.byType(Scrollable).first);
      final from = flight.where(0, 0)!, to = flight.where(0, 1)!;
      expect(tile.contains(area.topLeft + from.at), isTrue);
      expect(from.size, flight.tile.size);
      // …to where they stand in the sentence, as large as it is.
      final standing = flight.sentence()!;
      expect(to.at, standing.at + standing.words.words[0]!.box.topLeft);
      expect(to.size, standing.words.size);
      expect(to.size, greaterThan(from.size));
      expect(
        standing.words.words[1]!.letters.map((l) => l.text).join(),
        'wohnst',
      );

      // The page of the rules is still there behind it, and takes no tap.
      expect(find.byType(RuleGroupCard), findsWidgets);
      await tester.tap(find.text('Zeiten'), warnIfMissed: false);
      await run(tester, 200);
      expect(
        tester.widget<RuleGroupCard>(groupOf(RuleGroup.verbs)).open,
        isTrue,
      );

      // 600 ms: it has landed.
      await run(tester, 450);
      expect(flying(tester), isNull);
      expect(sentence().carried, isEmpty);
      scene = tester.widget<RuleSceneView>(find.byType(RuleSceneView));
      expect(scene.play, isTrue);
      expect(find.byType(RuleGroupCard), findsNothing);
      expect(find.byType(RuleGroupCard, skipOffstage: false), findsWidgets);
      // "Grammatik" has stepped back.
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.ancestor(
                of: find.text('Grammatik'),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity,
        0,
      );
      await leave(tester);
    });

    testWidgets('closing runs it backwards, and the learner is where they '
        'were: the same group open, the list where it was', (tester) async {
      final log = <String>[];
      await open(tester, log: log);
      await tapGroup(tester, RuleGroup.order);
      await run(tester, 1200);
      final was = scrolled(tester);
      expect(was, greaterThan(0));
      final tile = tester.getRect(tileOf('word_order.question'));
      await tester.tap(tileOf('word_order.question'));
      await run(tester, 900);
      expect(find.byType(GrammarCardView), findsOneWidget);

      await tester.binding.handlePopRoute();
      await run(tester, 60);
      // The words fly back, the page of the rules is there again.
      expect(flying(tester), isNotNull);
      expect(find.byType(GrammarCardView), findsOneWidget);
      expect(find.byType(RuleGroupCard), findsWidgets);
      await run(tester, 420);
      expect(find.byType(GrammarCardView), findsNothing);
      expect(flying(tester), isNull);
      expect(scrolled(tester), was);
      expect(
        tester.widget<RuleGroupCard>(groupOf(RuleGroup.order)).open,
        isTrue,
      );
      expect(tester.getRect(tileOf('word_order.question')), tile);
      expect(log, isEmpty);
      // Back once more leaves the page.
      await tester.binding.handlePopRoute();
      expect(log, ['closed']);
      await leave(tester);
    });

    testWidgets('the words are never there twice: while they fly the tile '
        'leaves them out; and its title is back before the page has arrived', (
      tester,
    ) async {
      await open(tester);
      await tapGroup(tester, RuleGroup.verbs);
      await run(tester, 600);
      expect(wordsOf(tester, RuleGroup.verbs).away, -1);
      await tester.tap(tileOf('conjugation.ending'));
      await tester.pump();
      await run(tester, 20);
      expect(flying(tester), isNotNull);
      final verbs = tester.widget<RuleGroupCard>(groupOf(RuleGroup.verbs));
      final its = verbs.rules.indexWhere(
        (r) => r.card.key == 'conjugation.ending',
      );
      expect(wordsOf(tester, RuleGroup.verbs).away, its);
      await run(tester, 900);
      await tester.binding.handlePopRoute();
      await run(tester, 60);
      expect(wordsOf(tester, RuleGroup.verbs).away, its);

      // What lies over the tile goes before it has quite arrived.
      double cover() => tester
          .widgetList<WashCover>(
            find.descendant(
              of: find.byKey(const ValueKey('rule-page')),
              matching: find.byType(WashCover),
            ),
          )
          .first
          .strength;
      expect(cover(), 1);
      var fades = 0;
      for (var t = 60; t < 420; t += 10) {
        await run(tester, 10);
        if (find.byType(GrammarCardView).evaluate().isEmpty) break;
        if (cover() < 1) fades++;
      }
      expect(fades, greaterThan(5));
      await run(tester, 60);
      expect(find.byType(GrammarCardView), findsNothing);
      expect(wordsOf(tester, RuleGroup.verbs).away, -1);
      await leave(tester);
    });

    testWidgets('back while it still opens turns it round', (tester) async {
      await open(tester);
      await tapGroup(tester, RuleGroup.verbs);
      await run(tester, 600);
      await tester.tap(tileOf('conjugation.modal'));
      await run(tester, 150);
      await tester.binding.handlePopRoute();
      await run(tester, 600);
      expect(find.byType(GrammarCardView), findsNothing);
      expect(tileOf('conjugation.modal'), findsOneWidget);
      // And it opens again.
      await tester.tap(tileOf('conjugation.modal'));
      await run(tester, 900);
      expect(find.byType(GrammarCardView), findsOneWidget);
      await leave(tester);
    });

    testWidgets('after a key was pressed the sentence shows other words: only '
        'the page goes back into its tile', (tester) async {
      await open(tester);
      await tapGroup(tester, RuleGroup.verbs);
      await run(tester, 600);
      await tester.tap(tileOf('conjugation.ending'));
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
      expect(
        tester
            .widget<RuleSceneView>(find.byType(RuleSceneView))
            .controller!
            .state,
        3,
      );
      await tester.binding.handlePopRoute();
      await run(tester, 60);
      expect(flying(tester), isNull);
      expect(find.byType(GrammarCardView), findsOneWidget);
      await run(tester, 420);
      expect(find.byType(GrammarCardView), findsNothing);
      await leave(tester);
    });

    testWidgets('with reduce motion the rule is there at once, and gone at '
        'once', (tester) async {
      await open(tester, calm: true);
      await tapGroup(tester, RuleGroup.verbs);
      await tester.pump();
      await tester.tap(tileOf('conjugation.ending'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.byType(GrammarCardView), findsOneWidget);
      expect(flying(tester), isNull);
      expect(find.byType(RuleGroupCard), findsNothing);
      final scene = tester.widget<RuleSceneView>(find.byType(RuleSceneView));
      expect((scene.at, scene.play), (1, true));
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.byType(GrammarCardView), findsNothing);
      expect(tileOf('conjugation.ending'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('every live rule opens at its words: the sentence of its '
        'stage has them where the tile\'s words fly to', (tester) async {
      useSound(sound: FakeUnitSound(canSay: true, tells: true));
      for (final card in cards.cards) {
        final glimpse = RuleGlimpse.of(card.key, card.scene)!;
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
              at: glimpse.state,
              play: false,
              controller: showcase,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(showcase.state, glimpse.state, reason: card.key);
        final words = showcase.wordsAt(glimpse.places)!;
        for (final word in glimpse.words) {
          if (word.state != glimpse.state) continue;
          final standing = words.words[word.place];
          expect(standing, isNotNull, reason: card.key);
          // Its letters, as the sentence draws them (the full stop too).
          expect(
            standing!.letters.map((l) => l.text).join(),
            startsWith(word.text),
            reason: card.key,
          );
        }
        showcase.dispose();
      }
      await leave(tester);
    });
  });

  group('the next rule', () {
    testWidgets('stands on a card of its own, once, with its title and '
        '"Üben"; no tile says it', (tester) async {
      final who = FakeGrammarLearner(done: {'gender.noun'});
      await open(tester, who: who);
      final next = NextRule.of(who, cards: cards, level: TopicLevel.a1).next!;
      expect(next.key, 'conjugation.ending');
      final card = find.byKey(const ValueKey('grammar-next'));
      expect(card, findsOneWidget);
      for (final text in [
        GrammarScreen.nextUp,
        GrammarScreen.nextUpEn,
        next.titleDe,
        'Üben',
      ]) {
        expect(
          find.descendant(of: card, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(find.text(GrammarScreen.nextUp), findsOneWidget);
      expect(tester.widget<NextRuleCard>(card).card.key, next.key);
      await leave(tester);
    });

    testWidgets('plays its scene once, at most four states, and rests on the '
        'last; a tap plays it again', (tester) async {
      await open(tester);
      final next = tester.widget<NextRuleCard>(find.byType(NextRuleCard)).card;
      String shown() =>
          (tester
                      .widget<CustomPaint>(
                        find.descendant(
                          of: find.byType(ScenePlayer),
                          matching: find.byType(CustomPaint),
                        ),
                      )
                      .painter!
                  as StagePainter)
              .pose
              .letters
              .where((l) => l.opacity > 0.99)
              .map((l) => l.text)
              .join(' ');
      final frames = next.scene!.frames;
      final last = frames[frames.length < 4 ? frames.length - 1 : 3];
      final seen = <String>{};
      for (var t = 0; t < 14000; t += 100) {
        await run(tester, 100);
        seen.add(shown());
      }
      // It has been through its states, and stands on the last one.
      expect(seen.length, greaterThan(3));
      expect(tester.hasRunningAnimations, isFalse);
      for (final word in last.words) {
        expect(shown(), contains(word.text), reason: word.text);
      }
      final rest = shown();
      await tester.tap(find.text(GrammarScreen.nextUp));
      await run(tester, 300);
      expect(tester.hasRunningAnimations, isTrue);
      await run(tester, 14000);
      expect(tester.hasRunningAnimations, isFalse);
      expect(shown(), rest);
      await leave(tester);
    });

    testWidgets('with reduce motion its last state stands at once', (
      tester,
    ) async {
      await open(tester, calm: true);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byType(ScenePlayer), findsOneWidget);
      await leave(tester);
    });

    testWidgets('"Üben" starts a round at once; back leads to the rule, then '
        'to the page of the rules', (tester) async {
      await open(tester);
      final next = tester.widget<NextRuleCard>(find.byType(NextRuleCard)).card;
      await tester.tap(
        find.descendant(
          of: find.byType(NextRuleCard),
          matching: find.text('Üben'),
        ),
      );
      await run(tester, 1200);
      final view = tester.widget<GrammarCardView>(find.byType(GrammarCardView));
      expect(view.card.key, next.key);
      expect(view.practiseAtOnce, isTrue);
      expect(find.byType(RuleSceneView), findsNothing);
      expect(find.byType(RuleAskView), findsWidgets);
      await tester.binding.handlePopRoute();
      await run(tester, 1200);
      expect(find.byType(RuleSceneView), findsOneWidget);
      await tester.binding.handlePopRoute();
      await run(tester, 900);
      expect(find.byType(GrammarCardView), findsNothing);
      expect(find.byType(NextRuleCard), findsOneWidget);
      await leave(tester);
    });

    testWidgets('once every rule is done, the rule in trouble stands there; '
        'without one, the card is left out', (tester) async {
      final all = {for (final card in listed(TopicLevel.a1)) card.key};
      final who = FakeGrammarLearner(done: all)
        ..practice['plural.noun'] = const RulePractice(
          right: 1,
          wrong: 2,
          lately: '100',
        );
      await open(tester, who: who);
      expect(
        tester.widget<NextRuleCard>(find.byType(NextRuleCard)).card.key,
        'plural.noun',
      );
      await leave(tester);
      await open(tester, who: FakeGrammarLearner(done: all));
      expect(find.byType(NextRuleCard), findsNothing);
      expect(find.byType(RuleGroupCard), findsWidgets);
      await leave(tester);
    });

    testWidgets('not above A2, nor without the path', (tester) async {
      await open(tester, level: CefrLevel.b1);
      expect(find.byType(NextRuleCard), findsNothing);
      await leave(tester);
      GrammarPath.current = GrammarPath.none;
      await open(tester);
      expect(find.byType(NextRuleCard), findsNothing);
      await leave(tester);
    });
  });

  group('what came up in the learner\'s conversations', () {
    testWidgets('one quiet line with at most two titles; a title opens its '
        'rule', (tester) async {
      final who = FakeGrammarLearner(
        own: {
          for (final key in [
            'case.accusative',
            'plural.noun',
            'word_order.question',
          ])
            key: (said: 'a', correct: 'b'),
        },
      );
      await open(tester, who: who);
      expect(find.text(GrammarScreen.cameUp), findsOneWidget);
      expect(find.text(GrammarScreen.cameUpEn), findsOneWidget);
      final own = [
        for (final card in listed(TopicLevel.a1))
          if (who.own.containsKey(card.key)) card,
      ];
      expect(own, hasLength(3));
      expect(find.byKey(ValueKey('grammar-own-${own[0].key}')), findsOneWidget);
      expect(find.byKey(ValueKey('grammar-own-${own[1].key}')), findsOneWidget);
      expect(find.byKey(ValueKey('grammar-own-${own[2].key}')), findsNothing);
      final title = find.byKey(ValueKey('grammar-own-${own[1].key}'));
      expect(tester.getSize(title).height, greaterThanOrEqualTo(44));
      await tester.tap(title);
      await run(tester, 900);
      expect(
        tester.widget<GrammarCardView>(find.byType(GrammarCardView)).card.key,
        own[1].key,
      );
      await tester.binding.handlePopRoute();
      await run(tester, 600);
      expect(find.byType(GrammarCardView), findsNothing);
      await leave(tester);
    });

    testWidgets('nothing came up: no line', (tester) async {
      await open(tester);
      expect(find.text(GrammarScreen.cameUp), findsNothing);
      await leave(tester);
    });
  });

  group('it fits', () {
    for (final level in [CefrLevel.a0, CefrLevel.a1, CefrLevel.a2]) {
      for (final (size, scale) in [
        (const Size(390, 844), 1.0),
        (const Size(320, 568), 1.0),
        (const Size(320, 568), 1.6),
        (const Size(390, 844), 1.6),
      ]) {
        testWidgets('${level.name} on ${size.width.round()}×'
            '${size.height.round()} at $scale: closed, each group open, and '
            'a rule out of its tile', (tester) async {
          final who = FakeGrammarLearner(
            own: {
              'case.accusative': (said: 'a', correct: 'b'),
              'case.pronoun': (said: 'a', correct: 'b'),
            },
          );
          await open(tester, level: level, who: who, size: size, scale: scale);
          expect(tester.takeException(), isNull);
          final page = tester.getRect(find.byType(AmbientWash));
          void inside(Finder finder, String what) {
            for (final element in finder.evaluate()) {
              final box = tester.getRect(find.byWidget(element.widget));
              expect(box.left, greaterThanOrEqualTo(page.left), reason: what);
              expect(box.right, lessThanOrEqualTo(page.right), reason: what);
            }
          }

          inside(find.byType(NextRuleCard), 'the next rule');
          final groups = [
            for (final g in tester.widgetList<RuleGroupCard>(
              find.byType(RuleGroupCard, skipOffstage: false),
            ))
              g.group,
          ];
          for (final group in groups) {
            await tapGroup(tester, group);
            await run(tester, 1000);
            expect(tester.takeException(), isNull, reason: group.de);
            inside(find.byType(RuleTile), group.de);
            // Every tile has room for its words and its title.
            for (final tile in tester.widgetList<RuleTile>(
              find.byType(RuleTile),
            )) {
              expect(tile.layout.fits, isTrue, reason: tile.rule.card.key);
              expect(
                tile.layout.words!.size,
                inInclusiveRange(14 * scale - 0.01, 21 * scale + 0.01),
              );
            }
          }
          // A rule out of its tile, and back.
          final tile = find.byType(RuleTile).first;
          await tester.ensureVisible(tile);
          await tester.pump(const Duration(milliseconds: 50));
          await tester.tap(tile);
          await run(tester, 900);
          expect(tester.takeException(), isNull);
          expect(find.byType(GrammarCardView), findsOneWidget);
          await tester.binding.handlePopRoute();
          await run(tester, 600);
          expect(tester.takeException(), isNull);
          await leave(tester);
        });
      }
    }
  });

  group('looks', () {
    testWidgets('A1, a group open', (tester) async {
      final who =
          FakeGrammarLearner(
              own: {'case.accusative': (said: 'a', correct: 'b')},
            )
            ..practice['conjugation.ending'] = sits
            ..practice['conjugation.stem_change'] = const RulePractice(
              right: 4,
              lately: '1111',
              stage: RuleStage.write,
            )
            ..practice['gender.noun'] = const RulePractice(
              right: 2,
              lately: '11',
            );
      await open(tester, who: who, calm: true);
      await tapGroup(tester, RuleGroup.verbs);
      await run(tester, 9000);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/rules_a1_open_light.png'),
      );
      await leave(tester);
    });

    testWidgets('A2 dark, on a small phone with large text', (tester) async {
      final who = FakeGrammarLearner()..practice['tense.choice'] = sits;
      await open(
        tester,
        level: CefrLevel.a2,
        who: who,
        calm: true,
        dark: true,
        size: const Size(320, 568),
        scale: 1.6,
      );
      await tapGroup(tester, RuleGroup.tenses);
      await run(tester, 9000);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/rules_a2_open_dark_small_large.png'),
      );
      await leave(tester);
    });

    testWidgets('A0: tiles alone', (tester) async {
      final who = FakeGrammarLearner()
        ..practice['conjugation.sein_haben'] = sits;
      await open(tester, level: CefrLevel.a0, who: who, calm: true);
      await run(tester, 9000);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/rules_a0_light.png'),
      );
      await leave(tester);
    });
  });
}
