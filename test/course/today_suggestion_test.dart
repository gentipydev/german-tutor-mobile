import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/local_marks.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import '../topics/fake_topics.dart';
import 'course_harness.dart' show allThree;
import 'fake_today.dart';

/// Heute's one suggestion (the course polish of 2026-12-18): the plan's
/// first that isn't a Sprechzeit, and what the card remembers of what it
/// showed. Pure: the rules behind the plan are today_rules_test.dart's.
void main() {
  const review = TodayReview(ReviewPlan([], due: 8, fresh: 0));
  final units = TopicsScreen.ordered(
    TopicList.fromJson(listJson(stations: {'baecker': allThree}))
        .at(TopicLevel.a1),
    course: true,
  );
  final plan = planOver(units, level: CefrLevel.a1);
  final sprechzeit = plan.items.whereType<TodaySprechzeit>().single;
  final station = plan.items.whereType<TodayStation>().first;

  group('the suggestion', () {
    test('the plan\'s first that isn\'t a Sprechzeit', () {
      expect(TodayPlan([review, station, sprechzeit]).suggestion, review);
      expect(TodayPlan([sprechzeit, station]).suggestion, station);
      expect(TodayPlan([sprechzeit, station]).suggestionLine, station.line);
    });

    test('a plan of only a Sprechzeit: none, and "Weiter im Kurs."', () {
      final only = TodayPlan([sprechzeit]);
      expect(only.suggestion, isNull);
      expect(only.suggestionLine, TodayPlan.onward);
      expect(TodayPlan.onward.de, 'Weiter im Kurs.');
      // The plan's first is still the Sprechzeit, as the rules have it.
      expect(only.next, sprechzeit);
      expect(only.line, sprechzeit.line);
    });

    test('nothing planned yet: none, and "Weiter im Kurs."', () {
      expect(TodayPlan.unknown.suggestion, isNull);
      expect(TodayPlan.unknown.suggestionLine, TodayPlan.onward);
    });

    test('the rules\' own plan for A1 with Bäcker done: its next station, '
        'not its Sprechzeit', () {
      expect(plan.items, contains(sprechzeit));
      expect(plan.suggestion, isA<TodayStation>());
      expect(
        (plan.suggestion! as TodayStation).station,
        isNot(Station.sprechzeit),
      );
    });
  });

  group('what the card has shown', () {
    const reached = TodayProgress(share: 1, streak: 1);
    const halfway = TodayProgress(share: 0.5, streak: 1);

    test('the goal\'s moment is due once a day, kept on the phone', () async {
      final marks = MemoryMarks();
      final seen = TodaySeen(marks: marks);
      final today = TodayView(
        TodayPlan([review]),
        progress: reached,
        day: '2026-12-18',
        seen: seen,
      );
      expect(today.goalMomentDue, isTrue);
      seen.goalShown('2026-12-18');
      await Future<void>.delayed(Duration.zero);
      expect(marks.goalDay, '2026-12-18');
      expect(today.goalMomentDue, isFalse);
      // Another run of the app, the same day: the phone knows.
      final again = TodayView(
        TodayPlan([review]),
        progress: reached,
        day: '2026-12-18',
        seen: TodaySeen(marks: marks),
      );
      expect(again.goalMomentDue, isFalse);
      // The next day: due again.
      final tomorrow = TodayView(
        TodayPlan([review]),
        progress: reached,
        day: '2026-12-19',
        seen: TodaySeen(marks: marks),
      );
      expect(tomorrow.goalMomentDue, isTrue);
    });

    test('not reached: nothing is due', () {
      expect(
        TodayView(TodayPlan([review]), progress: halfway).goalMomentDue,
        isFalse,
      );
    });

    test('a day not known is remembered for the run alone', () {
      final marks = MemoryMarks();
      final seen = TodaySeen(marks: marks);
      final today = TodayView(
        TodayPlan([review]),
        progress: reached,
        seen: seen,
      );
      expect(today.goalMomentDue, isTrue);
      seen.goalShown(null);
      expect(today.goalMomentDue, isFalse);
      expect(marks.goalDay, isNull);
    });

    test('seenBy keeps the plan, the day and the progress', () {
      final seen = TodaySeen();
      final view = TodayView(
        TodayPlan([review]),
        progress: halfway,
        day: '2026-12-18',
      ).seenBy(seen);
      expect(view.seen, same(seen));
      expect(view.day, '2026-12-18');
      expect(view.progress, halfway);
      expect(view.plan.suggestion, review);
    });
  });
}
