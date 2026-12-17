// A unit with its sound (the course, phase 2, 2026-12-17): Hören is a
// station of its own, on the card and in the training; it is done once the
// scene was heard to its end (not when it was only looked at); a learner
// without the course has none of it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/listen_view.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';

import '../topics/topic_harness.dart';
import 'course_harness.dart';
import 'fake_sound.dart';

/// How many station marks [id]'s card shows.
int _marksOn(WidgetTester tester, String id) => tester
    .widgetList<AnimatedContainer>(
      find.descendant(
        of: find.descendant(
          of: unitCard(id),
          matching: find.byType(StationMarks),
        ),
        matching: find.byType(AnimatedContainer),
      ),
    )
    .length;

void main() {
  testWidgets('with its sound a unit has Hören: a mark on its card, a step '
      'after the words', (tester) async {
    useSound();
    final page = await openCourse(tester, level: CefrLevel.a1);
    expect(_marksOn(tester, 'baecker'), 4);
    expect(page.store.topicOf('baecker')!.stations, [
      Station.words,
      Station.listen,
      Station.dialogue,
      Station.exercises,
    ]);
    await openUnit(tester, 'baecker');
    expect(marks(tester), hasLength(12));
    expect(training(tester).detail.steps[1], isA<ListenStep>());
  });

  testWidgets('Hören is done once heard to its end, not when it was only '
      'looked at', (tester) async {
    useSound();
    final page = await openCourse(tester, level: CefrLevel.a1);
    await openUnit(tester, 'baecker');
    await swipe(tester); // the words, left: Wörter is done
    expect(pageOf(tester), 1);
    expect(find.byType(ListenStepView), findsOneWidget);
    await frames(tester, 1500);
    // Away before its end, and back: not done.
    await swipe(tester);
    await frames(tester, 400);
    expect(
      page.source.stationsSent.map((s) => s.$2),
      isNot(contains(Station.listen)),
    );
    expect(marks(tester)[1], StepMark.waiting);
    await swipe(tester, back: true);
    // (Ten lines, each heard to its end.)
    await frames(tester, 40000);
    expect(find.text(ListenStepView.again), findsOneWidget);
    expect(page.source.stationsSent, contains(('baecker', Station.listen)));
    await swipe(tester);
    expect(marks(tester)[1], StepMark.done);
  });

  testWidgets('without the course: no Hören and no listening exercises, even '
      'with the sound on the phone', (tester) async {
    useSound();
    final page = await openCourse(tester, level: CefrLevel.a1, course: false);
    expect(page.store.course, isFalse);
    expect(
      page.store.topicOf('baecker')!.stations,
      isNot(contains(Station.listen)),
    );
    await openUnit(tester, 'baecker');
    final steps = training(tester).detail.steps;
    expect(steps.where((s) => s.ofTheCourse), isEmpty);
    expect(marks(tester), hasLength(9));
  });
}
