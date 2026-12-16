import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/topics/match_view.dart';

import 'topic_harness.dart';

/// Words and what they mean, put together.
void main() {
  final match = detailOf('baecker').steps
      .whereType<MatchStep>()
      .single; // 4 pairs

  Future<List<List<bool>>> open(
    WidgetTester tester, {
    bool reduceMotion = false,
    double textScale = 1,
  }) async {
    final done = StepRecorder();
    await show(
      tester,
      page(
        MatchStepView(
          step: match,
          help: false,
          seed: 2,
          cues: done.cues,
          onAnswer: done.answer,
        ),
      ),
      reduceMotion: reduceMotion,
      textScale: textScale,
    );
    await frames(tester, 900);
    return done.nexts;
  }

  /// The word asked now: the one in the learner's tint.
  String asked(WidgetTester tester) => match.pairs
      .map((p) => p.de)
      .firstWhere((de) => replyLook(tester, de) == CardLook.chosen);

  String meaningOf(String de) => match.pairs.firstWhere((p) => p.de == de).en;

  Future<void> pick(WidgetTester tester, String text) async {
    await tester.tap(replyOf(text));
    await tester.pump();
  }

  testWidgets('one word is asked: the first still open, or the one tapped', (
    tester,
  ) async {
    await open(tester);
    final first = asked(tester);
    final top = tester.getRect(replyOf(first)).top;
    for (final p in match.pairs) {
      expect(tester.getRect(replyOf(p.de)).top, greaterThanOrEqualTo(top));
    }
    final other = match.pairs.map((p) => p.de).firstWhere((d) => d != first);
    await pick(tester, other);
    expect(asked(tester), other);
    expect(replyLook(tester, first), CardLook.idle);
  });

  testWidgets('the right meaning turns sage and glides beside its word', (
    tester,
  ) async {
    final haptics = recordHaptics(tester);
    await open(tester);
    final word = asked(tester);
    await pick(tester, meaningOf(word));
    expect(replyLook(tester, meaningOf(word)), CardLook.right);
    expect(replyLook(tester, word), CardLook.right);
    expect(haptics, contains('HapticFeedbackType.lightImpact'));
    await frames(tester, 900);
    expect(
      tester.getRect(replyOf(meaningOf(word))).top,
      tester.getRect(replyOf(word)).top,
    );
    // The next word is asked.
    expect(asked(tester), isNot(word));
  });

  testWidgets('a wrong meaning stays, faded for a moment; the right one '
      'lights up, then glides over', (tester) async {
    await open(tester);
    final word = asked(tester);
    final wrongOne = match.pairs.firstWhere((p) => p.de != word).en;
    final there = tester.getRect(replyOf(meaningOf(word)));
    await pick(tester, wrongOne);
    expect(replyLook(tester, wrongOne), CardLook.dimmed);
    expect(replyLook(tester, meaningOf(word)), CardLook.reveal);
    expect(tester.getRect(replyOf(meaningOf(word))), there);
    await frames(tester, 1700);
    expect(replyLook(tester, wrongOne), CardLook.idle);
    expect(
      tester.getRect(replyOf(meaningOf(word))).top,
      tester.getRect(replyOf(word)).top,
    );
  });

  testWidgets('all right: on by itself, an answer per pair', (tester) async {
    final done = await open(tester);
    for (var i = 0; i < match.pairs.length; i++) {
      await pick(tester, meaningOf(asked(tester)));
      await frames(tester, 900);
    }
    await frames(tester, 1300);
    expect(done, [
      [true, true, true, true],
    ]);
  });

  testWidgets('"Weiß nicht" shows the meaning; with a miss, "Weiter" waits', (
    tester,
  ) async {
    final done = await open(tester);
    await tester.tap(cardOf(null));
    await tester.pump();
    await frames(tester, 1600);
    for (var i = 1; i < match.pairs.length; i++) {
      await pick(tester, meaningOf(asked(tester)));
      await frames(tester, 900);
    }
    await frames(tester, 1500);
    expect(done, isEmpty);
    await tester.tap(find.byType(ContinueButton));
    expect(done, [
      [false, true, true, true],
    ]);
  });

  testWidgets('with reduce motion nothing glides', (tester) async {
    await open(tester, reduceMotion: true);
    final word = asked(tester);
    await pick(tester, meaningOf(word));
    await frames(tester, 300);
    expect(
      tester.getRect(replyOf(meaningOf(word))).top,
      tester.getRect(replyOf(word)).top,
    );
    for (final p in tester.widgetList<AnimatedPositioned>(
      find.byType(AnimatedPositioned),
    )) {
      expect(p.duration, Duration.zero);
    }
  });

  testWidgets('large text fits', (tester) async {
    await open(tester, textScale: 2);
    expect(tester.takeException(), isNull);
  });
}
