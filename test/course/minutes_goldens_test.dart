// The week's minutes on the tutor page as they look (2026-12-18, "deine 10
// Minuten"; a week's since 2026-12-22): the offer under the tutor and the plain orb, fresh,
// partly used with a Sprechzeit offered, used up with the reminder off and
// on; with English for A0–A1, light and dark, on a small phone with large
// text. (Rive doesn't draw in tests: the tutor is their light alone.)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/minutes_marks.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/course/sprechzeit.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';

import '../screens/cheat_sheet_harness.dart' as stage;
import '../topics/fake_topics.dart';
import 'fake_sound.dart';

LiveAllowance _week({int left = 600}) => LiveAllowance(
  limited: true,
  period: MinutesPeriod.week,
  totalSeconds: 600,
  leftSeconds: left,
  minCallSeconds: 45,
  missionSeconds: 240,
  freeSeconds: 900,
  startsAt: DateTime.now().subtract(const Duration(days: 2)).toUtc(),
  renewsAt: DateTime.utc(2999, 1, 7),
  todaySeconds: 600 - left,
);

Topic _unit(String id) =>
    TopicList.fromJson(listJson()).topics.firstWhere((t) => t.id == id);

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await expectLater(
    find.byType(LiveTutorScreen),
    matchesGoldenFile('goldens/minutes_$name.png'),
  );
}

void main() {
  // Heard, and lit this week: the offer as it stands.
  MinutesMemory heard() => MinutesMemory(
    MemoryMinutesMarks(
      giftHeard: true,
      filledDay: TodayProgress.dayOf(DateTime.now()),
    ),
  );

  testWidgets('fresh, Emma, A0 (English), light', (tester) async {
    await stage.openTutorPage(
      tester,
      tutor: Tutors.emma,
      level: CefrLevel.a0,
      allowance: _week(),
      minutes: heard(),
    );
    await _shot(tester, 'fresh_emma_a0_light');
  });

  testWidgets('fresh, Emma, B1, light', (tester) async {
    await stage.openTutorPage(
      tester,
      tutor: Tutors.emma,
      level: CefrLevel.b1,
      allowance: _week(),
      minutes: heard(),
    );
    await _shot(tester, 'fresh_emma_b1_light');
  });

  testWidgets('partly used, Emma, A0 (its longest lines), light', (
    tester,
  ) async {
    await stage.openTutorPage(
      tester,
      tutor: Tutors.emma,
      level: CefrLevel.a0,
      size: const Size(375, 812),
      allowance: _week(left: 360),
      minutes: heard(),
    );
    await _shot(tester, 'partly_emma_a0_light');
  });

  testWidgets('partly used, a Sprechzeit offered, Nico, dark', (tester) async {
    useSound(clips: FakeUnitClips());
    await stage.openTutorPage(
      tester,
      tutor: Tutors.nico,
      level: CefrLevel.a2,
      brightness: Brightness.dark,
      allowance: _week(left: 360),
      minutes: heard(),
      offer: SprechzeitOffer(topic: _unit('baecker'), minutes: 4),
    );
    await _shot(tester, 'partly_offer_nico_dark');
  });

  testWidgets('used up, the reminder offered, Emma, light', (tester) async {
    final marks = MemoryMinutesMarks(giftHeard: true);
    await stage.openTutorPage(
      tester,
      tutor: Tutors.emma,
      level: CefrLevel.a2,
      allowance: _week(left: 0),
      minutes: MinutesMemory(
        marks..filledDay = TodayProgress.dayOf(DateTime.now()),
      ),
      reminder: ReminderDesk(reminders: MemoryReminders(), marks: marks),
    );
    await _shot(tester, 'used_up_emma_light');
  });

  testWidgets('used up, the reminder on, Nico, A1, dark', (tester) async {
    final marks = MemoryMinutesMarks(
      giftHeard: true,
      reminderOn: true,
      reminderAt: DateTime.utc(2999, 1, 7, 18),
    );
    await stage.openTutorPage(
      tester,
      tutor: Tutors.nico,
      level: CefrLevel.a1,
      brightness: Brightness.dark,
      allowance: _week(left: 0),
      minutes: MinutesMemory(
        marks..filledDay = TodayProgress.dayOf(DateTime.now()),
      ),
      reminder: ReminderDesk(reminders: MemoryReminders(), marks: marks),
    );
    await _shot(tester, 'used_up_reminder_nico_a1_dark');
  });

  testWidgets('used up, writing goes on, Emma, A1, light', (tester) async {
    final marks = MemoryMinutesMarks(giftHeard: true);
    await stage.openTutorPage(
      tester,
      tutor: Tutors.emma,
      level: CefrLevel.a1,
      allowance: _week(left: 0),
      minutes: MinutesMemory(
        marks..filledDay = TodayProgress.dayOf(DateTime.now()),
      ),
      reminder: ReminderDesk(reminders: MemoryReminders(), marks: marks),
      onWriting: () {},
    );
    await _shot(tester, 'used_up_writing_emma_a1_light');
  });

  testWidgets('a small phone, large text: one row', (tester) async {
    await stage.openTutorPage(
      tester,
      tutor: Tutors.emma,
      level: CefrLevel.a1,
      size: const Size(375, 667),
      textScale: 1.5,
      allowance: _week(left: 420),
      minutes: heard(),
    );
    await _shot(tester, 'compact_emma_large');
  });
}
