// The rule is what the learner is to take along (2026-12-28): whatever the kind of
// exercise, the phone, the size of its text and the answer, all of it is in sight
// in the end. Where it can't be together with the sentence, that is seen first,
// with its sign. And what to do stands over it, or has made room: it is never cut
// in half.
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';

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

void main() {
  for (final kind in kinds) {
    // (There the learner compares and says how it went: no rule is told.)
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
            await openKind(tester, kind, size: size, scale: scale);
            await handAnswers(tester, kind, how);
            expect(tester.takeException(), isNull);
            expectRuleInSight(tester);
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
}
