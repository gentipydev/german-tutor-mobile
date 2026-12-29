// The sheet under a sentence goes down for what is said there, and stays there
// (2026-12-29). It used to go down for the longest verdict there is, and to come
// back up when a shorter one came: up to 32 pt, with large text.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/lab/lab_hand.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';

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
            final sheet = tester.widget<PageSheet>(find.byType(PageSheet));
            final now = sheet.said.value;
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
}
