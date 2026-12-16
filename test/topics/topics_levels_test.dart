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

/// Round 2's page: the learner's own level first (four cards), then
/// "Andere Stufen", one level at a time; the next level suggested once all
/// four of theirs have a best of 80 % or more; a preparation's Fertig takes
/// its topic to a call.
void main() {
  late LevelTopics source;
  late List<Topic> discussed;

  Future<void> open(
    WidgetTester tester, {
    CefrLevel? level,
    bool help = false,
    Map<String, Json> progress = const {},
    double textScale = 1,
  }) async {
    source = LevelTopics(help: help)..progress.addAll(progress);
    final store = TopicStore(source, ownerId: 'mia');
    addTearDown(store.dispose);
    discussed = [];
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
  }

  List<String> titlesAt(String level) => [
    for (final t in LevelTopics.all)
      if (t['level'] == level) t['title_de'] as String,
  ];

  double topOf(WidgetTester tester, String text) =>
      tester.getRect(find.text(text).first).top;

  AnswerChip chip(WidgetTester tester, String code) =>
      tester.widget<AnswerChip>(find.widgetWithText(AnswerChip, code));

  testWidgets('their own level first, then "Andere Stufen" with the next one '
      'up', (tester) async {
    await open(tester, level: CefrLevel.a2);
    final own = topOf(tester, TopicsScreen.ownLevel(TopicLevel.a2));
    final others = topOf(tester, TopicsScreen.otherLevels);
    for (final title in titlesAt('A2')) {
      expect(topOf(tester, title), inInclusiveRange(own, others));
    }
    // Every other level offered, A2's own left out; B1 to start with.
    for (final code in ['A0', 'A1', 'B1', 'B2', 'C1', 'C2']) {
      expect(find.widgetWithText(AnswerChip, code), findsOneWidget);
    }
    expect(find.widgetWithText(AnswerChip, 'A2'), findsNothing);
    expect(chip(tester, 'B1').selected, isTrue);
    await tester.ensureVisible(find.text(titlesAt('B1').last));
    for (final title in titlesAt('B1')) {
      expect(find.text(title), findsOneWidget);
      expect(
        topOf(tester, title),
        greaterThan(topOf(tester, TopicsScreen.otherLevels)),
      );
    }
    expect(find.text(titlesAt('A1').first), findsNothing);
  });

  testWidgets('a level picked in "Andere Stufen" shows its four', (
    tester,
  ) async {
    await open(tester, level: CefrLevel.a2);
    await tester.ensureVisible(find.widgetWithText(AnswerChip, 'C1'));
    await tester.tap(find.widgetWithText(AnswerChip, 'C1'));
    await tester.pump();
    await frames(tester, 1200);
    expect(chip(tester, 'C1').selected, isTrue);
    for (final title in titlesAt('C1')) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.text(titlesAt('B1').first), findsNothing);
  });

  testWidgets('C1+ is C1; C2 comes next', (tester) async {
    await open(tester, level: CefrLevel.c1);
    expect(find.text(TopicsScreen.ownLevel(TopicLevel.c1)), findsOneWidget);
    expect(chip(tester, 'C2').selected, isTrue);
  });

  testWidgets('a level not known yet: A1, then A2', (tester) async {
    await open(tester);
    expect(find.text(TopicsScreen.ownLevel(TopicLevel.a1)), findsOneWidget);
    expect(chip(tester, 'A2').selected, isTrue);
  });

  testWidgets('all four of theirs at 80 % or more: a quiet line suggests the '
      'next level, and leads there', (tester) async {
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
    expect(find.text(TopicsScreen.nextLevelLine), findsOneWidget);
    // The level picked in "Andere Stufen" first, to see it change.
    await tester.ensureVisible(find.widgetWithText(AnswerChip, 'B2'));
    await tester.tap(find.widgetWithText(AnswerChip, 'B2'));
    await tester.pump();
    await frames(tester, 800);
    await tester.ensureVisible(
      find.text(TopicsScreen.nextLevelButton(TopicLevel.a2)),
    );
    await tester.tap(find.text(TopicsScreen.nextLevelButton(TopicLevel.a2)));
    await tester.pump();
    await frames(tester, 1200);
    expect(chip(tester, 'A2').selected, isTrue);
    expect(find.text(titlesAt('A2').first), findsOneWidget);
  });

  testWidgets('one below 80 %: no line', (tester) async {
    final a1 = [
      for (final t in LevelTopics.all)
        if (t['level'] == 'A1') t['id'] as String,
    ];
    await open(
      tester,
      level: CefrLevel.a1,
      progress: {
        for (final (i, id) in a1.indexed)
          id: progressJson(i == 0 ? 11 : 14, 10), // 11/14 = 79 %
      },
    );
    expect(find.text(TopicsScreen.nextLevelLine), findsNothing);
  });

  testWidgets('done topics keep their best on their cards, in any level', (
    tester,
  ) async {
    final b1 = LevelTopics.all.firstWhere((t) => t['level'] == 'B1');
    await open(
      tester,
      level: CefrLevel.a2,
      progress: {b1['id'] as String: progressJson(10, 9, total: 11)},
    );
    await tester.ensureVisible(find.text(b1['title_de'] as String));
    expect(find.text('10/11'), findsOneWidget);
  });

  testWidgets('English help: an A0 topic always; a preparation never', (
    tester,
  ) async {
    await open(tester, level: CefrLevel.b2, help: true);
    // Its English title under an A0 card, though a B2 learner gets none…
    await tester.ensureVisible(find.widgetWithText(AnswerChip, 'A0'));
    await tester.tap(find.widgetWithText(AnswerChip, 'A0'));
    await tester.pump();
    await frames(tester, 1200);
    final a0 = LevelTopics.all.firstWhere((t) => t['level'] == 'A0');
    await tester.ensureVisible(find.text(a0['title_de'] as String));
    expect(find.text(a0['title_en'] as String), findsOneWidget);
    // … and none under a B1–C2 one, though the help is on.
    final b2 = LevelTopics.all.firstWhere((t) => t['level'] == 'B2');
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
