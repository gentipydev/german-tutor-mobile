import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/appointments_page.dart';
import 'package:german_tutor_mobile/appointments/appointments_place.dart';
import 'package:german_tutor_mobile/appointments/day_card.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/facts/facts_place.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/places/place.dart';
import 'package:german_tutor_mobile/places/places.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/widgets/hub/today_card.dart';
import 'package:http/http.dart' as http;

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

  testWidgets('the backend has lost it: sent again, the rehearsal begins all '
      'the same; and what worked is on its page afterwards', (tester) async {
    final mia = (AppointmentsBackend()..rounds = true).situations;
    final server = backend();
    final kept =
        (server.also['GET /v1/appointments']!(
                  http.Request('GET', Uri()),
                )!['appointments']
                as List)
            .single;
    server
      ..also['GET /v1/appointments/situations'] = ((_) => mia)
      ..also['PUT /v1/appointments/a1'] = ((_) => kept as Map<String, dynamic>)
      ..also['GET /v1/me/calls/c1'] = ((_) => {
        'id': 'c1',
        'mode': 'mission',
        'end_reason': 'idle',
        'mission': {
          'appointment': 'a1',
          'round': 2,
          'used': [1],
          'done': true,
          'turns': 6,
          'seconds': 90,
        },
        'recap_de': 'Du hast einen Termin geübt.',
        'recap_en': 'You practised an appointment.',
      });
    final read = tester.ensureSemantics();
    final app = await openApp(
      tester,
      places: mine,
      backend: server,
      on: {'appointments', 'facts'},
    );
    await app.fromMenu('Termin üben');
    await app.settle();
    final second = find.bySemanticsLabel(RegExp('^2 · Normal'));
    await tester.ensureVisible(second);
    await app.frames(300);
    await tester.tap(second);
    await app.frames(300);
    await tester.ensureVisible(find.text('Jetzt üben'));
    await app.frames(300);
    await tester.tap(find.text('Jetzt üben'));
    await app.settle();
    await app.frames(3000);
    expect(app.calls.single?.round, 2);
    int sent() =>
        server.writes.where((w) => w == 'PUT /v1/appointments/a1').length;
    expect(sent(), 0);

    app.talk
      ..becomes(LiveStatus.connecting)
      ..becomes(
        LiveStatus.offline,
        refused: const LiveRefused(LiveRefused.play, null),
      );
    await app.settle();
    expect(sent(), 1);
    expect(app.calls, hasLength(2));
    expect(
      (app.calls.last?.play, app.calls.last?.item, app.calls.last?.round),
      ('appointments', 'a1', 2),
    );

    app.talk
      ..becomes(LiveStatus.connecting)
      ..becomes(
        LiveStatus.live,
        limits: const LiveLimits(sessionId: 'c1', mode: 'mission'),
      );
    await app.frames(300);
    app.talk.becomes(LiveStatus.offline, endedBy: 'idle');
    await app.settle();
    await app.frames(3000);
    await tester.tap(find.text('Zu deinen Sätzen'));
    await app.settle();
    expect(find.byType(AppointmentsPage), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Hat geklappt')), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('^2 · Normal · geschafft')),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 15));
    read.dispose();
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

  group('the reminder of the evening before', () {
    Future<GateApp> start(WidgetTester tester, {FakeBackend? server}) =>
        openApp(
          tester,
          places: mine,
          backend: server ?? backend(),
          on: {'appointments', 'facts'},
          appointmentAlerts: alerts,
        );
    final page = find.byType(AppointmentsPage);

    testWidgets('is set by the page, and taken back when the feature is '
        'switched off', (tester) async {
      final server = backend();
      final app = await start(tester, server: server);
      await app.fromMenu('Termin üben');
      await app.settle();
      // (Tomorrow at ten; it is two in the afternoon.)
      expect(alerts.evenings.single.at, DateTime(2026, 12, 17, 18));
      server.features = {'facts'};
      await app.refresh();
      expect(alerts.evenings, isEmpty);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('a tap opens the page over the tutor, and begins no talk', (
      tester,
    ) async {
      final app = await start(tester);
      alerts.tapped.add('a1');
      await app.settle();
      expect(page, findsOneWidget);
      expect(find.text('Jetzt üben'), findsOneWidget);
      expect(app.calls, isEmpty);
      await close(app);
      expect(page, findsNothing);
      expect(find.byType(LiveTutorScreen), findsOneWidget);
      expect(app.calls, isEmpty);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('it opened the app: the page comes after the start', (
      tester,
    ) async {
      alerts.opened = 'a1';
      final app = await start(tester);
      await app.settle();
      expect(page, findsOneWidget);
      expect(app.calls, isEmpty);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('a running conversation goes on under it', (tester) async {
      final app = await start(tester);
      app.talk
        ..becomes(LiveStatus.connecting)
        ..becomes(
          LiveStatus.live,
          limits: const LiveLimits(sessionId: 'c1', mode: 'free'),
        );
      await app.frames(500);
      alerts.tapped.add('a1');
      await app.settle();
      expect(page, findsOneWidget);
      expect(app.talk.status, LiveStatus.live);
      app.talk.becomes(LiveStatus.offline, endedBy: 'idle');
      await app.settle();
      await tester.pump(const Duration(seconds: 15));
    });

    testWidgets('switched off, a tap opens nothing', (tester) async {
      final app = await openApp(
        tester,
        places: mine,
        backend: backend(),
        on: {'facts'},
        appointmentAlerts: alerts,
      );
      alerts.tapped.add('a1');
      await app.settle();
      expect(page, findsNothing);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('set anew when the app comes back', (tester) async {
      final app = await start(tester);
      await app.fromMenu('Termin üben');
      await app.settle();
      await close(app);
      expect(page, findsNothing);
      alerts.evenings = const [];
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await app.settle();
      expect(alerts.evenings, hasLength(1));
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('goes with the learner', (tester) async {
      final app = await start(tester);
      await app.fromMenu('Termin üben');
      await app.settle();
      await close(app);
      expect(alerts.evenings, hasLength(1));
      await app.handOver('tom');
      expect(alerts.evenings, isEmpty);
      expect(alerts.pending, isNull);
      await tester.pump(const Duration(seconds: 3));
    });
  });

  testWidgets('on the day, Heute opens the card for it, over its page', (
    tester,
  ) async {
    // (Today at four; it is two in the afternoon.)
    final app = await openApp(
      tester,
      places: mine,
      backend: backend(
        at: DateTime(2026, 12, 17, 16).toUtc().toIso8601String(),
      ),
      on: {'appointments', 'facts'},
    );
    await app.fromMenu('Termin üben');
    await app.settle();
    await close(app);
    expect(find.text('Heute, 16:00 Uhr'), findsOneWidget);
    expect(find.text('Heute, 16:00 Uhr: alles für den Termin.'), findsOne);
    await tester.tap(find.byType(TodayCard));
    await app.settle();
    expect(find.byType(DayCard), findsOneWidget);
    await close(app);
    expect(find.byType(DayCard), findsNothing);
    expect(find.text('Jetzt üben'), findsOneWidget);
    await close(app);
    expect(find.byType(AppointmentsPage), findsNothing);
    expect(app.calls, isEmpty);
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
