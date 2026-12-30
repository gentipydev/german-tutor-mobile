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

  // (Until 2026-12-29 the rule came while the sheet was on its way for the verdict, and
  // its edge nearly stood still, and set off again.)
  group('more is said while it is on its way, and it goes on', () {
    for (final (name, size, scale) in const [
      ('gap', Size(320, 568), 1.6),
      ('article', Size(320, 568), 1.6),
      ('endings', Size(320, 568), 1.6),
      ('why', Size(320, 568), 1.6),
      ('rail', Size(320, 568), 1.6),
      ('place_word', Size(320, 568), 1.6),
      // (There it is the paper that goes on in its window.)
      ('say', Size(390, 844), 1.6),
    ]) {
      testWidgets(name, (tester) async {
        final kind = kinds.firstWhere((kind) => kind.name == name);
        for (final how in [LabAnswer.wrong, LabAnswer.unsure]) {
          await openKind(tester, kind, size: size, scale: scale);
          final stage = tester.element(find.byType(RoundFrame));
          final done = LabHand(() => stage).answer(how);
          ExercisePage page() => tester.widget(find.byType(ExercisePage));
          while (!page().answered) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          final edge = <double>[], paper = <double>[];
          for (var t = 0; t < 4000; t += 16) {
            edge.add(_edge(tester));
            paper.add(page().scroll!.offset);
            await tester.pump(const Duration(milliseconds: 16));
          }
          await done;
          await tester.pumpWidget(const SizedBox());
          await frames(tester, 300);
          expect(_stops(edge), isEmpty, reason: 'its edge, ${how.name}');
          // (A finger's own scrolling ends as the answer lands.)
          final its = paper.skip(3).toList();
          expect(_stops(its), isEmpty, reason: 'the paper, ${how.name}');
          expect(edge.last - edge.first + paper.last, greaterThan(20));
        }
      });
    }
  });
}

/// Where it slows down and speeds up again on its way, [at] being where it was in each
/// frame.
List<String> _stops(List<double> at) {
  final went = [for (var i = 1; i < at.length; i++) (at[i] - at[i - 1]).abs()];
  return [
    for (var i = 1; i < went.length - 1; i++)
      if (went[i] < went[i - 1] - 0.8 && went[i + 1] > went[i] + 0.4)
        '${went[i - 1]}, ${went[i]}, ${went[i + 1]} after ${i * 16} ms',
  ];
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
