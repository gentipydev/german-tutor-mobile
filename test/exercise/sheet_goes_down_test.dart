// The sheet under a sentence goes down for what is said there, and stays there
// (2026-12-29). It used to go down for the longest verdict there is, and to come
// back up when a shorter one came: up to 32 pt, with large text.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/verdict.dart';

import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';

void main() {
  for (final kind in kinds) {
    testWidgets(kind.name, (tester) async {
      for (final (size, scale) in const [
        (Size(390, 844), 1.6),
        (Size(320, 568), 1.6),
      ]) {
        for (final how in [LabAnswer.right, LabAnswer.wrong]) {
          await openKind(tester, kind, size: size, scale: scale);
          final stage = tester.element(find.byType(RoundFrame));
          final done = LabHand(() => stage).answer(how);
          var most = 0.0;
          for (var t = 0; t < 9000; t += 32) {
            await tester.pump(const Duration(milliseconds: 32));
            if (kind.write && t > 1500) keyboard(tester, 0);
            final now = _edge(tester);
            expect(now, greaterThan(most - 1), reason: '$size $how $t');
            if (now > most) most = now;
          }
          await done;
          await tester.pumpWidget(const SizedBox());
          await frames(tester, 300);
        }
      }
    });
  }

  // The word that changes the sentence stays at its place till that stands: but not
  // where the sheet comes down over it. (On a small phone it lay on the verdict for
  // 0.8 s, and was read through the rule as it left.)
  testWidgets('no word that was to be tapped is left lying on what is said', (
    tester,
  ) async {
    final change = kinds.firstWhere((kind) => kind.name == 'change');
    for (final scale in const [1.0, 1.6]) {
      for (final how in LabAnswer.values.skip(1)) {
        await openKind(
          tester,
          change,
          size: const Size(320, 568),
          scale: scale,
        );
        final stage = tester.element(find.byType(RoundFrame));
        final done = LabHand(() => stage).answer(how);
        var said = 0;
        for (var t = 0; t < 4000; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
          final words = [
            for (final type in [VerdictLine, PageReason])
              for (final one in find.byType(type).evaluate())
                if (_seen(find.byWidget(one.widget), tester) > 0.2)
                  tester.getRect(find.byWidget(one.widget)),
          ];
          said += words.length;
          for (final pill in find.byType(AnswerPill).evaluate()) {
            final its = find.byWidget(pill.widget);
            if (_seen(its, tester) < 0.2) continue;
            for (final word in words) {
              expect(
                tester.getRect(its).overlaps(word.deflate(1)),
                isFalse,
                reason: '$scale $how, after $t ms',
              );
            }
          }
        }
        expect(said, greaterThan(0));
        await done;
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 300);
      }
    }
  });
}

/// Where the sheet ends, on the paper as it isn't scrolled.
double _edge(WidgetTester tester) {
  final of = find.byType(PageSheet), sheet = tester.widget<PageSheet>(of);
  final its = tester.getRect(of);
  final under = math.max(sheet.least, its.height + sheet.said.value);
  final page = tester.widget<ExercisePage>(find.byType(ExercisePage));
  return its.top + (page.scroll?.offset ?? 0) + under;
}

/// How much of [what] is to be seen by now: of the words in it, if there are any.
double _seen(Finder what, WidgetTester tester) {
  final text = find.descendant(of: what, matching: find.byType(RichText));
  var seen = 1.0;
  text.evaluate().first.visitAncestorElements((one) {
    if (one.widget case FadeTransition(:final opacity)) seen *= opacity.value;
    return true;
  });
  return seen;
}
