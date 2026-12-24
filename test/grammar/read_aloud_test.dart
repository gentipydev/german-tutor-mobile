// In a round every finished sentence can be read out by itself (2026-12-23): a
// small speaker in the header turns that on and off. The page waits for the
// voice, and the voice stops when the learner goes on.
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/round_line.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/said_sentence.dart';
import 'package:german_tutor_mobile/widgets/grammar/read_aloud_switch.dart';
import 'package:german_tutor_mobile/widgets/grammar/round_end.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';

import '../course/course_harness.dart' hide marks;
import '../course/fake_sound.dart';
import '../exercise/exercise_kinds.dart';
import '../topics/topic_harness.dart';
import 'own_practice.dart' show item;
import 'round_test.dart' show asked, begin, gaps, mixed, next;

const _frame = Duration(milliseconds: 20);

/// The switch, as a finger finds it.
Finder turner() => find
    .descendant(
      of: find.byType(ReadAloudSwitch),
      matching: find.byType(CornerButton),
    )
    .hitTestable();

bool? turnedOn(WidgetTester tester) =>
    tester.widget<CornerButton>(turner()).toggled;

Finder speaker() => find.byType(SentenceSpeaker).hitTestable();

/// Answers what is asked and waits until its sentence stands, a frame at a
/// time.
Future<void> stand(WidgetTester tester, {bool wrong = false}) async {
  await answer(tester, asked(tester), wrong: wrong);
  for (var t = 0; speaker().evaluate().isEmpty; t += 10) {
    expect(t, lessThan(6000), reason: 'no speaker');
    await tester.pump(const Duration(milliseconds: 10));
  }
}

void main() {
  group('the switch', () {
    testWidgets('stands in the header only where the phone has a voice', (
      tester,
    ) async {
      useSound();
      await begin(tester, gaps());
      expect(find.byType(ReadAloudSwitch), findsNothing);
      final dots = tester.getRect(find.byType(ProgressDots));
      expect(dots.right, closeTo(390 - 24, 0.5));
      await tester.pumpWidget(const SizedBox());

      useSound(sound: FakeUnitSound(canSay: true));
      useReadAloud();
      await begin(tester, gaps());
      expect(turner(), findsOneWidget);
      expect(tester.getSize(turner()), const Size(48, 48));
      final icon = tester.getRect(find.byIcon(Icons.volume_off_outlined));
      final title = tester.getRect(find.text('Akkusativ'));
      expect(icon.right, closeTo(390 - 24, 0.5));
      expect(icon.center.dy, closeTo(title.center.dy, 0.5));
      final beside = tester.getRect(find.byType(ProgressDots));
      expect(icon.left - beside.right, inInclusiveRange(8, 20));
      expect(beside.size, dots.size);
    });

    testWidgets('is off at first; a tap turns it, says so for a moment, and a '
        'screen reader has it as a switch', (tester) async {
      final handle = tester.ensureSemantics();
      useSound(sound: FakeUnitSound(canSay: true));
      final aloud = useReadAloud();
      await begin(tester, gaps());
      expect(turnedOn(tester), isFalse);
      final off = find.bySemanticsLabel(
        'Sätze vorlesen: aus, Read sentences aloud: off',
      );
      final on = find.bySemanticsLabel(
        'Sätze vorlesen: an, Read sentences aloud: on',
      );
      expect(off, findsOneWidget);
      double seen(String text) => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.text(text),
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity;
      expect(seen('Sätze vorlesen: aus'), 0);
      await tester.tap(turner());
      await tester.pump();
      expect((aloud.value, turnedOn(tester)), (true, true));
      expect(on, findsOneWidget);
      expect(seen('Sätze vorlesen: an'), 1);
      expect(find.text('Read sentences aloud: on'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.tap(turner());
      await tester.pump();
      expect((aloud.value, turnedOn(tester)), (false, false));
      expect(seen('Sätze vorlesen: aus'), 1);
      // (The words of the first tap don't take the second one's away.)
      await tester.pump(const Duration(milliseconds: 1000));
      expect(seen('Sätze vorlesen: aus'), 1);
      await tester.pump(const Duration(milliseconds: 900));
      expect(seen('Sätze vorlesen: aus'), 0);
      handle.dispose();
    });

    testWidgets('fits a small phone at large text, and is gone in the end', (
      tester,
    ) async {
      useSound(sound: FakeUnitSound(canSay: true));
      useReadAloud();
      await begin(
        tester,
        gaps().take(1).toList(),
        size: const Size(320, 568),
        textScale: 1.6,
      );
      await tester.tap(turner());
      await frames(tester, 300);
      expect(tester.takeException(), isNull);
      final title = tester.getRect(find.text('Akkusativ'));
      final icon = tester.getRect(find.byIcon(Icons.volume_up_rounded).first);
      expect(icon.center.dy, closeTo(title.center.dy, 0.5));
      final words = tester.getRect(find.text('Read sentences aloud: on'));
      expect(words.left, greaterThan(16));
      expect(words.right, lessThan(304));
      await stand(tester);
      await until(tester, find.text('Weiter'));
      await next(tester);
      await frames(tester, 1500);
      expect(find.byType(RoundEnd), findsOneWidget);
      expect(turner(), findsNothing);
    });
  });

  group('read out by themselves', () {
    testWidgets('not until the learner turns it on', (tester) async {
      final sound = useSound(sound: FakeUnitSound(canSay: true));
      useReadAloud();
      await begin(tester, mixed());
      await playAsks(tester, wrong: {1});
      expect(sound.played, isEmpty);
    });

    testWidgets('each finished sentence once, the right one; a table is not', (
      tester,
    ) async {
      final sound = useSound(sound: FakeUnitSound(canSay: true));
      useReadAloud(on: true);
      await begin(tester, mixed());
      // (Wrong ones among them: the sentence to change, the one to build and a
      // table.)
      final steps = await playAsks(tester, wrong: {0, 1, 4});
      await frames(tester, 2000);
      expect(steps, hasLength(6));
      // (One of them is asked as a Warum?: its sentence is read out as well.)
      final asked = [
        for (final step in steps)
          step is RuleAsk ? step.step! : step as TopicStep,
      ];
      expect(steps.whereType<RuleAsk>(), hasLength(1));
      expect(sound.played, [
        for (final step in asked)
          if (step is! SortStep && step is! EndingsStep)
            RoundLine.sentenceOf(step),
      ]);
      expect(sound.played, hasLength(4));
    });

    testWidgets('half a second after it stands', (tester) async {
      for (final wrong in [false, true]) {
        final sound = useSound(sound: FakeUnitSound(canSay: true));
        useReadAloud(on: true);
        await begin(tester, gaps());
        final step = asked(tester) as GapStep;
        await tester.tap(cardOf(step.options[wrong ? 1 : 0]));
        int? stands, said;
        for (var t = 0; said == null; t += 10) {
          expect(t, lessThan(6000));
          await tester.pump(const Duration(milliseconds: 10));
          if (speaker().evaluate().isNotEmpty) stands ??= t;
          if (sound.played.isNotEmpty) said = t;
        }
        expect(said - stands!, closeTo(500, 20), reason: 'wrong: $wrong');
        expect(sound.played, [RoundLine.sentenceOf(step)]);
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 500);
      }
    });

    for (final kind in ['gap', 'article', 'build', 'choice', 'change']) {
      testWidgets('$kind: the page goes on by itself only when it has been '
          'heard', (tester) async {
        const lasts = Duration(seconds: 6);
        final sound = useSound(
          sound: FakeUnitSound(canSay: true, lasts: lasts),
        );
        useReadAloud(on: true);
        final clock = tester.binding.clock;
        DateTime? began, over;
        sound.playing.addListener(
          () => sound.playing.value == null
              ? over = clock.now()
              : began = clock.now(),
        );
        final own = kinds.firstWhere((k) => k.name == kind);
        // (Another sentence of the same kind after it: a round never asks
        // about the same one twice.)
        final (word, other) = const {
          'gap': ('Bus', 'Zug'),
          'article': ('Schwester', 'Lampe'),
          'build': ('Schwester', 'Tochter'),
          'choice': ('Kino', 'Theater'),
          'change': ('Tee', 'Saft'),
        }[kind]!;
        final next = jsonDecode(
          jsonEncode(own.step).replaceAll(word, other),
        ) as Map<String, dynamic>;
        await begin(tester, [
          item('test.aloud', own.step!['type']! as String, own.step!),
          item('test.after', own.step!['type']! as String, next),
        ]);
        final step = asked(tester);
        await answer(tester, step);
        DateTime? gone;
        for (var t = 0; gone == null; t += 10) {
          expect(t, lessThan(12000), reason: 'it never goes on');
          await tester.pump(const Duration(milliseconds: 10));
          if (!identical(asked(tester), step)) gone = clock.now();
        }
        expect(sound.played, hasLength(1));
        expect(over!.difference(began!), lasts);
        final after = gone.difference(over!);
        expect(after, greaterThan(Duration.zero));
        expect(after, lessThan(ExerciseTiming.heard + _frame));
      });
    }

    testWidgets('"Weiter" is there at once, and stops the voice; so does '
        'leaving', (tester) async {
      final sound = useSound(
        sound: FakeUnitSound(canSay: true, lasts: const Duration(seconds: 6)),
      );
      useReadAloud(on: true);
      await begin(tester, gaps());
      await stand(tester);
      await frames(tester, 600);
      expect(sound.playing.value, isNotNull);
      await next(tester);
      expect(sound.playing.value, isNull);
      await frames(tester, 1500);
      // (Nor does it begin on the next page.)
      expect(sound.played, hasLength(1));
      // Before it has begun.
      await stand(tester);
      await next(tester);
      await frames(tester, 1500);
      expect(sound.played, hasLength(1));
      // The round is left.
      await stand(tester);
      await frames(tester, 600);
      expect(sound.playing.value, isNotNull);
      await tester.pumpWidget(const SizedBox());
      expect(sound.playing.value, isNull);
      await frames(tester, 2000);
      expect(sound.played, hasLength(2));
    });

    testWidgets('turned on while a sentence stands, that one is said; turned '
        'off, it stops', (tester) async {
      final sound = useSound(
        sound: FakeUnitSound(canSay: true, lasts: const Duration(seconds: 3)),
      );
      useReadAloud();
      await begin(tester, gaps());
      final text = RoundLine.sentenceOf(asked(tester));
      await stand(tester, wrong: true);
      await frames(tester, 1000);
      expect(sound.played, isEmpty);
      await tester.tap(turner());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(sound.playing.value, text);
      await tester.tap(turner());
      await tester.pump();
      expect(sound.playing.value, isNull);
      // Said already, it isn't begun again.
      await tester.tap(speaker());
      await frames(tester, 500);
      expect(sound.played, [text, text]);
      await tester.tap(turner());
      await frames(tester, 500);
      expect(sound.played, [text, text]);
      expect(sound.playing.value, text);
    });

    testWidgets('a tap on the speaker before it begins: it is said once', (
      tester,
    ) async {
      final sound = useSound(
        sound: FakeUnitSound(canSay: true, lasts: const Duration(seconds: 3)),
      );
      useReadAloud(on: true);
      await begin(tester, gaps());
      await stand(tester, wrong: true);
      await tester.tap(speaker());
      await frames(tester, 1500);
      expect(sound.played, hasLength(1));
      expect(sound.playing.value, isNotNull);
    });

    testWidgets('a page outside a round reads nothing out', (tester) async {
      final sound = FakeUnitSound(canSay: true);
      useReadAloud(on: true);
      await openKind(tester, kinds.first, sound: sound);
      await answerKind(tester, kinds.first);
      await frames(tester, 1500);
      expect(sound.played, isEmpty);
      expect(speaker(), findsOneWidget);
    });
  });

  testWidgets('looks', (tester) async {
    final shots = <ui.Image>[];
    for (final (size, scale, dark, on) in [
      (const Size(390, 844), 1.0, false, false),
      (const Size(390, 844), 1.0, true, true),
      (const Size(320, 568), 1.6, false, true),
    ]) {
      useSound(sound: FakeUnitSound(canSay: true));
      useReadAloud(on: !on);
      await begin(
        tester,
        gaps(),
        theme: dark ? AppTheme.dark : AppTheme.light,
        size: size,
        textScale: scale,
      );
      final page = tester.renderObject<RenderRepaintBoundary>(
        find
            .ancestor(
              of: find.byType(AmbientWash),
              matching: find.byType(RepaintBoundary),
            )
            .first,
      );
      for (final said in [false, true]) {
        if (said) {
          await tester.tap(turner());
          await frames(tester, 300);
        }
        shots.add((await tester.runAsync(() => page.toImage(pixelRatio: 2)))!);
      }
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 2000);
    }
    final sheet = await tester.runAsync(() async {
      const high = 480.0;
      final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
      var x = 0.0;
      for (final shot in shots) {
        final part = Rect.fromLTWH(0, 0, shot.width.toDouble(), high);
        canvas.drawImageRect(shot, part, part.shift(Offset(x, 0)), Paint());
        x += shot.width + 24;
      }
      return recorder.endRecording().toImage(x.round() - 24, high.round());
    });
    await expectLater(sheet, matchesGoldenFile('goldens/read_aloud.png'));
  });
}
