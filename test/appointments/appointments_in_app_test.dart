import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/appointments_page.dart';
import 'package:german_tutor_mobile/appointments/appointments_place.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/facts/facts_place.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/places/place.dart';
import 'package:german_tutor_mobile/places/places.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/widgets/hub/today_card.dart';

import '../data/fake_backend.dart';
import '../places/gate_harness.dart';
import 'appointments_harness.dart' show AppointmentsBackend, account, both;

/// The learner's own appointment through the whole app: the menu, the page,
/// the call, Heute, the settings; and nothing of it while it is switched off.
/// (The app's clock here: Thursday, 17 December 2026, 14:00.)
void main() {
  late MemoryAppointmentAlerts alerts;
  late List<Place> mine;

  setUp(() {
    alerts = MemoryAppointmentAlerts();
    mine = [AppointmentsPlace(alerts: () => alerts), const FactsPlace()];
  });

  FakeBackend backend({String at = '2026-12-18T09:00:00Z'}) {
    final facts = [
      {
        'id': 'f1',
        'kind': 'plan',
        'text_de': 'Termin bei der Bank',
        'happens_at': at,
        'day_only': false,
      },
    ];
    return FakeBackend()
      ..also['GET /v1/appointments/situations'] = ((_) => {
        'situations': AppointmentsBackend.places,
      })
      ..also['GET /v1/appointments'] = ((_) => {
        'appointments': [
          {
            'id': 'a1',
            'situation': 'bank',
            'at': at,
            'day_only': false,
            'over_at': DateTime.parse(at)
                .add(const Duration(hours: 1))
                .toIso8601String(),
            'asked': false,
            'personal': true,
            'kept': true,
            'scene': both('Du bist in der Bank.', 'You are at the bank.'),
            'phrases': [account, account, account],
          },
        ],
      })
      ..also['GET /v1/me/facts'] = ((_) => {'facts': facts});
  }

  Future<void> close(GateApp app) async {
    await app.tester.tap(find.byIcon(Icons.close_rounded).hitTestable().first);
    await app.settle();
  }

  test('the app asks the backend for both', () {
    expect(featuresOf(places), containsAll(['appointments', 'facts']));
  });

  testWidgets('switched off, nothing of it is there or asked for', (
    tester,
  ) async {
    final server = backend();
    final app = await openApp(tester, places: mine, backend: server);
    await app.openMenu();
    expect(app.menu, isNot(contains('Termin üben')));
    await app.fromMenu('Einstellungen');
    await app.frames(1500);
    expect(find.textContaining('weiß', findRichText: true), findsNothing);
    expect(
      server.requests.where(
        (r) =>
            r.url.path.contains('appointments') || r.url.path.contains('facts'),
      ),
      isEmpty,
    );
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('switched off later, the question how it was is taken back', (
    tester,
  ) async {
    final server = backend();
    final app = await openApp(
      tester,
      places: mine,
      backend: server,
      on: {'appointments', 'facts'},
      appointmentAlerts: alerts,
    );
    await app.fromMenu('Termin üben');
    await app.settle();
    expect(alerts.pending, isNotNull);
    await app.refresh();
    expect(alerts.pending, isNotNull);
    server.features = {'facts'};
    await app.refresh();
    expect(alerts.pending, isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('from the menu to the rehearsal, which is the call itself', (
    tester,
  ) async {
    final app = await openApp(
      tester,
      places: mine,
      backend: backend(),
      on: {'appointments', 'facts'},
    );
    await app.fromMenu('Termin üben');
    await app.settle();
    expect(find.byType(AppointmentsPage), findsOneWidget);
    expect(find.text('Ich möchte ein Konto eröffnen.'), findsWidgets);
    expect(alerts.pending, isNotNull);
    final practise = find.text('Jetzt üben');
    await tester.ensureVisible(practise);
    await app.frames(300);
    await tester.tap(practise);
    await app.settle();
    await app.frames(3000);
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(
      (app.calls.single?.play, app.calls.single?.item),
      ('appointments', 'a1'),
    );
    expect(app.calls.single, isA<CallRequest>());
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('the day before, Heute has it first and opens it', (
    tester,
  ) async {
    final app = await openApp(
      tester,
      places: mine,
      backend: backend(),
      on: {'appointments', 'facts'},
    );
    await app.fromMenu('Termin üben');
    await app.settle();
    await close(app);
    expect(find.text('Morgen ist der Termin. Noch einmal üben?'), findsOne);
    await tester.tap(find.byType(TodayCard));
    await app.settle();
    expect(find.byType(AppointmentsPage), findsOneWidget);
    expect(find.text('Jetzt üben'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('"Was Nico weiß" stands in the settings and shows the fact', (
    tester,
  ) async {
    final app = await openApp(
      tester,
      places: mine,
      backend: backend(),
      on: {'appointments', 'facts'},
    );
    await app.openMenu();
    expect(app.menu, isNot(contains('Was Nico weiß')));
    await app.fromMenu('Einstellungen');
    await app.frames(1500);
    final row = find.text('Ansehen und löschen');
    await tester.ensureVisible(row);
    await app.frames(300);
    await tester.tap(row);
    await app.settle();
    expect(find.textContaining('Termin bei der Bank'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });
}
