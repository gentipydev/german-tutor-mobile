// From the learner's last tap to the finished sentence it takes at most 1.6 s,
// whatever the kind of exercise and whatever the answer (2026-12-28: a wrong one
// used to take up to 2.8 s).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/turning_word.dart';
import 'package:german_tutor_mobile/widgets/grammar/task_views.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../grammar/task_views_test.dart' show change, words;
import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';

const _most = 1600;

/// Something about the sentence is still to come: it isn't judged, a word looks as
/// it was picked, its letters turn, or the rule waits, which shows itself as soon as
/// the sentence stands.
bool _unfinished(WidgetTester tester) =>
    verdictOf(tester) == null ||
    find.byType(TurningWord).evaluate().isNotEmpty ||
    find
        .byWidgetPredicate(
          (w) => switch (w) {
            AnswerPill(:final look) => look == CardLook.chosen,
            PageReason(:final shown) => !shown,
            _ => false,
          },
        )
        .evaluate()
        .isNotEmpty;

void main() {
  for (final kind in kinds) {
    // (There the learner compares and says how it went.)
    if (kind.say) continue;
    testWidgets('${kind.name}: right, wrong, not known', (tester) async {
      for (final how in [LabAnswer.right, LabAnswer.wrong, LabAnswer.unsure]) {
        await openKind(tester, kind);
        final stage = tester.element(find.byType(RoundFrame));
        final hand = LabHand(() => stage);
        var t = 0, touched = 0, waits = 0;
        hand.finger.addListener(() => touched = t);
        final done = hand.answer(how);
        for (; t < 14000; t += 10) {
          await tester.pump(const Duration(milliseconds: 10));
          if (kind.write && t > 1500) keyboard(tester, 0);
          if (_unfinished(tester)) waits = t;
        }
        await done;
        expect(_unfinished(tester), isFalse, reason: how.name);
        expect(waits - touched, lessThan(_most), reason: how.name);
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('a whole sentence, written: right, in the wrong order, another', (
    tester,
  ) async {
    for (final (task, typed) in [
      (change, 'Morgen spiele ich Fußball'),
      (change, 'Morgen ich spiele Fußball'),
      (change, null),
      (words, 'gehe ich ins Kino'),
      (words, null),
    ]) {
      await show(
        tester,
        page(
          WriteTaskView(
            task: task,
            rule: 'word_order.verb_second',
            help: true,
            seed: 3,
            cues: StepCues.alone(),
            onAnswer: (_) {},
          ),
        ),
      );
      await frames(tester, 1300);
      if (typed == null) {
        await tester.tap(find.text(PageFoot.unsure));
      } else {
        await tester.enterText(find.byType(TextField), typed);
        await tester.pump();
        await tester.tap(find.text(WriteTaskView.check));
      }
      var waits = 0;
      for (var t = 0; t < 4000; t += 10) {
        await tester.pump(const Duration(milliseconds: 10));
        if (_unfinished(tester)) waits = t;
      }
      expect(_unfinished(tester), isFalse, reason: '$typed');
      expect(waits, lessThan(_most), reason: '$typed');
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 300);
    }
  });

  test('what is wrong is seen before it changes', () {
    // (Its pill has come to its place by then, and the word for it is there.)
    expect(
      ExerciseTiming.takeIn + ExerciseTiming.seesWrong,
      greaterThanOrEqualTo(ExerciseTiming.way),
    );
    expect(ExerciseTiming.seesWhy, greaterThan(ExerciseTiming.seesWrong));
  });
}
