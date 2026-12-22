// Ten free live minutes a week (2026-12-22): what the phone makes of the
// backend's answer, and of one from before the week; the daily goal, which
// stays a day's; the count-up, the reminder and the words of a week; and the
// tutors' recorded gift, which says "jede Woche".
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/course_desk.dart';
import 'package:german_tutor_mobile/course/minutes_marks.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/course/personal_order.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/spoken_text.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/minute_wreath.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/minutes_offer.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';

import '../screens/cheat_sheet_harness.dart' show frames, openTutorPage;
import '../topics/fake_topics.dart';
import 'speaking_data_test.dart' show allowanceJson;

/// Tuesday, 22 December 2026, at noon on the phone; the week began on Monday
/// the 21st and ends on the 28th.
final _tuesday = DateTime(2026, 12, 22, 12);
final _monday = DateTime(2026, 12, 21);
final _nextMonday = DateTime(2026, 12, 28);

LiveAllowance _week({
  int left = 600,
  int today = 0,
  String day = '2026-12-22',
  DateTime? starts,
  DateTime? renews,
}) => LiveAllowance.fromJson(
  allowanceJson(
    used: today,
    left: left,
    today: day,
    starts: (starts ?? _monday).toUtc().toIso8601String(),
    resets: (renews ?? _nextMonday).toUtc().toIso8601String(),
  ),
)!;

/// This week as it is now, for what shows on the page.
LiveAllowance _thisWeek({int left = 600}) {
  final now = DateTime.now();
  DateTime monday(int weeks) =>
      DateTime(now.year, now.month, now.day - now.weekday + 1 + 7 * weeks);
  return _week(left: left, starts: monday(0), renews: monday(1));
}

/// A day's minutes, from a backend from before the week, for the page.
LiveAllowance _aDay() => LiveAllowance(
  limited: true,
  period: MinutesPeriod.day,
  totalSeconds: 600,
  leftSeconds: 600,
  minCallSeconds: 45,
  missionSeconds: 240,
  freeSeconds: 900,
  startsAt: DateTime.now().subtract(const Duration(hours: 1)).toUtc(),
  renewsAt: DateTime.utc(2999),
  todaySeconds: 0,
);

void main() {
  group('the backend\'s answer', () {
    test('a week: its minutes, and when they are back', () {
      final a = _week(left: 200, today: 60);
      expect(a.period, MinutesPeriod.week);
      expect(a.totalMinutes, 10);
      expect(a.renewsAt, _nextMonday.toUtc());
      expect(a.leftAt(_tuesday), 200);
      expect(a.freshAt(_tuesday), isFalse);
    });

    test('used up on Tuesday stays so until Monday', () {
      final a = _week(left: 30);
      expect(a.usedUpAt(_tuesday), isTrue);
      expect(a.usedUpAt(DateTime(2026, 12, 23, 8)), isTrue);
      expect(a.usedUpAt(DateTime(2026, 12, 27, 23, 59)), isTrue);
      // The phone may not have asked since: whole again by itself.
      expect(a.usedUpAt(_nextMonday), isFalse);
      expect(a.minutesLeftAt(_nextMonday), 10);
    });

    test('the exact renewal, not the hour older apps are given', () {
      final json = allowanceJson(
        left: 0,
        resets: '2026-12-27T23:00:00Z',
        olderReset: '2026-12-28T07:00:00Z',
      );
      expect(
        LiveAllowance.fromJson(json)!.renewsAt,
        DateTime.utc(2026, 12, 27, 23),
      );
    });

    test('one from before the week still counts days', () {
      final a = LiveAllowance.fromJson(allowanceJson(week: false))!;
      expect(a.period, MinutesPeriod.day);
      expect(a.totalMinutes, 10);
      expect(a.renewsAt, DateTime.utc(2026, 12, 18));
      expect(a.usedUpLine, contains('Für heute'));
    });

    test('one whose week can\'t be read counts as before too', () {
      final json = allowanceJson()..remove('renews_at');
      expect(LiveAllowance.fromJson(json)!.period, MinutesPeriod.day);
    });
  });

  group('the daily goal', () {
    test('takes today\'s live seconds, never the week\'s', () {
      final a = _week(left: 100, today: 120);
      expect(a.liveOn(_tuesday), 120);
    });

    test('a kept answer from yesterday says nothing about today', () {
      final a = _week(left: 100, today: 120, day: '2026-12-21');
      expect(a.liveOn(_tuesday), 0);
      final daily = LiveAllowance.fromJson(
        allowanceJson(week: false, used: 120),
      )!;
      expect(daily.liveOn(DateTime.utc(2026, 12, 17, 12)), 120);
      expect(daily.liveOn(DateTime.utc(2026, 12, 18, 12)), 0);
    });
  });

  test('Heute counts today\'s live seconds, not the week\'s, nor '
      'yesterday\'s', () {
    final topics = TopicStore(FakeTopics(), ownerId: 'mia');
    addTearDown(topics.dispose);
    double goalOn(LiveAllowance minutes) => CourseDesk(
      topics: topics,
      state: null,
      learner: const CourseLearner(dailyGoal: 10),
      level: CefrLevel.a1,
      now: _tuesday,
      allowance: minutes,
    ).today.progress.share;
    expect(goalOn(_week(left: 100, today: 120)), closeTo(0.2, 1e-9));
    expect(goalOn(_week(left: 100, today: 120, day: '2026-12-21')), 0);
  });

  group('the count-up', () {
    test('once a week', () async {
      final memory = MinutesMemory(MemoryMinutesMarks());
      final a = _week();
      expect(memory.fillDue(a, _tuesday), isTrue);
      memory.filledOn(_tuesday);
      expect(memory.fillDue(a, _tuesday), isFalse);
      expect(memory.fillDue(a, DateTime(2026, 12, 24, 9)), isFalse);
      expect(memory.fillDue(a, DateTime(2026, 12, 27, 23)), isFalse);
      // Monday, before the phone has asked again, and after.
      final monday = DateTime(2026, 12, 28, 9);
      expect(memory.fillDue(a, monday), isTrue);
      final next = _week(
        starts: _nextMonday,
        renews: DateTime(2027, 1, 4),
        day: '2026-12-28',
      );
      expect(memory.fillDue(next, monday), isTrue);
    });

    test('a mark from the days before the week counts for its week', () {
      final memory = MinutesMemory(MemoryMinutesMarks(filledDay: '2026-12-21'));
      expect(memory.fillDue(_week(), _tuesday), isFalse);
      final older = MinutesMemory(MemoryMinutesMarks(filledDay: '2026-12-20'));
      expect(older.fillDue(_week(), _tuesday), isTrue);
    });
  });

  group('the reminder', () {
    DateTime at(DateTime usedUpAt) =>
        ReminderTime.at(usedUpAt: usedUpAt, backAt: _nextMonday);

    test('on Monday, at the time they were used up, between 8 and 20', () {
      expect(
        at(DateTime(2026, 12, 22, 15, 20)),
        DateTime(2026, 12, 28, 15, 20),
      );
      expect(at(DateTime(2026, 12, 22, 6)), DateTime(2026, 12, 28, 8));
      expect(at(DateTime(2026, 12, 25, 23)), DateTime(2026, 12, 28, 20));
      expect(at(DateTime(2026, 12, 27, 23)), DateTime(2026, 12, 28, 20));
    });

    test('a week that ends on Sunday evening here: as it ends, or on Monday '
        'when that is late', () {
      // The backend doesn't know the phone's timezone yet.
      DateTime at(int hour) => ReminderTime.at(
        usedUpAt: DateTime(2026, 12, 22, 15),
        backAt: DateTime(2026, 12, 27, hour),
      );
      expect(at(19), DateTime(2026, 12, 27, 19));
      expect(
        MinutesWords.reminding(MinutesPeriod.week, 'Emma', at(19)),
        'Emma erinnert dich am Sonntag um 19:00',
      );
      expect(at(21), DateTime(2026, 12, 28, 15));
    });

    test(
      'one set for tomorrow, from the days before, moves to Monday',
      () async {
        final phone = MemoryReminders();
        final marks = MemoryMinutesMarks(
          reminderOn: true,
          reminderAt: DateTime(2026, 12, 23, 15),
        );
        final desk = ReminderDesk(reminders: phone, marks: marks);
        final set = await desk.usedUp(
          minutes: _week(left: 0),
          now: _tuesday,
          tutor: 'Emma',
        );
        expect(set, DateTime(2026, 12, 28, 12));
        expect(phone.pending?.at, set);
        expect(
          phone.pending?.body,
          contains('Deine 10 Minuten sind wieder da.'),
        );
      },
    );
  });

  group('the words', () {
    test('of a week and of a day', () {
      const week = MinutesPeriod.week, day = MinutesPeriod.day;
      final monday = DateTime(2026, 12, 28, 19);
      expect(MinutesWords.fresh(week), 'jede Woche neu');
      expect(MinutesWords.freshEn(week), 'new every week');
      expect(
        MinutesWords.partly(week, 10),
        'diese Woche · ab Montag wieder 10',
      );
      expect(MinutesWords.partlyEn(week, 10), '10 again on Monday');
      expect(MinutesWords.back(week), 'am Montag wieder da');
      expect(MinutesWords.backEn(week), 'back on Monday');
      expect(
        MinutesWords.reminding(week, 'Emma', monday),
        'Emma erinnert dich am Montag um 19:00',
      );
      expect(
        MinutesWords.remindingEn(week, 'Emma', monday),
        'Emma will remind you on Monday at 19:00',
      );
      expect(
        _week(left: 0).usedUpLine,
        'Für diese Woche sind deine Minuten verbraucht. '
        'Am Montag sind sie wieder da.',
      );
      expect(
        _week(left: 0).usedUpLineEn,
        "This week's minutes are used. They're back on Monday.",
      );
      expect(MinutesWords.fresh(day), 'jeden Tag neu');
      expect(MinutesWords.partly(day, 10), 'für heute · morgen wieder 10');
      expect(MinutesWords.back(day), 'morgen wieder da');
    });
  });

  group('the tutor page', () {
    MinutesMemory heard() => MinutesMemory(
      MemoryMinutesMarks(
        giftHeard: true,
        filledDay: TodayProgress.dayOf(DateTime.now()),
      ),
    );

    testWidgets('fresh: new every week', (tester) async {
      await openTutorPage(tester, allowance: _thisWeek(), minutes: heard());
      expect(find.text('10'), findsOneWidget);
      expect(find.text('jede Woche neu'), findsOneWidget);
      expect(find.textContaining('Tag'), findsNothing);
    });

    testWidgets('some used: the rest of the week, 10 again on Monday', (
      tester,
    ) async {
      await openTutorPage(
        tester,
        allowance: _thisWeek(left: 360),
        minutes: heard(),
      );
      expect(find.text('6'), findsOneWidget);
      expect(find.text('diese Woche · ab Montag wieder 10'), findsOneWidget);
    });

    testWidgets('used up: back on Monday, and the reminder says so', (
      tester,
    ) async {
      final marks = MemoryMinutesMarks(giftHeard: true);
      await openTutorPage(
        tester,
        allowance: _thisWeek(left: 0),
        minutes: MinutesMemory(marks),
        reminder: ReminderDesk(reminders: MemoryReminders(), marks: marks),
      );
      expect(find.text('am Montag wieder da'), findsOneWidget);
      await tester.tap(find.text('Erinnere mich'));
      await frames(tester, 300);
      expect(
        find.textContaining('Nico erinnert dich am Montag um'),
        findsOneWidget,
      );
      expect(find.textContaining('morgen'), findsNothing);
    });

    testWidgets('a refused call: the week\'s line under the orb', (
      tester,
    ) async {
      final page = await openTutorPage(
        tester,
        allowance: _thisWeek(left: 100),
        minutes: heard(),
      );
      await tester.tap(find.byType(TutorOrb));
      await frames(tester, 300);
      // Another phone has used the rest meanwhile.
      page.session.refused = LiveRefused('allowance', _thisWeek(left: 0));
      page.session.show(status: LiveStatus.offline);
      await frames(tester, 300);
      expect(find.text(_thisWeek().usedUpLine), findsOneWidget);
    });

    testWidgets('in a call: an arc for each minute of the week', (
      tester,
    ) async {
      final page = await openTutorPage(
        tester,
        allowance: _thisWeek(left: 360),
        minutes: heard(),
      );
      await tester.tap(find.byType(TutorOrb));
      await frames(tester, 300);
      page.session.limits = LiveLimits(
        sessionId: 'c1',
        limitSeconds: 360,
        allowance: _thisWeek(left: 360),
      );
      page.session.show(status: LiveStatus.live);
      await frames(tester, 300);
      final wreath = tester.widget<MinuteWreath>(find.byType(MinuteWreath));
      expect(wreath.totalSeconds, 600);
      expect(wreath.leftSeconds, 360);
    });

    for (final tutor in Tutors.all) {
      testWidgets('${tutor.name} gives the week\'s minutes in words, once', (
        tester,
      ) async {
        final marks = MemoryMinutesMarks();
        final page = await openTutorPage(
          tester,
          tutor: tutor,
          allowance: _thisWeek(),
          minutes: MinutesMemory(marks),
        );
        await frames(tester, 1500);
        expect(page.lines, [tutor.lines.minutes.gift.clip]);
        expect(find.byType(SpokenText), findsOneWidget);
        expect(find.byType(MinutesOffer), findsNothing);
        expect(marks.giftHeard, isTrue);
      });

      testWidgets('${tutor.name}\'s recording says "jede Woche": left out '
          'where a day\'s minutes come back, and kept', (tester) async {
        final marks = MemoryMinutesMarks();
        final page = await openTutorPage(
          tester,
          tutor: tutor,
          allowance: _aDay(),
          minutes: MinutesMemory(marks),
        );
        await frames(tester, 1500);
        expect(page.lines, isEmpty);
        expect(find.byType(SpokenText), findsNothing);
        // The number counts up instead, and the offer stands.
        expect(find.byType(MinutesOffer), findsOneWidget);
        expect(marks.filledDay, TodayProgress.dayOf(DateTime.now()));
        expect(marks.giftHeard, isFalse);
      });
    }
  });
}
