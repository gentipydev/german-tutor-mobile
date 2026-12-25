import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/minutes_marks.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/spoken_text.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/minute_wreath.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/minutes_offer.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/time_ring.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

import '../screens/cheat_sheet_harness.dart'
    show FakeMic, FakeSession, SilentVoice, frames;

/// A day's minutes, as a backend from before the week counts them (a week's:
/// weekly_minutes_test.dart): [left] of 600 seconds, back whole at [resets].
LiveAllowance day({
  int left = 600,
  DateTime? resets,
  MinutesPeriod period = MinutesPeriod.day,
}) => LiveAllowance(
  limited: true,
  period: period,
  totalSeconds: 600,
  leftSeconds: left,
  minCallSeconds: 45,
  missionSeconds: 240,
  freeSeconds: 900,
  startsAt: DateTime.now().subtract(const Duration(hours: 1)).toUtc(),
  renewsAt: (resets ?? DateTime.utc(2999)).toUtc(),
  todaySeconds: 600 - left,
);

/// A week's minutes: what the tutors' recorded gift speaks of.
LiveAllowance week() => day(period: MinutesPeriod.week);

/// The tutor page, its minutes changeable ([minutes]).
class _Page {
  final sessions = <FakeSession>[];
  final lines = <String>[];
  final voices = <SilentVoice>[];
  late final ValueNotifier<LiveAllowance?> minutes;
  FakeSession get session => sessions.single;
}

/// A voice that takes [delay] to load, as a cold start's first clip can.
class _SlowVoice extends SilentVoice {
  _SlowVoice(super.asset, super.lipSync, {super.track, required this.delay});

  final Duration delay;

  @override
  Future<bool> load() async {
    await Future<void>.delayed(delay);
    return true;
  }
}

Future<_Page> _open(
  WidgetTester tester, {
  LiveAllowance? allowance,
  MinutesMemory? memory,
  ReminderDesk? reminder,
  VoidCallback? onWriting,
  bool help = false,
  Size size = const Size(402, 874),
  double textScale = 1,
  Duration? slowVoice,
}) async {
  final page = _Page()..minutes = ValueNotifier(allowance);
  addTearDown(page.minutes.dispose);
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final presence = TutorPresence(tutor: Tutors.nico);
  addTearDown(presence.dispose);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: ValueListenableBuilder<LiveAllowance?>(
        valueListenable: page.minutes,
        builder: (context, allowance, _) => LiveTutorScreen(
          presence: presence,
          micAccess: FakeMic(MicPermission.granted),
          help: help,
          allowance: allowance,
          minutes: memory,
          reminder: reminder,
          onWriting: onWriting,
          lineVoice: (asset, lipSync, {track}) {
            page.lines.add(asset);
            final voice = slowVoice == null
                ? SilentVoice(asset, lipSync, track: track)
                : _SlowVoice(asset, lipSync, track: track, delay: slowVoice);
            page.voices.add(voice);
            return voice;
          },
          session: (lipSync, director) {
            final s = FakeSession(lipSync, director);
            page.sessions.add(s);
            return s;
          },
        ),
      ),
    ),
  );
  await frames(tester, 800);
  return page;
}

MinutesMemory _heard({String? filledDay, MinutesMarks? marks}) => MinutesMemory(
  marks ??
      MemoryMinutesMarks(
        giftHeard: true,
        filledDay: filledDay ?? TodayProgress.dayOf(DateTime.now()),
      ),
);

MinutesOffer _offer(WidgetTester tester) =>
    tester.widget<MinutesOffer>(find.byType(MinutesOffer));

void main() {
  group('the words', () {
    test('a gift, never a quota or a price', () {
      expect(MinutesWords.title(10, 'Emma'), 'deine Minuten mit Emma');
      expect(MinutesWords.title(1, 'Emma'), 'deine Minute mit Emma');
      expect(MinutesWords.titleEn(10, 'Emma'), 'your minutes with Emma');
      expect(MinutesWords.clock(DateTime(2026, 12, 19, 7, 5)), '07:05');
      for (final words in [
        for (final period in MinutesPeriod.values) ...[
          MinutesWords.fresh(period),
          MinutesWords.partly(period, 10),
          MinutesWords.back(period),
          MinutesWords.usedUp(period),
          MinutesWords.reminding(period, 'Emma', DateTime(2026, 12, 28)),
          MinutesWords.remindWhen(period),
        ],
        MinutesWords.backBody(10),
      ]) {
        expect(words, isNot(matches(RegExp('gratis|kostenlos|Sprechzeit'))));
      }
    });
  });

  group('the arcs', () {
    test('a call spends the day\'s minutes', () {
      // Half of a 4-minute Sprechzeit gone, of a full day.
      expect(
        MinuteWreath.valuesFor(leftSeconds: 600, share: 0.5, callSeconds: 240),
        (left: 480.0, bright: 120.0),
      );
      // A free call of all that was left, at its end.
      expect(
        MinuteWreath.valuesFor(leftSeconds: 360, share: 0, callSeconds: 360),
        (left: 0.0, bright: 0.0),
      );
    });
  });

  group('the reminder', () {
    test('the next day at the same time, between 8 and 20 o\'clock', () {
      final back = DateTime(2026, 12, 19);
      expect(
        ReminderTime.at(usedUpAt: DateTime(2026, 12, 18, 15, 20), backAt: back),
        DateTime(2026, 12, 19, 15, 20),
      );
      expect(
        ReminderTime.at(usedUpAt: DateTime(2026, 12, 18, 6, 10), backAt: back),
        DateTime(2026, 12, 19, 8),
      );
      expect(
        ReminderTime.at(usedUpAt: DateTime(2026, 12, 18, 23, 30), backAt: back),
        DateTime(2026, 12, 19, 20),
      );
      // Across the end of a month and a year.
      expect(
        ReminderTime.at(
          usedUpAt: DateTime(2026, 12, 31, 12),
          backAt: DateTime(2027),
        ),
        DateTime(2027, 1, 1, 12),
      );
    });

    test('never before the minutes are back', () {
      expect(
        ReminderTime.at(
          usedUpAt: DateTime(2026, 12, 18, 9),
          backAt: DateTime(2026, 12, 19, 10),
        ),
        DateTime(2026, 12, 19, 10),
      );
    });

    test('asked once, set once a day, taken back by a call or "aus"', () async {
      final phone = MemoryReminders(allowed: false);
      final marks = MemoryMinutesMarks();
      final desk = ReminderDesk(reminders: phone, marks: marks);
      expect(await desk.turnOn(), isFalse);
      expect(desk.on, isFalse);
      phone.allowed = true;
      expect(await desk.turnOn(), isTrue);
      expect(desk.on, isTrue);

      final now = DateTime(2026, 12, 18, 15, 20);
      final used = day(left: 0, resets: DateTime(2026, 12, 19));
      final at = await desk.usedUp(minutes: used, now: now, tutor: 'Emma');
      expect(at, DateTime(2026, 12, 19, 15, 20));
      expect(phone.pending?.title, 'Emma');
      expect(
        phone.pending?.body,
        'Deine 10 Minuten sind wieder da. Lass uns sprechen!',
      );
      // Seen used up again later that day: the same reminder stays.
      final later = await desk.usedUp(
        minutes: used,
        now: now.add(const Duration(hours: 3)),
        tutor: 'Emma',
      );
      expect(later, at);
      expect(desk.pendingAt(now), at);

      await desk.callStarts();
      expect(phone.pending, isNull);
      expect(marks.reminderAt, isNull);

      await desk.usedUp(minutes: used, now: now, tutor: 'Emma', help: true);
      expect(phone.pending?.body, contains("Your 10 minutes are back."));
      await desk.turnOff();
      expect(phone.pending, isNull);
      expect(desk.on, isFalse);
      expect(await desk.usedUp(minutes: used, now: now, tutor: 'Emma'), isNull);
    });
  });

  group('the tutor page', () {
    testWidgets('the day\'s minutes stand under the tutor; the orb plain, no '
        'arcs around it, no line under it', (tester) async {
      await _open(tester, allowance: day(), memory: _heard());
      expect(find.text('10'), findsOneWidget);
      expect(find.text('deine Minuten mit Nico'), findsOneWidget);
      expect(find.text('jeden Tag neu'), findsOneWidget);
      expect(find.byType(MinuteWreath), findsNothing);
      expect(find.byType(TimeRing), findsNothing);
      expect(
        tester.widget<TutorOrb>(find.byType(TutorOrb)).state,
        OrbState.inviting,
      );
      expect(find.textContaining('Sprechzeit'), findsNothing);
    });

    testWidgets('the offer is under the tutor\'s figure, never over it, and '
        'over the orb', (tester) async {
      await _open(tester, allowance: day(left: 360), memory: _heard());
      final number = tester.getRect(find.text('6'));
      final orb = tester.getRect(find.byType(TutorOrb));
      final face = tester.getRect(find.byType(TutorCharacter));
      expect(number.bottom, lessThan(orb.top));
      expect(number.top, greaterThan(face.top + face.height / 2));
    });

    testWidgets('without limits: no offer, the orb plain', (tester) async {
      await _open(tester, memory: _heard());
      expect(find.byType(MinutesOffer), findsNothing);
      expect(find.byType(MinuteWreath), findsNothing);
      expect(find.byType(TimeRing), findsNothing);
    });

    testWidgets('English under it for A0–A1', (tester) async {
      await _open(tester, allowance: day(), memory: _heard(), help: true);
      expect(
        find.text('your minutes with Nico · new every day'),
        findsOneWidget,
      );
    });

    testWidgets('the first time, the tutor gives them in words; the offer '
        'rises in after, and it is never said again', (tester) async {
      final marks = MemoryMinutesMarks();
      final page = await _open(
        tester,
        allowance: week(),
        memory: MinutesMemory(marks),
      );
      // The offer waits for the words.
      expect(find.byType(MinutesOffer), findsNothing);
      await frames(tester, 500);
      expect(page.lines, ['audio/minutes/gift.m4a']);
      expect(find.byType(SpokenText), findsOneWidget);
      expect(marks.giftHeard, isTrue);
      expect(marks.filledDay, TodayProgress.dayOf(DateTime.now()));
      // Through the line and its pause.
      await frames(tester, 7200);
      expect(find.byType(SpokenText), findsNothing);
      expect(find.text('10'), findsOneWidget);
      expect(find.text('jede Woche neu'), findsOneWidget);

      // The next visit: no words, the offer at once.
      await tester.pumpWidget(const SizedBox());
      final again = await _open(
        tester,
        allowance: week(),
        memory: MinutesMemory(marks),
      );
      await frames(tester, 1500);
      expect(again.lines, isEmpty);
      expect(find.text('10'), findsOneWidget);
    });

    testWidgets('a voice slow to load still speaks the gift: the words wait '
        'for it', (tester) async {
      final page = await _open(
        tester,
        allowance: week(),
        memory: MinutesMemory(MemoryMinutesMarks()),
        slowVoice: const Duration(milliseconds: 1800),
      );
      // The clip began loading as the page came in; nothing shows yet.
      expect(page.lines, ['audio/minutes/gift.m4a']);
      await frames(tester, 700);
      expect(find.byType(SpokenText), findsNothing);
      expect(find.byType(MinutesOffer), findsNothing);
      await frames(tester, 600);
      expect(find.byType(SpokenText), findsOneWidget);
      expect(page.voices.single.played, isTrue);
      await frames(tester, 7200);
      expect(find.text('10'), findsOneWidget);
    });

    testWidgets('a tap on the orb during the gift ends it and starts the '
        'call', (tester) async {
      final marks = MemoryMinutesMarks();
      final page = await _open(
        tester,
        allowance: week(),
        memory: MinutesMemory(marks),
      );
      await frames(tester, 1200);
      expect(find.byType(SpokenText), findsOneWidget);
      await tester.tap(find.byType(TutorOrb));
      await frames(tester, 400);
      expect(page.session.starts, 1);
      expect(find.byType(SpokenText), findsNothing);
      expect(marks.giftHeard, isTrue);
    });

    testWidgets('a new day\'s minutes light up once, then not again that '
        'day', (tester) async {
      final memory = _heard(filledDay: '2026-01-01');
      await _open(tester, allowance: day(), memory: memory);
      await frames(tester, 1200);
      expect(memory.marks.filledDay, TodayProgress.dayOf(DateTime.now()));
      expect(find.text('10'), findsOneWidget);
      expect(memory.fillDue(day(), DateTime.now()), isFalse);
    });

    testWidgets('after a call its last words rest, then the number rolls on '
        'to what is left', (tester) async {
      final page = await _open(tester, allowance: day(), memory: _heard());
      await tester.tap(find.byType(TutorOrb));
      await frames(tester, 300);
      page.session.limits = LiveLimits(
        sessionId: 'c1',
        limitSeconds: 600,
        allowance: day(),
      );
      page.session.show(status: LiveStatus.live, tutor: 'Hallo Ana!');
      await frames(tester, 300);
      expect(find.byType(MinutesOffer), findsNothing);
      // Its time runs around the orb, and goes with it.
      expect(find.byType(MinuteWreath), findsOneWidget);
      page.session.show(status: LiveStatus.offline);
      await frames(tester, 400); // it fades out
      expect(find.byType(MinuteWreath), findsNothing);
      // The backend says what is left.
      page.minutes.value = day(left: 360);
      await frames(tester, 2900);
      expect(find.text('Hallo Ana!'), findsOneWidget);
      expect(find.byType(MinutesOffer), findsNothing);
      await frames(tester, 3800);
      expect(find.text('Hallo Ana!'), findsNothing);
      await frames(tester, 1000);
      expect(_offer(tester).minutes, 6);
      expect(find.text('für heute · morgen wieder 10'), findsOneWidget);
    });

    testWidgets('used up: a quiet orb, back tomorrow, and the reminder one '
        'tap away', (tester) async {
      final phone = MemoryReminders();
      final marks = MemoryMinutesMarks(giftHeard: true);
      final resets = DateTime.now().add(const Duration(hours: 6));
      await _open(
        tester,
        allowance: day(left: 0, resets: resets),
        memory: MinutesMemory(marks),
        reminder: ReminderDesk(reminders: phone, marks: marks),
      );
      expect(
        tester.widget<TutorOrb>(find.byType(TutorOrb)).state,
        OrbState.resting,
      );
      expect(find.byType(MinuteWreath), findsNothing);
      expect(find.text('morgen wieder da'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      await tester.tap(find.text('Erinnere mich'));
      await frames(tester, 400);
      expect(phone.asked, 1);
      expect(marks.reminderOn, isTrue);
      expect(phone.pending?.title, 'Nico');
      expect(
        find.textContaining('Nico erinnert dich morgen um'),
        findsOneWidget,
      );
      expect(find.text('Erinnere mich'), findsNothing);
    });

    testWidgets('used up: writing goes on, beside the reminder', (
      tester,
    ) async {
      final resets = DateTime.now().add(const Duration(hours: 6));
      for (final (size, scale, help) in [
        (const Size(402, 874), 1.0, false),
        (const Size(320, 568), 1.0, true),
        (const Size(360, 640), 1.5, true),
      ]) {
        final marks = MemoryMinutesMarks(giftHeard: true);
        var opened = 0;
        final page = await _open(
          tester,
          size: size,
          textScale: scale,
          help: help,
          allowance: day(left: 0, resets: resets),
          memory: MinutesMemory(marks),
          reminder: ReminderDesk(reminders: MemoryReminders(), marks: marks),
          onWriting: () => opened++,
        );
        expect(tester.takeException(), isNull, reason: '$size, $scale');
        final writing = find.text('Schreiben geht weiter.');
        expect(
          find.text('You can keep writing.'),
          help ? findsOneWidget : findsNothing,
        );
        await tester.tap(writing);
        expect(opened, 1);
        // The reminder's line comes; writing stays.
        await tester.tap(find.text('Erinnere mich'));
        await frames(tester, 300);
        expect(find.textContaining('erinnert dich morgen'), findsOneWidget);
        expect(writing, findsOneWidget);
        // The minutes are back.
        page.minutes.value = day(left: 600);
        await frames(tester, 600);
        expect(writing, findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('writing isn\'t offered while there are minutes, or without a '
        'page for it', (tester) async {
      final resets = DateTime.now().add(const Duration(hours: 6));
      for (final (left, onWriting) in [(300, () {}), (0, null)]) {
        await _open(
          tester,
          allowance: day(left: left, resets: resets),
          memory: _heard(),
          onWriting: onWriting,
        );
        expect(find.text('Schreiben geht weiter.'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('the phone won\'t notify: it says where to allow it', (
      tester,
    ) async {
      final phone = MemoryReminders(allowed: false);
      final marks = MemoryMinutesMarks(giftHeard: true);
      await _open(
        tester,
        allowance: day(
          left: 0,
          resets: DateTime.now().add(const Duration(hours: 6)),
        ),
        memory: MinutesMemory(marks),
        reminder: ReminderDesk(reminders: phone, marks: marks),
      );
      await tester.tap(find.text('Erinnere mich'));
      await frames(tester, 600);
      expect(find.text(MinutesWords.remindOff), findsOneWidget);
      expect(marks.reminderOn, isFalse);
      expect(phone.pending, isNull);
      await frames(tester, 5000);
    });

    testWidgets('a call with minutes to spend takes the reminder back', (
      tester,
    ) async {
      final phone = MemoryReminders();
      final marks = MemoryMinutesMarks(giftHeard: true, reminderOn: true)
        ..reminderAt = DateTime.now().add(const Duration(hours: 2));
      phone.pending = (at: marks.reminderAt!, title: 'Nico', body: '');
      final page = await _open(
        tester,
        allowance: day(),
        memory: MinutesMemory(marks),
        reminder: ReminderDesk(reminders: phone, marks: marks),
      );
      await tester.tap(find.byType(TutorOrb));
      await frames(tester, 300);
      expect(page.session.starts, 1);
      expect(phone.pending, isNull);
      expect(marks.reminderAt, isNull);
    });

    testWidgets('on a small phone with large text it is one row, and the '
        'tutor doesn\'t move for it', (tester) async {
      await _open(
        tester,
        allowance: day(),
        memory: _heard(),
        size: const Size(375, 667),
        textScale: 1.6,
      );
      expect(find.byType(MinutesOffer), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
