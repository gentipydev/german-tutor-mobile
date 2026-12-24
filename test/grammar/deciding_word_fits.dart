import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/deciding_word.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/grammar/deciding_word_view.dart';

import '../course/fake_sound.dart';
import '../topics/topic_harness.dart';

/// Each of [asks] on a small phone at large text, with a German voice on it:
/// the lit word is in sight from the start, every word can be touched, and it
/// is answered, every third time wrongly.
Future<void> everyOneFits(
  WidgetTester tester,
  Iterable<DecidingWord> asks, {
  required bool help,
}) async {
  useSound(sound: FakeUnitSound(canSay: true));
  for (final (n, ask) in asks.indexed) {
    final log = StepRecorder(), why = ask.sentence;
    await show(
      tester,
      page(
        DecidingWordView(
          key: ValueKey(n),
          ask: ask,
          help: help,
          cues: log.cues,
          onAnswer: (right) => log.answer(0, right),
        ),
      ),
      textScale: 1.6,
      size: const Size(320, 568),
      reduceMotion: true,
    );
    await tester.pump();
    expect(tester.takeException(), isNull, reason: why);
    Rect word(int i) => tester.getRect(find.byKey(ValueKey('word-$i')));
    final paper = tester.getRect(find.byType(PagePaper));
    final foot = tester.getRect(find.byType(PageFoot));
    for (var i = 0; i < ask.sentence.split(' ').length; i++) {
      expect(word(i).left, greaterThanOrEqualTo(paper.left), reason: why);
      expect(word(i).right, lessThanOrEqualTo(paper.right), reason: why);
      expect(word(i).height, greaterThanOrEqualTo(44), reason: why);
    }
    for (final lit in ask.lit) {
      expect(word(lit).center.dy, lessThan(foot.top), reason: why);
    }
    final wrong = n % 3 == 0;
    final picked = wrong
        ? [
            for (var i = 0; i < ask.sentence.split(' ').length; i++)
              if (!ask.right.contains(i) && !ask.lit.contains(i)) i,
          ].first
        : ask.by;
    await tester.ensureVisible(find.byKey(ValueKey('word-$picked')));
    await tester.pump();
    await tester.tapAt(word(picked).center);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump();
    expect(tester.takeException(), isNull, reason: why);
    expect(log.answers, {0: !wrong}, reason: why);
    expect(find.text('Weiter').hitTestable(), findsOneWidget, reason: why);
  }
  await tester.pumpWidget(const SizedBox());
  await frames(tester, 200);
}
