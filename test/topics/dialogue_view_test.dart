import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/topics/dialogue_view.dart';

import 'topic_harness.dart';

/// The dialogue: lines one after the other, replies rising below on the
/// learner's side (2026-12-18), the picked (or the right) one flying into
/// the chat.
void main() {
  final dialogue = detailOf('baecker').steps[1] as DialogueStep;
  final asks = dialogue.lines.where((l) => l.asks).toList();
  String right(int i) => asks[i].choices!.first.de;
  String wrong(int i) => asks[i].choices![1].de;

  Future<List<List<bool>>> open(
    WidgetTester tester, {
    bool help = false,
    bool reduceMotion = false,
    double textScale = 1,
    Size size = const Size(390, 844),
  }) async {
    final done = StepRecorder();
    await show(
      tester,
      page(
        DialogueStepView(
          step: dialogue,
          help: help,
          seed: 5,
          cues: done.cues,
          onAnswer: done.answer,
        ),
      ),
      reduceMotion: reduceMotion,
      textScale: textScale,
      size: size,
    );
    return done.nexts;
  }

  /// The partner's bubble holding [line].
  Rect bubbleOf(WidgetTester tester, String line) => tester.getRect(
    find
        .ancestor(of: find.text(line), matching: find.byType(DecoratedBox))
        .first,
  );

  /// Until [text]'s reply card takes taps (its question has risen).
  Future<void> untilAsked(WidgetTester tester, String text) async {
    for (var t = 0; t < 8000; t += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      if (replyOf(text).hitTestable().evaluate().isNotEmpty) {
        await frames(tester, 400); // most of the way in
        return;
      }
    }
    fail('"$text" never came');
  }

  testWidgets('the partner\'s lines come one after the other', (tester) async {
    await open(tester);
    expect(find.text(dialogue.lines.first.de!), findsNothing);
    await frames(tester, 450);
    expect(find.text(dialogue.lines.first.de!), findsOneWidget);
    expect(find.text('Verkäuferin'), findsOneWidget);
    // The replies only once it has been read.
    expect(replyOf(right(0)), findsNothing);
    await untilAsked(tester, right(0));
    expect(replyOf(wrong(0)).hitTestable(), findsOneWidget);
    expect(cardOf(null), findsOneWidget); // "Weiß nicht"
    expect(find.text('Was passt?'), findsOneWidget);
  });

  testWidgets('a right reply turns sage, sends its light and flies into the '
      'chat, where it is the learner\'s line', (tester) async {
    final haptics = recordHaptics(tester);
    await open(tester);
    await untilAsked(tester, right(0));
    final from = tester.getRect(replyOf(right(0)));
    await tester.tap(replyOf(right(0)));
    await tester.pump();
    expect(replyLook(tester, right(0)), CardLook.right);
    expect(haptics, contains('HapticFeedbackType.lightImpact'));
    expect(
      tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: replyOf(wrong(0)),
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity,
      0,
    );
    await frames(tester, 700);
    // On its way up into the chat.
    expect(tester.getRect(replyOf(right(0)).first).top, lessThan(from.top));
    await frames(tester, 900);
    // Landed: the line in the chat, the cards gone, the talk goes on.
    expect(replyOf(right(0)), findsOneWidget);
    expect(replyOf(wrong(0)), findsNothing);
    await frames(tester, 700);
    expect(replyLook(tester, right(0)), CardLook.chosen);
    await frames(tester, 800);
    expect(find.text(dialogue.lines[2].de!), findsOneWidget);
  });

  testWidgets('a wrong reply stays, faded; the right one lights up where it '
      'is, then goes into the chat', (tester) async {
    final haptics = recordHaptics(tester);
    await open(tester);
    await untilAsked(tester, right(0));
    final there = tester.getRect(replyOf(right(0)));
    await tester.tap(replyOf(wrong(0)));
    await tester.pump();
    await frames(tester, 100);
    expect(replyLook(tester, wrong(0)), CardLook.dimmed);
    expect(replyLook(tester, right(0)), CardLook.reveal);
    expect(tester.getRect(replyOf(right(0))), there); // where it is
    expect(haptics, isNot(contains('HapticFeedbackType.lightImpact')));
    await frames(tester, 2600);
    expect(replyOf(wrong(0)), findsNothing);
    expect(replyOf(right(0)), findsOneWidget); // its line in the chat
  });

  testWidgets('through to the end: one answer per reply picked, and "Weiter"', (
    tester,
  ) async {
    final done = await open(tester);
    for (var i = 0; i < asks.length; i++) {
      await untilAsked(tester, right(i));
      await tester.tap(replyOf(i == 1 ? wrong(i) : right(i)));
      await tester.pump();
    }
    await frames(tester, 6000);
    expect(find.text(dialogue.lines.last.de!), findsOneWidget);
    await tester.tap(find.byType(ContinueButton));
    expect(done, [
      [true, false, true, true],
    ]);
  });

  testWidgets('"Weiß nicht" counts as not right, and shows the right reply', (
    tester,
  ) async {
    final done = await open(tester);
    await untilAsked(tester, right(0));
    await tester.tap(cardOf(null));
    await tester.pump();
    await frames(tester, 100);
    expect(replyLook(tester, right(0)), CardLook.reveal);
    for (var i = 1; i < asks.length; i++) {
      await untilAsked(tester, right(i));
      await tester.tap(replyOf(right(i)));
      await tester.pump();
    }
    await frames(tester, 6000);
    await tester.tap(find.byType(ContinueButton));
    expect(done.single, [false, true, true, true]);
  });

  testWidgets('English under the lines for A0–A1 only', (tester) async {
    await open(tester, help: true);
    await frames(tester, 450);
    expect(find.text(dialogue.lines.first.en!), findsOneWidget);
    expect(find.text('· Shop assistant'), findsOneWidget);
  });

  testWidgets('no English for A2 and up', (tester) async {
    await open(tester);
    await frames(tester, 450);
    expect(find.text(dialogue.lines.first.en!), findsNothing);
  });

  testWidgets('with reduce motion nothing flies: the line is in the chat at '
      'once', (tester) async {
    await open(tester, reduceMotion: true);
    await untilAsked(tester, right(0));
    await tester.tap(replyOf(right(0)));
    await tester.pump();
    await frames(tester, 300);
    // No card on its way: only the chat's line.
    expect(replyOf(right(0)), findsOneWidget);
    for (final p in tester.widgetList<AnimatedPositioned>(
      find.byType(AnimatedPositioned),
    )) {
      expect(p.duration, Duration.zero);
    }
  });

  testWidgets('large text: the replies and the chat fit', (tester) async {
    await open(tester, textScale: 2);
    await untilAsked(tester, right(0));
    expect(tester.takeException(), isNull);
  });

  group('the replies on the learner\'s side (2026-12-18)', () {
    testWidgets('one under the other, each as wide as its words, their right '
        'edges where the learner\'s lines in the chat end; "Weiß nicht" last, '
        'on the same side', (tester) async {
      await open(tester);
      await untilAsked(tester, right(0));
      const edge = 390 - Space.lg;
      final offered = [for (final c in asks[0].choices!) c.de];
      final rects = [for (final text in offered) tester.getRect(replyOf(text))];
      for (final (i, r) in rects.indexed) {
        expect(r.right, closeTo(edge, 0.01), reason: offered[i]);
        expect(replyLook(tester, offered[i]), CardLook.offered);
      }
      // Not all alike wide: each its own words.
      expect(rects.map((r) => r.width).toSet().length, greaterThan(1));
      final unsure = tester.getRect(cardOf(null));
      expect(unsure.right, closeTo(edge, 0.01));
      for (final r in rects) {
        expect(unsure.top, greaterThan(r.bottom));
      }
      // The right one goes into the chat and ends where it stood.
      final before = tester.getRect(replyOf(right(0)));
      await tester.tap(replyOf(right(0)));
      await tester.pump();
      await frames(tester, 2400);
      final said = tester.getRect(replyOf(right(0)));
      expect(said.right, closeTo(edge, 0.01));
      expect(said.size, before.size);
    });

    testWidgets('"Du" over them only while asking, as the partner\'s name is '
        'over their lines', (tester) async {
      await open(tester);
      await frames(tester, 450);
      expect(find.text('Du'), findsNothing);
      await untilAsked(tester, right(0));
      final label = tester.getRect(find.text('Du'));
      expect(
        tester
            .widget<AnimatedOpacity>(
              find
                  .ancestor(
                    of: find.text('Du'),
                    matching: find.byType(AnimatedOpacity),
                  )
                  .first,
            )
            .opacity,
        1,
      );
      expect(label.right, lessThanOrEqualTo(390 - Space.lg));
      for (final c in asks[0].choices!) {
        expect(label.bottom, lessThan(tester.getRect(replyOf(c.de)).top));
      }
      await tester.tap(replyOf(right(0)));
      await tester.pump();
      await frames(tester, 400);
      expect(
        tester
            .widget<AnimatedOpacity>(
              find
                  .ancestor(
                    of: find.text('Du'),
                    matching: find.byType(AnimatedOpacity),
                  )
                  .first,
            )
            .opacity,
        0,
      );
      await frames(tester, 2400);
      // Gone with the replies; back with the next question's.
      await untilAsked(tester, right(1));
      expect(find.text('Du'), findsOneWidget);
    });

    testWidgets('"· You" beside it for A0–A1', (tester) async {
      await open(tester, help: true);
      await untilAsked(tester, right(0));
      expect(find.text('Du'), findsOneWidget);
      expect(find.text('· You'), findsOneWidget);
    });

    testWidgets('a clear gap between the chat\'s last line and the replies', (
      tester,
    ) async {
      await open(tester, help: true);
      await untilAsked(tester, right(0));
      final newest = bubbleOf(tester, dialogue.lines.first.de!);
      final label = tester.getRect(
        find.ancestor(of: find.text('Du'), matching: find.byType(Row)).first,
      );
      expect(label.top - newest.bottom, greaterThanOrEqualTo(Space.lg - 0.01));
    });

    testWidgets('a screen reader: each reply a button, said in German; the '
        'label once', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      await untilAsked(tester, right(0));
      for (final c in asks[0].choices!) {
        final node = tester.getSemantics(replyOf(c.de));
        expect(node.flagsCollection.isButton, isTrue, reason: c.de);
        expect(node.label, c.de);
        expect(
          node.getSemanticsData().attributedLabel.attributes,
          isNotEmpty,
          reason: 'said in German',
        );
      }
      expect(find.semantics.byLabel('Du'), findsOne);
      handle.dispose();
    });

    // At the smallest width the goldens use: large text (2×) for A2 and up,
    // 1.5× with the English of A0–A1 under every line.
    for (final (help, scale) in [(false, 2.0), (true, 1.5)]) {
      testWidgets('large text on the narrowest phone ($scale×, '
          '${help ? 'with' : 'no'} English): the newest partner line stays '
          'whole above the replies, nothing overflows', (tester) async {
        await open(
          tester,
          textScale: scale,
          size: const Size(375, 667),
          help: help,
        );
        await untilAsked(tester, right(0));
        expect(tester.takeException(), isNull);
        final chat = tester.getRect(find.byType(AnimatedList));
        final newest = bubbleOf(tester, dialogue.lines.first.de!);
        expect(
          newest.top,
          greaterThanOrEqualTo(chat.top + chat.height * DialogueStepView.fade),
        );
        expect(newest.bottom, lessThanOrEqualTo(chat.bottom));
        final page = tester.getRect(find.byType(DialogueStepView));
        for (final c in asks[0].choices!) {
          final r = tester.getRect(replyOf(c.de));
          expect(r.top, greaterThanOrEqualTo(chat.bottom));
          expect(r.bottom, lessThanOrEqualTo(page.bottom));
          expect(r.right, closeTo(375 - Space.lg, 0.5));
        }
        expect(
          tester.getRect(cardOf(null)).bottom,
          lessThanOrEqualTo(page.bottom),
        );
      });
    }

    testWidgets('the largest text with English on the narrowest phone: the '
        'replies stay whole and tappable (the chat gives way, and scrolls)', (
      tester,
    ) async {
      await open(tester, textScale: 2, size: const Size(375, 667), help: true);
      await untilAsked(tester, right(0));
      expect(tester.takeException(), isNull);
      final page = tester.getRect(find.byType(DialogueStepView));
      for (final c in asks[0].choices!) {
        expect(replyOf(c.de).hitTestable(), findsOneWidget);
        expect(
          tester.getRect(replyOf(c.de)).bottom,
          lessThanOrEqualTo(page.bottom),
        );
      }
      expect(cardOf(null).hitTestable(), findsOneWidget);
    });
  });
}
