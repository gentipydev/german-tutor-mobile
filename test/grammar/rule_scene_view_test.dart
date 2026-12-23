// A rule to play with (2026-12-21): it plays through once, then it is the
// learner's; nothing under it ever moves; what a screen reader gets; how it
// looks, light, dark and with large text.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/laid_text.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/rule_scene_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_painter.dart';

import '../topics/topic_harness.dart';
import 'scene_test.dart' as pure;

const _under = Key('under');

Future<void> open(
  WidgetTester tester,
  RuleScene scene, {
  bool help = true,
  bool play = true,
  ThemeData? theme,
  double textScale = 1,
  bool reduceMotion = false,
  Size size = const Size(390, 844),
}) => show(
  tester,
  page(
    SingleChildScrollView(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        children: [
          RuleSceneView(scene: scene, help: help, play: play),
          const SizedBox(key: _under, height: 10),
        ],
      ),
    ),
  ),
  theme: theme,
  textScale: textScale,
  reduceMotion: reduceMotion,
  size: size,
);

/// The chip that is lit.
String lit(WidgetTester tester) => tester
    .widgetList<AnswerChip>(find.byType(AnswerChip))
    .singleWhere((c) => c.selected)
    .text;

StagePainter painterOf(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<StagePainter>()
    .single;

void main() {
  testWidgets('it plays through once and rests on its last state', (
    tester,
  ) async {
    final scene = pure.scene('a1_accusative');
    await open(tester, scene);
    final seen = <String>[lit(tester)];
    for (var i = 0; i < 260; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (lit(tester) != seen.last) seen.add(lit(tester));
    }
    expect(seen, [for (final f in scene.frames) f.chip]);
    // Nothing goes on after that.
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap makes it the learner\'s: it stops playing by itself', (
    tester,
  ) async {
    await open(tester, pure.scene('a0_ending'));
    await frames(tester, 400);
    await tester.tap(find.text('wir'));
    await tester.pump();
    expect(lit(tester), 'wir');
    await frames(tester, 6000);
    expect(lit(tester), 'wir');
    // Another one in the middle of a change: no jump, no error.
    await tester.tap(find.text('du'));
    await frames(tester, 300);
    await tester.tap(find.text('ihr'));
    await frames(tester, 300);
    await tester.tap(find.text('ich'));
    await frames(tester, 2500);
    expect(lit(tester), 'ich');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap in the middle: the words go on from where they are', (
    tester,
  ) async {
    await open(tester, pure.scene('a1_verb_second'), play: false);
    await tester.tap(find.text('Heute'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final was = painterOf(tester).pose.flying;
    expect(was, hasLength(2));
    await tester.tap(find.text('Ich'));
    await tester.pump();
    final now = painterOf(tester).pose.flying;
    expect(now, hasLength(2));
    for (final f in was) {
      final same = now.singleWhere(
        (o) => o.letters.first.word == f.letters.first.word,
      );
      expect((same.tile.topLeft - f.tile.topLeft).distance, lessThan(0.5));
      expect(same.solid, closeTo(f.solid, 0.05));
    }
    await frames(tester, 2000);
    expect(painterOf(tester).pose.flying, isEmpty);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a change seen once lays out no text when it comes again', (
    tester,
  ) async {
    await open(tester, pure.scene('a1_verb_second'), play: false);
    Future<int> thereAndBack() async {
      final before = LaidText.shared.laidOut;
      for (final chip in ['Heute', 'Ich']) {
        await tester.tap(find.widgetWithText(AnswerChip, chip));
        await frames(tester, 2000);
      }
      return LaidText.shared.laidOut - before;
    }

    await thereAndBack();
    expect(await thereAndBack(), 0);
  });

  testWidgets('it waits until its page is shown', (tester) async {
    final scene = pure.scene('a1_verb_second');
    await open(tester, scene, play: false);
    await frames(tester, 5000);
    expect(lit(tester), 'Ich');
    expect(painterOf(tester).pose.marks, isEmpty);
    await open(tester, scene);
    await frames(tester, 1000);
    expect(painterOf(tester).pose.marks, isNotEmpty);
    await frames(tester, 6000);
    expect(lit(tester), 'Heute');
  });

  testWidgets('nothing under it moves, whatever it shows', (tester) async {
    for (final scene in pure.allScenes().values) {
      await open(tester, scene);
      final at = tester.getTopLeft(find.byKey(_under));
      for (final f in scene.frames) {
        await tester.tap(find.widgetWithText(AnswerChip, f.chip));
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.getTopLeft(find.byKey(_under)), at);
        }
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('with reduce motion it doesn\'t play; a chip shows its state', (
    tester,
  ) async {
    await open(tester, pure.scene('a1_separable'), reduceMotion: true);
    await frames(tester, 6000);
    expect(lit(tester), 'anrufen');
    await tester.tap(find.text('ich'));
    await tester.pump();
    final pose = painterOf(tester).pose;
    expect(pose.lines.single.drawn, 1);
    expect(pose.letters.every((l) => l.opacity == 1), isTrue);
    expect(pose.letters.map((l) => l.text).join(), 'Ichrufedichmorgenan.');
  });

  testWidgets('a screen reader hears the sentence, then why, then English', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester, pure.scene('a1_accusative'), reduceMotion: true);
    expect(find.bySemanticsLabel('Ich sehe den Hund.'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Im Akkusativ wird aus der den.'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('“I see the dog.”'), findsOneWidget);
    // Another state's words aren't read.
    expect(find.bySemanticsLabel('“I see the cat.”'), findsNothing);
    expect(
      tester.getSemantics(find.bySemanticsLabel('die Katze')),
      isSemantics(isButton: true, isSelected: false, hasTapAction: true),
    );
    await tester.tap(find.bySemanticsLabel('die Katze'));
    await tester.pump();
    expect(find.bySemanticsLabel('Ich sehe die Katze.'), findsOneWidget);
    expect(find.bySemanticsLabel('“I see the cat.”'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('without help there is no English', (tester) async {
    await open(tester, pure.scene('a2_dative'), help: false);
    expect(find.textContaining('dative'), findsNothing);
    expect(find.textContaining('“'), findsNothing);
    expect(find.text('mit + Dativ: aus der wird dem.'), findsOneWidget);
  });

  testWidgets('every scene fits a small phone at large text', (tester) async {
    for (final scene in pure.allScenes().values) {
      await open(
        tester,
        scene,
        size: const Size(360, 640),
        textScale: 1.6,
        reduceMotion: true,
      );
      for (final f in scene.frames) {
        await tester.tap(find.widgetWithText(AnswerChip, f.chip));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: f.text);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final (name, scene, chip, theme, scale) in [
    ('place_light', 'a1_verb_second', 'Heute', AppTheme.light, 1.0),
    ('light_dark', 'a0_ending', 'du', AppTheme.dark, 1.0),
    ('link_light', 'a1_accusative', 'der Hund', AppTheme.light, 1.0),
    ('bracket_light', 'a1_separable', 'ich', AppTheme.light, 1.0),
    ('article_dark', 'a1_article', 'die', AppTheme.dark, 1.0),
    ('bracket_light_large', 'a1_separable', 'ich', AppTheme.light, 1.6),
  ]) {
    testWidgets('looks: $name', (tester) async {
      await open(
        tester,
        pure.scene(scene),
        theme: theme,
        textScale: scale,
        size: Size(390, scale > 1 ? 600 : 420),
      );
      await tester.tap(find.widgetWithText(AnswerChip, chip));
      await frames(tester, 3000);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/scene_$name.png'),
      );
    });
  }

  testWidgets('looks: half way, two words trading places', (tester) async {
    await open(
      tester,
      pure.scene('a1_verb_second'),
      size: const Size(390, 420),
    );
    await tester.tap(find.text('Heute'));
    await tester.pump();
    await frames(tester, 250);
    await expectLater(
      find.byType(AmbientWash),
      matchesGoldenFile('goldens/scene_trading_light.png'),
    );
  });
}
