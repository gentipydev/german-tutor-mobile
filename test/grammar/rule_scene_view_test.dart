// A rule to press (2026-12-23): it presses one key and waits, then it is the
// learner's; what they press goes into the sentence, and its form comes back
// to its key; nothing under the sentence ever moves; what a screen reader
// gets; how it looks, light, dark and with large text.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase/press_change.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase/showcase_painters.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/laid_text.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/rule_scene_view.dart';

import '../course/fake_sound.dart';
import '../topics/topic_harness.dart';
import 'fake_grammar.dart';
import 'scene_test.dart' as pure;

const _under = Key('under');

final _cards = {for (final c in fixtureStages().cards) c.key: c};

/// The live scene of [rule], or another one, on a page of its own: as high as
/// the page, or ([free]) as high as it likes with something under it.
Future<ShowcaseController> open(
  WidgetTester tester, {
  String? rule,
  RuleScene? scene,
  bool help = true,
  bool play = true,
  bool filled = false,
  bool free = false,
  ThemeData? theme,
  double textScale = 1,
  bool reduceMotion = false,
  Size size = const Size(390, 844),
}) async {
  final controller = ShowcaseController();
  addTearDown(controller.dispose);
  final view = RuleSceneView(
    scene: scene ?? _cards[rule]!.scene!,
    rule: rule,
    help: help,
    play: play,
    filled: filled,
    controller: controller,
  );
  await show(
    tester,
    page(
      free
          ? SingleChildScrollView(
              padding: const EdgeInsets.all(Space.lg),
              child: Column(
                children: [
                  view,
                  const SizedBox(key: _under, height: 10),
                ],
              ),
            )
          : Padding(padding: const EdgeInsets.all(Space.lg), child: view),
    ),
    theme: theme,
    textScale: textScale,
    reduceMotion: reduceMotion,
    size: size,
  );
  return controller;
}

/// The keys, in the order of the states.
final keys = find.byWidgetPredicate(
  (w) =>
      w is Semantics &&
      w.properties.button == true &&
      w.properties.selected != null,
);

/// The state that is shown, or on its way.
int at(WidgetTester tester) => tester
    .widgetList<Semantics>(keys)
    .toList()
    .indexWhere((k) => k.properties.selected!);

T painterOf<T extends CustomPainter>(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<T>()
    .single;

/// How far each key's form has come: 1: it is there.
List<double> forms(WidgetTester tester) => [
  for (final p in tester.widgetList<CustomPaint>(find.byType(CustomPaint)))
    if (p.painter case final KeyWordsPainter key) key.form.value,
];

/// The sentence as it is drawn now.
PressPose pose(WidgetTester tester) {
  final painter = painterOf<SentencePainter>(tester);
  return painter.change.poseAt(painter.progress.value);
}

AirPainter air(WidgetTester tester) => painterOf<AirPainter>(tester);

/// Its letters from left to right, line by line.
String read(PressPose pose) {
  final letters = pose.letters.where((l) => l.opacity > 0.5).toList()
    ..sort((a, b) {
      final down = (a.at.dy / 8).round().compareTo((b.at.dy / 8).round());
      return down != 0 ? down : a.at.dx.compareTo(b.at.dx);
    });
  return letters.map((l) => l.text).join();
}

String bare(String text) => text.replaceAll(' ', '');

void main() {
  testWidgets('it presses one key and waits: for a minute nothing more '
      'happens, except that a ring shows the next key, once', (tester) async {
    final haptics = recordHaptics(tester);
    await open(tester, rule: 'conjugation.ending');
    final seen = <int>[at(tester)];
    var rings = 0, wasRinging = false;
    final presses = <int>[];
    for (var ms = 0; ms < 63000; ms += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      if (at(tester) != seen.last) {
        seen.add(at(tester));
        presses.add(ms);
      }
      final ring = air(tester).ring.isAnimating;
      if (ring && !wasRinging) rings++;
      wasRinging = ring;
    }
    expect(seen, [0, 1]);
    // (160 until it stands, 500 to read, 560 for its form, 1,200, the ring.)
    expect(presses.single, closeTo(2680, 100));
    expect(rings, 2);
    // Its own form is there, the first one's too, and the others wait.
    expect(forms(tester), [1, 1, 0, 0, 0, 0]);
    expect(read(pose(tester)), 'DuwohnstinKöln.');
    // Nobody touched it: nothing is felt.
    expect(haptics, isEmpty);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with two states there is nothing left to show', (tester) async {
    final two = _cards.entries
        .where((c) => c.value.scene!.frames.length == 2)
        .firstOrNull;
    // (The live rules have three states and more: the first two of one.)
    final all = _cards['conjugation.ending']!.scene!;
    await open(
      tester,
      scene: two?.value.scene ?? RuleScene(frames: all.frames.sublist(0, 2)),
    );
    var rings = 0, was = false;
    for (var ms = 0; ms < 12000; ms += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      final ring = air(tester).ring.isAnimating;
      if (ring && !was) rings++;
      was = ring;
    }
    expect(at(tester), 1);
    expect(rings, 1);
    expect(forms(tester), [1, 1]);
  });

  testWidgets('a finger on it makes it the learner\'s: it doesn\'t press '
      'itself any more', (tester) async {
    await open(tester, rule: 'conjugation.ending');
    await frames(tester, 1000);
    // Anywhere on the stage or its keys, and be it only "EN".
    await tester.tap(find.text('EN'));
    await frames(tester, 8000);
    expect(at(tester), 0);
    expect(air(tester).ring.isAnimating, isFalse);
    // The first form has its place all the same.
    expect(forms(tester).first, 1);
  });

  testWidgets('one press: the word flies from its key into the sentence, the '
      'line runs, the ending comes, and the form goes to the key', (
    tester,
  ) async {
    final haptics = recordHaptics(tester);
    await open(tester, rule: 'conjugation.ending');
    await frames(tester, 300);
    await tester.tap(keys.at(1));
    await tester.pump();
    haptics.clear();
    expect(at(tester), 1);
    // It starts at its key.
    await tester.pump(const Duration(milliseconds: 10));
    final key = tester.getRect(keys.at(1));
    final stage = tester.getTopLeft(find.byType(RuleSceneView));
    Offset inAir() {
      final painter = air(tester);
      final p = painter.change.poseAt(painter.progress.value);
      return stage + painter.sentenceAt + p.air.single.tile.center;
    }

    expect(key.inflate(12).contains(inAir()), isTrue);
    // 2.3 s: at a tenth of it what was is gone, and there is no "Du wohne".
    await tester.pump(const Duration(milliseconds: 290));
    expect(read(pose(tester)), 'wohninKöln.');
    expect(pose(tester).lines, isEmpty);
    // It lands at a third.
    await tester.pump(const Duration(milliseconds: 480));
    expect(haptics, ['HapticFeedbackType.lightImpact']);
    expect(read(pose(tester)), 'DuwohninKöln.');
    // Half way the line has arrived, and the ending comes.
    await tester.pump(const Duration(milliseconds: 420));
    expect(pose(tester).lines.single.drawn, greaterThan(0.9));
    await tester.pump(const Duration(milliseconds: 300));
    expect(read(pose(tester)), 'DuwohnstinKöln.');
    expect(haptics.last, 'HapticFeedbackType.selectionClick');
    expect(haptics, hasLength(2));
    expect(forms(tester)[1], 0);
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 280));
    expect(forms(tester)[1], inExclusiveRange(0, 1));
    await frames(tester, 600);
    expect(forms(tester)[1], 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a state shown before is quicker; the key that is shown plays '
      'its change once more', (tester) async {
    await open(tester, rule: 'conjugation.ending');
    await frames(tester, 300);
    Duration lasts() =>
        (painterOf<SentencePainter>(tester).progress as AnimationController)
            .duration!;
    await tester.tap(keys.at(1));
    await tester.pump();
    expect(lasts(), const Duration(milliseconds: 2300));
    await frames(tester, 3200);
    await tester.tap(keys.at(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(at(tester), 1);
    expect(lasts(), const Duration(milliseconds: 1500));
    expect(
      painterOf<SentencePainter>(tester).progress.value,
      closeTo(0.2, .01),
    );
    expect(read(pose(tester)), isNot('DuwohnstinKöln.'));
    await frames(tester, 2000);
    expect(read(pose(tester)), 'DuwohnstinKöln.');
  });

  testWidgets('five keys pressed 110 ms apart: it ends on the last, and all of '
      'them have their form', (tester) async {
    final controller = await open(tester, rule: 'conjugation.ending');
    var told = 0;
    controller.addListener(() => told++);
    await frames(tester, 300);
    for (var i = 1; i <= 5; i++) {
      await tester.tap(keys.at(i));
      await tester.pump(const Duration(milliseconds: 110));
      expect(at(tester), i);
      // What was on its way is there at once.
      expect(forms(tester).sublist(1, i), everyElement(1.0));
    }
    expect(controller.allSeen, isFalse);
    await frames(tester, 3500);
    expect(at(tester), 5);
    expect(forms(tester), everyElement(1.0));
    expect(read(pose(tester)), 'SiewohneninKöln.');
    expect(controller.allSeen, isTrue);
    expect(told, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a key pressed while a word is in the air: its change starts '
      'from the sentence that was on its way', (tester) async {
    await open(tester, rule: 'word_order.verb_second');
    await frames(tester, 300);
    await tester.tap(keys.at(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      pose(tester).air.isNotEmpty || pose(tester).letters.length < 5,
      isTrue,
    );
    await tester.tap(keys.at(2));
    await tester.pump();
    expect(at(tester), 2);
    expect(read(pose(tester)), bare('Heute gehe ich ins Kino.'));
    expect(forms(tester)[1], 1);
    await frames(tester, 3500);
    expect(read(pose(tester)), bare('Ins Kino gehe ich heute.'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap on the stage presses the next key that has no form yet, '
      'until the table of the rule is full', (tester) async {
    final controller = await open(tester, rule: 'conjugation.ending');
    await frames(tester, 300);
    await tester.tap(keys.at(3));
    await frames(tester, 3200);
    final stage = tester.getRect(find.byType(RuleSceneView)).topCenter;
    final order = <int>[];
    for (var i = 0; i < 4; i++) {
      expect(controller.allSeen, isFalse);
      await tester.tapAt(stage + const Offset(0, 60));
      await tester.pump();
      order.add(at(tester));
      await frames(tester, 3200);
    }
    expect(order, [1, 2, 4, 5]);
    expect(controller.allSeen, isTrue);
    // Then on, round and round.
    controller.next();
    await tester.pump();
    expect(at(tester), 0);
    await frames(tester, 3000);
  });

  testWidgets('once all are there the lit letters glow, one key after the '
      'other, once', (tester) async {
    await open(tester, rule: 'gender.noun');
    await frames(tester, 300);
    List<double> glows() => [
      for (final p in tester.widgetList<CustomPaint>(find.byType(CustomPaint)))
        if (p.painter case final KeyWordsPainter key) key.glow.value,
    ];
    final n = _cards['gender.noun']!.scene!.frames.length;
    for (var i = 1; i < n; i++) {
      await tester.tap(keys.at(i));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(glows(), everyElement(0.0));
    while (forms(tester).last < 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 300));
    final now = glows();
    expect(now.first, greaterThan(now.last));
    await frames(tester, 2500);
    expect(glows(), everyElement(1.0));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a learner who knows the rule finds it filled, and nothing plays '
      'by itself', (tester) async {
    await open(tester, rule: 'conjugation.ending', filled: true);
    expect(forms(tester), everyElement(1.0));
    await frames(tester, 9000);
    expect(at(tester), 0);
    expect(air(tester).ringAt, isNull);
    // Its keys work as ever.
    await tester.tap(keys.at(4));
    await frames(tester, 2000);
    expect(read(pose(tester)), 'IhrwohntinKöln.');
  });

  testWidgets('a change seen once lays out no text when it comes again', (
    tester,
  ) async {
    for (final rule in ['conjugation.ending', 'word_order.verb_second']) {
      await open(tester, rule: rule);
      await frames(tester, 300);
      final n = _cards[rule]!.scene!.frames.length;
      Future<int> round() async {
        final before = LaidText.shared.laidOut;
        for (var i = 1; i <= n; i++) {
          await tester.tap(keys.at(i % n));
          await frames(tester, 3200);
        }
        return LaidText.shared.laidOut - before;
      }

      await round();
      await round();
      expect(await round(), 0, reason: rule);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('it waits until its page is shown', (tester) async {
    final scene = _cards['word_order.verb_second']!.scene!;
    await open(tester, scene: scene, play: false);
    await frames(tester, 5000);
    expect(at(tester), 0);
    expect(forms(tester), everyElement(0.0));
    await open(tester, scene: scene);
    await frames(tester, 1400);
    expect(forms(tester).first, 1);
    await frames(tester, 6000);
    expect(at(tester), 1);
  });

  testWidgets('nothing under the sentence moves, whatever it shows', (
    tester,
  ) async {
    for (final MapEntry(key: name, value: scene) in pure.allScenes().entries) {
      await open(tester, scene: scene, free: true);
      final under = tester.getTopLeft(find.byKey(_under));
      final places = [
        for (var i = 0; i < scene.frames.length; i++)
          tester.getRect(keys.at(i)),
      ];
      final buttons = tester.getRect(find.text('EN'));
      for (var i = scene.frames.length - 1; i >= 0; i--) {
        await tester.tap(keys.at(i));
        for (var t = 0; t < 12; t++) {
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.getTopLeft(find.byKey(_under)), under, reason: name);
          expect(tester.getRect(find.text('EN')), buttons, reason: name);
        }
        await frames(tester, 1800);
        for (var k = 0; k < places.length; k++) {
          expect(tester.getRect(keys.at(k)), places[k], reason: name);
        }
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('with reduce motion nothing plays; a key shows its state at '
      'once, and has its form', (tester) async {
    final controller = await open(
      tester,
      rule: 'separable.prefix',
      reduceMotion: true,
    );
    await frames(tester, 6000);
    expect(at(tester), 0);
    expect(forms(tester), [1, 0, 0]);
    await tester.tap(keys.at(1));
    await tester.pump();
    final now = pose(tester);
    expect(now.lines.single.drawn, 1);
    expect(now.letters.every((l) => l.opacity == 1), isTrue);
    expect(read(now), bare(_cards['separable.prefix']!.scene!.frames[1].text));
    expect(forms(tester), [1, 1, 0]);
    expect(air(tester).falling, isEmpty);
    await tester.tapAt(
      tester.getRect(find.byType(RuleSceneView)).topCenter +
          const Offset(0, 60),
    );
    await tester.pump();
    expect(at(tester), 2);
    expect(controller.allSeen, isTrue);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a screen reader hears the sentence, then why, then English; a '
      'key says its word, and once pressed its sentence', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, rule: 'conjugation.ending', reduceMotion: true);
    const first =
        'Ich wohne in Köln. ich: -e ich takes -e “I live in Cologne.”';
    expect(find.bySemanticsLabel(first), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel(first)),
      isSemantics(isLiveRegion: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('du')),
      isSemantics(isButton: true, isSelected: false, hasTapAction: true),
    );
    // In this order: the sentence, English, the keys.
    expect(
      [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          node.label,
      ],
      [
        first,
        'Englisch zeigen, Show the English',
        'ich. Ich wohne in Köln.',
        'du',
        'er, sie',
        'wir',
        'ihr',
        'sie, Sie',
      ],
    );
    // (The picture says nothing.)
    await tester.tap(find.bySemanticsLabel('du'));
    await tester.pump();
    expect(
      find.bySemanticsLabel(
        'Du wohnst in Köln. du: -st du takes -st “You live in Cologne.”',
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(first), findsNothing);
    expect(
      tester.getSemantics(find.bySemanticsLabel('du. Du wohnst in Köln.')),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );
    handle.dispose();
  });

  testWidgets('a key that asks something keeps its mark', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, rule: 'word_order.question', reduceMotion: true);
    await tester.tap(find.bySemanticsLabel('Wann?'));
    await tester.pump();
    expect(find.bySemanticsLabel('Wann? Wann kommst du?'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('English is behind "EN": what it means, then why; off again as '
      'the page opens, and nothing moves for it', (tester) async {
    await open(tester, rule: 'conjugation.ending');
    await frames(tester, 1000);
    expect(find.text('ich: -\u2060e'), findsOneWidget);
    expect(find.textContaining('Cologne'), findsNothing);
    final keysAt = tester.getRect(keys.first);
    await tester.tap(find.text('EN'));
    await frames(tester, 600);
    expect(find.text('“I live in Cologne.”'), findsOneWidget);
    expect(find.text('ich takes -\u2060e'), findsOneWidget);
    expect(find.text('ich: -\u2060e'), findsNothing);
    expect(tester.getRect(keys.first), keysAt);
    // It stays on for the next one.
    await tester.tap(keys.at(1));
    await frames(tester, 3200);
    expect(find.text('“You live in Cologne.”'), findsOneWidget);
    await tester.tap(find.text('EN'));
    await frames(tester, 600);
    expect(find.text('du: -\u2060st'), findsOneWidget);
    expect(find.textContaining('Cologne'), findsNothing);
    await tester.tap(find.text('EN'));
    await frames(tester, 600);
    await tester.pumpWidget(const SizedBox());
    await open(tester, rule: 'conjugation.ending');
    await frames(tester, 1000);
    expect(find.textContaining('Cologne'), findsNothing);
  });

  testWidgets('without help there is no English, and no button for it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester, scene: pure.scene('a2_dative'), help: false);
    await frames(tester, 1000);
    expect(find.text('EN'), findsNothing);
    expect(find.textContaining('dative'), findsNothing);
    expect(find.textContaining('“'), findsNothing);
    expect(find.text('mit + Dativ: aus der wird dem.'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('dative|“')), findsNothing);
    handle.dispose();
  });

  testWidgets('the speaker says the sentence that stands there; a second tap, '
      'another key and leaving the page stop it', (tester) async {
    final sound = useSound(sound: FakeUnitSound(canSay: true));
    final controller = await open(tester, rule: 'conjugation.ending');
    await frames(tester, 300);
    final speaker = find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          w.properties.attributedLabel?.string ==
              'Satz anhören, Listen to the sentence',
    );
    await tester.tap(speaker);
    await tester.pump();
    expect(sound.played, ['Ich wohne in Köln.']);
    expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
    await tester.tap(speaker);
    await tester.pump();
    expect(sound.playing.value, isNull);
    expect(sound.stops, 1);
    // Heard to its end.
    await tester.tap(speaker);
    await frames(tester, 700);
    expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);
    expect(sound.stops, 1);
    // Another key: its sentence isn't the one that is said.
    await tester.tap(speaker);
    await tester.pump();
    await tester.tap(keys.at(1));
    await tester.pump();
    expect(sound.playing.value, isNull);
    await frames(tester, 3000);
    await tester.tap(speaker);
    await tester.pump();
    expect(sound.played.last, 'Du wohnst in Köln.');
    // On to the exercises. (In a moment: a page is left within a build, too.)
    controller.leave();
    await tester.pump();
    expect(sound.playing.value, isNull);
    await tester.tap(speaker);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    expect(sound.playing.value, isNull);
  });

  testWidgets('without a voice there is no speaker', (tester) async {
    useSound();
    await open(tester, rule: 'conjugation.ending');
    expect(find.byIcon(Icons.volume_up_outlined), findsNothing);
  });

  testWidgets('every scene of the catalog fits a small phone at large text', (
    tester,
  ) async {
    for (final scene in pure.allScenes().values) {
      await open(
        tester,
        scene: scene,
        size: const Size(360, 640),
        textScale: 1.6,
        reduceMotion: true,
      );
      for (var i = 0; i < scene.frames.length; i++) {
        await tester.ensureVisible(keys.at(i));
        await tester.pump();
        await tester.tap(keys.at(i));
        await tester.pump();
        expect(at(tester), i);
        expect(tester.takeException(), isNull, reason: scene.frames[i].text);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('where the keys scroll, a tap on the stage brings the next one '
      'into view', (tester) async {
    await open(
      tester,
      rule: 'conjugation.ending',
      size: const Size(320, 480),
      textScale: 1.6,
    );
    await frames(tester, 300);
    final stage = tester.getRect(find.byType(RuleSceneView));
    for (var i = 0; i < 5; i++) {
      await tester.tapAt(stage.topCenter + const Offset(0, 20));
      await frames(tester, 3200);
      final key = tester.getRect(keys.at(at(tester)));
      expect(key.top, greaterThanOrEqualTo(stage.top));
      expect(key.bottom, lessThanOrEqualTo(stage.bottom + 0.5));
    }
    expect(at(tester), 5);
  });

  for (final (name, rule, key, theme, scale) in [
    ('place_light', 'word_order.verb_second', 1, AppTheme.light, 1.0),
    ('light_dark', 'conjugation.ending', 1, AppTheme.dark, 1.0),
    ('link_light', 'case.accusative', 0, AppTheme.light, 1.0),
    ('bracket_light', 'separable.prefix', 1, AppTheme.light, 1.0),
    ('article_dark', 'gender.noun', 1, AppTheme.dark, 1.0),
    ('bracket_light_large', 'separable.prefix', 1, AppTheme.light, 1.6),
  ]) {
    testWidgets('looks: $name', (tester) async {
      await open(
        tester,
        rule: rule,
        theme: theme,
        textScale: scale,
        size: Size(390, scale > 1 ? 760 : 700),
      );
      await tester.tap(keys.at(key));
      await frames(tester, 3400);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/scene_$name.png'),
      );
    });
  }

  testWidgets('looks: on its way, a word in the air', (tester) async {
    await open(
      tester,
      rule: 'word_order.verb_second',
      size: const Size(390, 700),
    );
    await frames(tester, 300);
    await tester.tap(keys.at(2));
    await tester.pump();
    await frames(tester, 400);
    await expectLater(
      find.byType(AmbientWash),
      matchesGoldenFile('goldens/scene_trading_light.png'),
    );
    await frames(tester, 3000);
  });

  testWidgets('looks: filled, the table of the rule', (tester) async {
    await open(
      tester,
      rule: 'conjugation.ending',
      filled: true,
      size: const Size(390, 700),
    );
    await tester.tap(keys.at(5));
    await frames(tester, 2000);
    await expectLater(
      find.byType(AmbientWash),
      matchesGoldenFile('goldens/scene_filled_light.png'),
    );
  });
}
