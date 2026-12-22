import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/minutes_marks.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/settings/settings_store.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/settings/settings_parts.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

/// `/v1/me` at one level, nothing chosen.
class _Me implements SettingsSource {
  @override
  Future<LearnerSettings> readSettings() async =>
      LearnerSettings.fromJson({'level': 'B1', 'topics': <String>[]});

  @override
  Future<LearnerSettings> saveSetting(Map<String, Object?> patch) =>
      readSettings();
}

const _label = SettingsScreen.reminderLabel;

Finder get _row =>
    find.byWidgetPredicate((w) => w is SettingRow && w.label == _label);

String _value(WidgetTester tester) => tester.widget<SettingRow>(_row).value;

Finder _option(String text) => find.descendant(
  of: _row,
  matching: find.byWidgetPredicate((w) => w is SettingOption && w.text == text),
);

Future<void> _settle(WidgetTester tester, [int ms = 1400]) async {
  for (var t = 0; t < ms; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _open(WidgetTester tester, ReminderDesk? desk) async {
  tester.view.physicalSize = const Size(390, 844) * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final presence = TutorPresence(tutor: Tutors.emma);
  final store = SettingsStore(_Me(), ownerId: 'mia');
  addTearDown(() {
    store.dispose();
    presence.dispose();
  });
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: SettingsScreen(
        presence: presence,
        store: store,
        onClose: () {},
        reminder: desk,
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _choose(WidgetTester tester, String option) async {
  await tester.ensureVisible(_row);
  await tester.pump();
  await tester.tap(find.descendant(of: _row, matching: find.text(_label)));
  await _settle(tester, 900);
  await tester.ensureVisible(_option(option));
  await tester.tap(_option(option));
  await _settle(tester, 900);
}

void main() {
  testWidgets('no reminder to offer: no row', (tester) async {
    await _open(tester, null);
    expect(_row, findsNothing);
  });

  testWidgets('"an" asks the phone, "aus" takes the reminder back', (
    tester,
  ) async {
    final phone = MemoryReminders();
    final marks = MemoryMinutesMarks();
    await _open(tester, ReminderDesk(reminders: phone, marks: marks));
    expect(_value(tester), SettingsScreen.off);
    await _choose(tester, SettingsScreen.on);
    expect(phone.asked, 1);
    expect(marks.reminderOn, isTrue);
    expect(_value(tester), SettingsScreen.on);

    phone.pending = (at: DateTime(2999), title: 'Emma', body: '');
    marks.reminderAt = DateTime(2999);
    await _choose(tester, SettingsScreen.off);
    expect(marks.reminderOn, isFalse);
    expect(phone.pending, isNull);
    expect(_value(tester), SettingsScreen.off);
  });

  for (final (period, words) in [
    (MinutesPeriod.week, 'Am Montag, wenn sie wieder da sind'),
    (MinutesPeriod.day, 'Am nächsten Tag, wenn sie wieder da sind'),
  ]) {
    testWidgets('it says when they are back: $words', (tester) async {
      await _open(
        tester,
        ReminderDesk(
          reminders: MemoryReminders(),
          marks: MemoryMinutesMarks(),
          period: period,
        ),
      );
      await tester.ensureVisible(_row);
      await tester.pump();
      await tester.tap(find.descendant(of: _row, matching: find.text(_label)));
      await _settle(tester, 900);
      expect(find.text(words), findsOneWidget);
    });
  }

  testWidgets('the phone won\'t notify: it stays off, and says where to '
      'allow it', (tester) async {
    final phone = MemoryReminders(allowed: false);
    final marks = MemoryMinutesMarks();
    await _open(tester, ReminderDesk(reminders: phone, marks: marks));
    await _choose(tester, SettingsScreen.on);
    expect(marks.reminderOn, isFalse);
    expect(find.text(MinutesWords.remindOff), findsOneWidget);
    await _settle(tester, 6000);
  });
}
