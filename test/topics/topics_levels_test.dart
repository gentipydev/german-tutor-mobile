import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';

import 'fake_topics.dart';
import 'topic_harness.dart';

/// The topics page's levels. Since the polish of 2026-12-17 it shows the
/// learner's own level alone (its four cards): another level is a change of
/// level, in the settings. A finished topic has its check, no score; a
/// preparation's Fertig takes its topic to a call.
///
/// (Round 2's "Andere Stufen", its level chips and the line "Alle vier
/// Themen mit 80 % oder mehr · Weiter mit B1" are gone: their tests here
/// were rewritten into what the page does now, or removed.)
void main() {
  late LevelTopics source;
  late List<Topic> discussed;

  Future<TopicStore> open(
    WidgetTester tester, {
    CefrLevel? level,
    bool help = false,
    Map<String, Json> progress = const {},
    double textScale = 1,
    TopicStore? store,
  }) async {
    if (store == null) {
      source = LevelTopics(help: help)..progress.addAll(progress);
      store = TopicStore(source, ownerId: 'mia');
      addTearDown(store.dispose);
      discussed = [];
    }
    await show(
      tester,
      TopicsScreen(
        store: store,
        onClose: () {},
        level: level,
        tutorName: 'Emma',
        onDiscuss: discussed.add,
        random: math.Random(1),
      ),
      textScale: textScale,
    );
    await frames(tester, 2400);
    return store;
  }

  List<String> titlesAt(String level) => [
    for (final t in LevelTopics.all)
      if (t['level'] == level) t['title_de'] as String,
  ];

  /// The page shows [level]'s four cards and no other level's.
  void expectOnly(String level) {
    expect(find.byType(TopicCard), findsNWidgets(4));
    for (final other in LevelTopics.levels) {
      for (final title in titlesAt(other)) {
        expect(
          find.text(title),
          other == level ? findsOneWidget : findsNothing,
          reason: '$title ($other) on the page of $level',
        );
      }
    }
  }

  // (Was: 'their own level first, then "Andere Stufen" with the next one
  // up'.)
  testWidgets('their own level alone: its four cards under its name, nothing '
      'of another level, no "Andere Stufen"', (tester) async {
    await open(tester, level: CefrLevel.a2);
    final own = tester.getRect(find.text(TopicsScreen.ownLevel(TopicLevel.a2)));
    expectOnly('A2');
    for (final title in titlesAt('A2')) {
      expect(tester.getRect(find.text(title)).top, greaterThan(own.bottom));
    }
    expect(find.text('Andere Stufen'), findsNothing);
    expect(find.text('Other levels'), findsNothing);
    // No level to pick: no chips at all.
    expect(find.byType(AnswerChip), findsNothing);
    for (final level in TopicLevel.values) {
      expect(find.text(level.code), findsNothing);
    }
  });

  // (Was: 'a level picked in "Andere Stufen" shows its four'. Another level
  // is a change of the learner's level now.)
  testWidgets('a change of level shows that level\'s four', (tester) async {
    final store = await open(tester, level: CefrLevel.a2);
    expectOnly('A2');
    await open(tester, level: CefrLevel.b2, store: store);
    expect(find.text(TopicsScreen.ownLevel(TopicLevel.b2)), findsOneWidget);
    expect(find.text(TopicsScreen.ownLevel(TopicLevel.a2)), findsNothing);
    expectOnly('B2');
  });

  // (Was: 'C1+ is C1; C2 comes next'.)
  testWidgets('C1+ is C1: its four', (tester) async {
    await open(tester, level: CefrLevel.c1);
    expect(find.text(TopicsScreen.ownLevel(TopicLevel.c1)), findsOneWidget);
    expectOnly('C1');
  });

  // (Was: 'a level not known yet: A1, then A2'.)
  testWidgets('a level not known yet: A1', (tester) async {
    await open(tester);
    expect(find.text(TopicsScreen.ownLevel(TopicLevel.a1)), findsOneWidget);
    expectOnly('A1');
  });

  // (Was: 'all four of theirs at 80 % or more: a quiet line suggests the
  // next level, and leads there', and 'one below 80 %: no line'. There is
  // no such line any more, whatever the results.)
  testWidgets('all four of theirs finished, each at 80 % or more: four '
      'checks, and no word about the next level', (tester) async {
    final a1 = [
      for (final t in LevelTopics.all)
        if (t['level'] == 'A1') t['id'] as String,
    ];
    await open(
      tester,
      level: CefrLevel.a1,
      progress: {
        for (final (i, id) in a1.indexed)
          id: progressJson(i == 0 ? 12 : 13, 10), // 12/14 = 86 %
      },
    );
    expectOnly('A1');
    expect(find.byType(TopicCheck), findsNWidgets(4));
    expect(find.textContaining('80'), findsNothing);
    expect(find.textContaining('Weiter mit'), findsNothing);
    expect(find.byType(TextButton), findsNothing);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);
  });

  // (Was: 'done topics keep their best on their cards, in any level'.)
  testWidgets('a finished topic of theirs has its check and no score; one of '
      'another level doesn\'t show', (tester) async {
    final a2 = LevelTopics.all.firstWhere((t) => t['level'] == 'A2');
    final a1 = LevelTopics.all.firstWhere((t) => t['level'] == 'A1');
    await open(
      tester,
      level: CefrLevel.a2,
      progress: {
        a2['id'] as String: progressJson(10, 9, total: 11),
        a1['id'] as String: progressJson(14, 14),
      },
    );
    expect(find.text('10/11'), findsNothing);
    expect(find.textContaining(RegExp(r'\d+\s*/\s*\d+')), findsNothing);
    expect(find.text(a1['title_de'] as String), findsNothing);
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text(a2['title_de'] as String),
          matching: find.byType(TopicCard),
        ),
        matching: find.byType(TopicCheck),
      ),
      findsOneWidget,
    );
    expect(find.byType(TopicCheck), findsOneWidget);
  });

  // (The A0 cards were reached through "Andere Stufen": now each learner
  // sees their own level's.)
  testWidgets('English help: an A0 topic always; a preparation never', (
    tester,
  ) async {
    // Its English title under an A0 card, though the help is off…
    await open(tester, level: CefrLevel.a0);
    final a0 = LevelTopics.all.firstWhere((t) => t['level'] == 'A0');
    expect(find.text(a0['title_en'] as String), findsOneWidget);
    // … and none under a B1–C2 one, though the help is on.
    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester, level: CefrLevel.b2, help: true);
    final b2 = LevelTopics.all.firstWhere((t) => t['level'] == 'B2');
    expect(find.text(b2['title_de'] as String), findsOneWidget);
    expect(find.text(b2['title_en'] as String), findsNothing);
  });

  testWidgets('at large text: one column, nothing overflows', (tester) async {
    await open(tester, level: CefrLevel.b1, textScale: 2);
    expect(tester.takeException(), isNull);
    final cards = find.byType(TopicCard);
    final a = tester.getRect(cards.at(0));
    final b = tester.getRect(cards.at(1));
    expect(b.top, greaterThan(a.bottom - 1));
  });

  testWidgets('a preparation\'s Fertig: "Diskutier es live mit Emma" takes '
      'the topic to a call, the go sent first', (tester) async {
    await open(tester, level: CefrLevel.b1);
    final b1 = LevelTopics.all.firstWhere((t) => t['level'] == 'B1');
    await tester.tap(find.text(b1['title_de'] as String));
    await tester.pump();
    await frames(tester, 1600);
    // On through every step, skipping, to Fertig.
    final steps = (b1['steps'] as List).length;
    for (var i = 0; i < steps; i++) {
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PageView)),
      );
      for (var m = 0; m < 10; m++) {
        await gesture.moveBy(const Offset(-30, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pump();
      await frames(tester, 800);
    }
    expect(find.byType(FinishView), findsOneWidget);
    expect(find.text(FinishView.discussLabel('Emma')), findsOneWidget);
    expect(find.text('Ausdrücke aus diesem Thema'), findsOneWidget);
    final expressions = TopicDetail.fromJson({
      ...b1,
      'help': false,
      'saved': <String>[],
    }).expressions;
    await tester.dragUntilVisible(
      find.text(expressions.last.de),
      find.byType(ListView),
      const Offset(0, -200),
    );
    expect(find.text(expressions.last.de), findsWidgets);
    await tester.dragUntilVisible(
      find.text(FinishView.discussLabel('Emma')),
      find.byType(ListView),
      const Offset(0, 200),
    );
    await tester.tap(find.text(FinishView.discussLabel('Emma')));
    await tester.pump();
    expect(discussed.single.id, b1['id']);
    expect(source.finished.single.$1, b1['id']);
  });
}
