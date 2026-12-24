import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/loose_word.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart' show Recall;
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/grammar/loose_word_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/rail_painter.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/fake_sound.dart';
import '../topics/topic_harness.dart';

/// Each of [asks] on a small phone at large text, with a German voice on it: as
/// the word is tapped all its places are in sight and can be touched; it is
/// answered, every third time wrongly; and the word stands in sight then.
Future<void> everyLooseWordFits(
  WidgetTester tester,
  Iterable<LooseWord> asks, {
  required bool help,
}) async {
  useSound(sound: FakeUnitSound(canSay: true));
  final tile = find.byKey(const ValueKey('loose'));
  final sentence = find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is RailPainter,
  );
  for (final (n, ask) in asks.indexed) {
    final answers = <Recall>[], why = ask.sentence;
    await show(
      tester,
      page(
        LooseWordView(
          key: ValueKey(n),
          ask: ask,
          help: help,
          explains: true,
          cues: StepCues.alone(),
          onAnswer: answers.add,
        ),
      ),
      textScale: 1.6,
      size: const Size(320, 568),
      reduceMotion: true,
    );
    // (The sentence it was before stands there first.)
    await tester.pump(LooseWordView.reads);
    await tester.pump();
    expect(tester.takeException(), isNull, reason: why);
    final foot = tester.getRect(find.byType(PageFoot));
    final word = tester.getRect(tile);
    expect(word.left, greaterThanOrEqualTo(0), reason: why);
    expect(word.right, lessThanOrEqualTo(320), reason: why);
    expect(word.bottom, lessThanOrEqualTo(foot.top), reason: why);
    expect(word.height, greaterThanOrEqualTo(48), reason: why);
    await tester.tap(tile);
    await tester.pump();
    await tester.pump();
    final paper = tester.getRect(find.byType(PagePaper));
    Finder dock(int place) => find.byKey(ValueKey('dock-$place'));
    for (var place = ask.from; place <= ask.to; place++) {
      final at = tester.getCenter(dock(place));
      expect(at.dx, inInclusiveRange(paper.left, paper.right), reason: why);
      expect(at.dy, lessThan(tester.getRect(tile).top), reason: why);
      expect(dock(place).hitTestable(), findsOneWidget, reason: why);
    }
    final wrong = n % 3 == 0
        ? ask.places.indexWhere((p) => p.counts == Recall.notYet)
        : -1;
    await tester.tap(dock(wrong < 0 ? ask.at : ask.from + wrong));
    await tester.pump(const Duration(milliseconds: 16));
    if (wrong >= 0) {
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump();
    expect(tester.takeException(), isNull, reason: why);
    expect(answers, [wrong < 0 ? Recall.knew : Recall.notYet], reason: why);
    final painter =
        tester.widget<CustomPaint>(sentence).painter! as RailPainter;
    expect(painter.ruled, isTrue, reason: why);
    final stands = painter.tile!.rect
        .shift(painter.at)
        .shift(tester.getTopLeft(sentence));
    expect(stands.top, greaterThan(0), reason: why);
    expect(stands.bottom, lessThan(foot.top), reason: why);
    expect(stands.right, lessThanOrEqualTo(paper.right - 16), reason: why);
    expect(find.text('Weiter').hitTestable(), findsOneWidget, reason: why);
  }
  await tester.pumpWidget(const SizedBox());
  await frames(tester, 200);
}
