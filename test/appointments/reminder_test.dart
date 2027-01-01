// The reminder on the evening before an appointment, or before the phone call
// about a letter: when it is set, moved and taken back, what it says, and its row
// on the page. (Its time under other time zones: evening_before_test. Beside the
// app's other notifications: course/notices_test. Its tap: appointments_in_app_test.)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/appointment_desk.dart';
import 'package:german_tutor_mobile/appointments/appointment_parts.dart';
import 'package:german_tutor_mobile/appointments/appointments_place.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/doc_store.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';

import '../course/fake_sound.dart';
import '../places/fake_host.dart';
import 'appointments_harness.dart';

void main() {
  late AppointmentsBackend backend;
  late MemoryAppointmentAlerts alerts;

  group('is set', () {
    late AppDatabase db;
    late DocStore docs;
    late FakeHost host;

    setUp(() async {
      backend = AppointmentsBackend();
      (db, docs) = await phone();
      host = FakeHost(
        features: {'appointments'},
        api: backend.api(),
        docs: docs,
        now: now,
      );
      alerts = MemoryAppointmentAlerts();
    });
    tearDown(() => db.close());

    Future<AppointmentDesk> loaded() async {
      final desk = AppointmentDesk(host: () => host, alerts: alerts);
      await desk.load();
      return desk;
    }

    /// Made, or changed with its [id]. (The notifications follow on their own.)
    Future<void> save(
      AppointmentDesk desk,
      DateTime at, {
      String place = 'bank',
      String? id,
      bool dayOnly = false,
    }) async {
      final saved = await desk.save(
        id: id,
        place: desk.placeOf(place)!,
        at: at,
        dayOnly: dayOnly,
        matter: 'Konto',
      );
      expect(saved, Saved.yes);
      await pumpEventQueue();
    }

    final monday = DateTime(2026, 12, 28, 9, 30);
    final tomorrow = DateTime(2026, 12, 25, 9, 30);

    test(
      'for 18:00 on the evening before, and names nothing private',
      () async {
        final desk = await loaded();
        await save(desk, monday);
        final one = alerts.evenings.single;
        expect(one.at, DateTime(2026, 12, 27, 18));
        expect((one.item, one.call), (desk.coming.single.id, false));
        expect(one.title, 'Nico');
        expect(one.body, 'Morgen hast du einen Termin. Noch einmal üben?');
        for (final private in ['Bank', 'Konto', 'Zu mir']) {
          expect('${one.title} ${one.body}', isNot(contains(private)));
        }
      },
    );

    test('with English for A0 and A1', () async {
      host.level = CefrLevel.a1;
      await save(await loaded(), monday);
      expect(
        alerts.evenings.single.body,
        'Morgen hast du einen Termin. Noch einmal üben?\n'
        'You have an appointment tomorrow. Practise once more?',
      );
    });

    test('for a call about a letter, beside the appointment\'s', () async {
      final desk = await loaded();
      await save(desk, monday);
      await save(
        desk,
        DateTime(2026, 12, 28, 12),
        place: 'brief_zahlung',
        dayOnly: true,
      );
      expect(
        [for (final e in alerts.evenings) (e.call, e.at, e.body)],
        [
          (
            false,
            DateTime(2026, 12, 27, 18),
            'Morgen hast du einen Termin. Noch einmal üben?',
          ),
          (
            true,
            DateTime(2026, 12, 27, 18),
            'Morgen ist dein Anruf. Noch einmal üben?',
          ),
        ],
      );
    });

    test('made at 19:00 for tomorrow: none comes', () async {
      host.now = DateTime(2026, 12, 24, 19);
      final desk = await loaded();
      await save(desk, tomorrow);
      expect(desk.coming, hasLength(1));
      expect(desk.remindsAt(desk.coming.single), isNull);
      expect(alerts.evenings, isEmpty);
    });

    test('moved with the appointment', () async {
      final desk = await loaded();
      await save(desk, monday);
      final id = desk.coming.single.id;
      await save(desk, DateTime(2026, 12, 30, 14), id: id);
      expect(alerts.evenings.single.at, DateTime(2026, 12, 29, 18));
      // To tomorrow, late in the evening: it can't come any more.
      host.now = DateTime(2026, 12, 24, 21);
      await save(desk, tomorrow, id: id);
      expect(alerts.evenings, isEmpty);
    });

    test('gone with the appointment', () async {
      final desk = await loaded();
      await save(desk, monday);
      expect(await desk.delete(desk.coming.single), isTrue);
      expect(alerts.evenings, isEmpty);
    });

    test('deleted in the settings: gone, too', () async {
      await save(await loaded(), monday);
      backend.appointments.clear();
      await AppointmentDesk.readAnew(host, alerts);
      expect(alerts.evenings, isEmpty);
    });

    test('never for one that is over', () async {
      await save(await loaded(), monday);
      host.now = DateTime(2026, 12, 28, 11);
      await loaded();
      expect(alerts.evenings, isEmpty);
    });

    test('switched off for this one alone, and for good', () async {
      final desk = await loaded();
      await save(desk, monday);
      await save(
        desk,
        DateTime(2026, 12, 29, 12),
        place: 'brief_zahlung',
        dayOnly: true,
      );
      final [one, call] = desk.coming;
      await desk.setReminder(one, on: false);
      expect(alerts.evenings.single.item, call.id);
      // Also in the next run, and when it is moved.
      final later = await loaded();
      expect(later.wantsReminder(later.coming.first), isFalse);
      await save(later, DateTime(2026, 12, 30, 9), id: one.id);
      expect(alerts.evenings.single.item, call.id);
      await later.setReminder(
        later.coming.firstWhere((a) => a.id == one.id),
        on: true,
      );
      expect(alerts.evenings, hasLength(2));
      expect(docs.peek(AppointmentDesk.quietKey)!.json, isEmpty);
    });

    test('the switch goes with the appointment', () async {
      final desk = await loaded();
      await save(desk, monday);
      await desk.setReminder(desk.coming.single, on: false);
      expect(docs.peek(AppointmentDesk.quietKey)!.json, hasLength(1));
      await desk.delete(desk.coming.single);
      expect(docs.peek(AppointmentDesk.quietKey)!.json, isEmpty);
      await save(desk, monday);
      expect(alerts.evenings, hasLength(1));
    });

    test('anew when the app is back, without a connection', () async {
      await save(await loaded(), monday);
      alerts.evenings = const [];
      backend.reachable = false;
      await AppointmentDesk.appIsBack(host, alerts);
      expect(alerts.evenings.single.at, DateTime(2026, 12, 27, 18));
      expect(alerts.pending, isNotNull);
    });

    test('and never on a phone that has none to come', () async {
      var asked = 0;
      await AppointmentDesk.appIsBack(host, _Counts(() => asked++));
      expect(asked, 0);
    });
  });

  group('on the page', () {
    late FakeHost host;
    const row = 'Erinnerung am Abend vorher um 18\u00a0Uhr';

    setUp(() {
      useSound();
      backend = AppointmentsBackend()..all = real;
      alerts = MemoryAppointmentAlerts();
    });

    Future<void> open(
      WidgetTester tester, {
      DateTime? clock,
      CefrLevel level = CefrLevel.a2,
      Brightness brightness = Brightness.light,
      String place = 'buergeramt',
      String reason = 'wohnung_anmelden',
    }) async {
      backend.appointments['a1'] = realOne(place, reason);
      host = FakeHost(
        features: {'appointments'},
        api: backend.api(),
        now: clock ?? now,
        level: level,
      );
      await show(
        tester,
        AppointmentsPlace(alerts: () => alerts).page(host, close: () {}),
        brightness: brightness,
      );
    }

    bool isOn(WidgetTester tester) =>
        tester.widget<TickRow>(find.widgetWithText(TickRow, row)).ticked;
    Future<void> tap(WidgetTester tester) async {
      await tester.ensureVisible(find.text(row));
      await settle(tester);
      await tester.tap(find.text(row));
      await settle(tester);
    }

    testWidgets('says when it comes, and switches it off and on', (
      tester,
    ) async {
      await open(tester);
      expect(isOn(tester), isTrue);
      expect(alerts.evenings, hasLength(1));
      await tap(tester);
      expect(isOn(tester), isFalse);
      expect(alerts.evenings, isEmpty);
      await tap(tester);
      expect(isOn(tester), isTrue);
      expect(alerts.evenings.single.at, DateTime(2026, 12, 24, 18));
      // (The phone had allowed it: nobody is asked again.)
      expect(alerts.asked, 0);
    });

    testWidgets('isn\'t there when none can come any more', (tester) async {
      await open(tester, clock: DateTime(2026, 12, 24, 19));
      expect(find.text('Deine drei Sätze'), findsOneWidget);
      expect(find.text(row), findsNothing);
      expect(alerts.evenings, isEmpty);
    });

    testWidgets('promises nothing while the phone allows nothing', (
      tester,
    ) async {
      alerts.allowed = false;
      await open(tester);
      expect(isOn(tester), isFalse);
      expect(find.textContaining('Mitteilungen sind aus.'), findsOneWidget);
      // A tap asks the phone.
      await tap(tester);
      expect(alerts.asked, 1);
      expect(isOn(tester), isFalse);
      // Allowed in the phone's settings meanwhile, and back in the app.
      alerts.allowed = true;
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      expect(isOn(tester), isTrue);
      expect(find.textContaining('Mitteilungen sind aus.'), findsNothing);
    });

    group('pictures', () {
      Future<void> picture(WidgetTester tester, String name) async {
        await Scrollable.ensureVisible(
          tester.element(find.text(row)),
          alignment: 0.5,
        );
        await tester.pump(const Duration(seconds: 1));
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/$name.png'),
        );
      }

      testWidgets('on, with help', (tester) async {
        await open(tester, level: CefrLevel.a1);
        await picture(tester, 'reminder_help_light');
      });

      testWidgets('not allowed by the phone, in the dark', (tester) async {
        alerts.allowed = false;
        await open(
          tester,
          brightness: Brightness.dark,
          place: 'brief_unterlagen',
          reason: 'welche',
        );
        await picture(tester, 'reminder_not_allowed_dark');
      });
    });
  });
}

/// Counts whatever is asked of the phone.
class _Counts extends MemoryAppointmentAlerts {
  _Counts(this.count);

  final void Function() count;

  @override
  Future<void> remind(List<EveningReminder> all) async => count();

  @override
  Future<void> cancel() async => count();
}
