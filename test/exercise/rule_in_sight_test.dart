// The rule is what the learner is to take along (2026-12-28): whatever the kind of
// exercise, the phone, the size of its text and the answer, all of it is in sight
// in the end. Where it can't be together with the sentence, that is seen first,
// with its sign, and the page waits then: whoever wants to look at it again can. And
// what to do stands over it, or has made room: it is never cut in half.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';

import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/grammar/task_views.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart' show answer;
import '../elsewhere.dart' show madeHere;
import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';

/// The lab's hand answers [kind] [how]; then until everything stands.
Future<void> handAnswers(WidgetTester tester, Kind kind, LabAnswer how) async {
  final stage = tester.element(find.byType(RoundFrame));
  final hand = LabHand(() => stage);
  final done = hand.answer(how);
  for (var t = 0; t < 9000; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
    if (kind.write && t > 1500) keyboard(tester, 0);
  }
  await done;
}

/// What the paper is seen through.
Finder _window(WidgetTester tester) => find
    .ancestor(
      of: find.byType(PagePaper),
      matching: find.byType(SingleChildScrollView),
    )
    .first;

/// The page has gone on to its rule so far that the sentence begins over the window.
bool _leftBehind(WidgetTester tester) =>
    tester.getRect(find.byType(PagePaper)).top + SentencePaper.top <
    tester.getRect(_window(tester)).top;

/// The page has gone on to its end: there is nothing more to see further down.
bool _atItsEnd(WidgetTester tester) =>
    tester
        .state<ScrollableState>(
          find
              .descendant(
                of: _window(tester),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position
        .extentAfter <
    0.5;

void main() {
  for (final kind in kinds) {
    // (There the sentence comes first: below.)
    if (kind.say) continue;
    group(kind.name, () {
      for (final (:size, :scale, dark: _) in looks.where((l) => !l.dark)) {
        for (final how in [
          LabAnswer.right,
          LabAnswer.wrong,
          LabAnswer.unsure,
        ]) {
          testWidgets('${size.width.round()} × ${size.height.round()} at '
              '$scale, ${how.name}', (tester) async {
            var nexts = 0;
            await openKind(
              tester,
              kind,
              size: size,
              scale: scale,
              cues: StepCues.alone(onNext: () => nexts++),
            );
            await handAnswers(tester, kind, how);
            expect(tester.takeException(), isNull);
            expectRuleInSight(tester);
            // (Long enough to have read it.)
            await frames(tester, 3000);
            final table =
                kind.exercise is SortStep || kind.exercise is EndingsStep;
            final goesOn =
                how == LabAnswer.right && !table && !_leftBehind(tester);
            expect(
              nexts,
              goesOn ? 1 : 0,
              reason: 'left: ${_leftBehind(tester)}',
            );
            final task = tester.getRect(
              find.byType(PageTask, skipOffstage: false),
            );
            final page = tester.getRect(find.byType(ExercisePage));
            expect(
              task.top >= page.top - 0.5 || task.bottom <= page.top + 0.5,
              isTrue,
              reason: 'the task is cut: $task on $page',
            );
          });
        }
      }
    });
  }

  // Said aloud, the learner compares with the finished sentence and says how it went:
  // that stays in sight until they have (2026-12-29). Where there is no room for the
  // rule beside it, the page goes on to that then, and waits there.
  for (final (:size, :scale, dark: _) in looks.where((l) => !l.dark)) {
    testWidgets(
      '${size.width.round()} × ${size.height.round()} at $scale: what '
      'was to be said is there to compare with, then its rule',
      (tester) async {
        var nexts = 0;
        await openKind(
          tester,
          kinds.firstWhere((kind) => kind.say),
          size: size,
          scale: scale,
          cues: StepCues.alone(onNext: () => nexts++),
        );
        await tester.tap(find.text(SayTaskView.show).hitTestable());
        await frames(tester, 6000);
        expectSentenceInSight(tester);
        // (On the smallest phone with the usual text one point decides whether both
        // have room, and letters aren't equally high on every machine: elsewhere than
        // on the Mac it is read off the page, 2026-12-30.)
        final both = _atItsEnd(tester);
        if (madeHere || scale > 1 || size.height > 600) {
          expect(both, size.height > 600);
        }
        if (both) expectRuleInSight(tester);
        expect(wayOn(), findsNothing);
        await tester.tap(find.text('Richtig').hitTestable());
        await frames(tester, 1200);
        expectRuleInSight(tester);
        if (both) return expect((nexts, wayOn().evaluate().length), (1, 0));
        await frames(tester, 9000);
        expect(nexts, 0);
        await tester.tap(wayOn());
        expect(nexts, 1);
      },
    );
  }

  testWidgets(
    'who looks round for themselves as the rule shows itself stays where '
    'they are',
    (tester) async {
      final gap = kinds.firstWhere((kind) => kind.name == 'gap');
      const size = Size(320, 568);
      ScrollPosition window() => tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: _window(tester),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      Finder rule() => find.byWidgetPredicate((w) => w is SaidLast && w.shown);

      Future<void> untilRule() async {
        await openKind(tester, gap, size: size, scale: 1.6);
        await answer(tester, gap.exercise, wrong: true);
        while (rule().evaluate().isEmpty) {
          await tester.pump(const Duration(milliseconds: 20));
        }
        await frames(tester, 500);
      }

      // Left alone, it goes on to the rule.
      await untilRule();
      final before = window().pixels;
      await frames(tester, 3000);
      expect(window().pixels, greaterThan(before + 40));
      await tester.pumpWidget(const SizedBox());

      // (And back up a little, to the sentence.)
      await untilRule();
      final finger = await tester.startGesture(
        tester.getCenter(_window(tester)),
      );
      for (var i = 0; i < 6; i++) {
        await finger.moveBy(const Offset(0, 8));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 200));
      await finger.up();
      await frames(tester, 400);
      final there = window().pixels;
      await frames(tester, 3000);
      expect(window().pixels, there);
    },
  );
}
