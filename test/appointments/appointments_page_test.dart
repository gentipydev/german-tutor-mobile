import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/appointments_place.dart';
import 'package:german_tutor_mobile/appointments/appointments_words.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';

import '../course/fake_sound.dart';
import '../places/fake_host.dart';
import 'appointments_harness.dart';

/// The phone's question whether the app may notify, open until [answer].
class _OpenQuestion extends MemoryAppointmentAlerts {
  final answer = Completer<bool>();

  @override
  Future<bool> ask() {
    asked++;
    return answer.future;
  }
}

/// "Termin üben" as the learner goes through it. (Without the phone's store:
/// the page has to do without one, too. What it keeps: appointment_desk_test.)
void main() {
  late AppointmentsBackend backend;
  late FakeHost host;
  late MemoryAppointmentAlerts alerts;
  var closed = 0;

  setUp(() {
    backend = AppointmentsBackend();
    host = FakeHost(
      features: {'appointments'},
      api: backend.api(),
      now: now,
      level: CefrLevel.a2,
    );
    alerts = MemoryAppointmentAlerts();
    closed = 0;
  });

  Widget page() =>
      AppointmentsPlace(alerts: () => alerts).page(host, close: () => closed++);

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await settle(tester);
  }

  /// To the last question, for tomorrow without a time.
  Future<void> toMatter(WidgetTester tester, {String place = 'Bank'}) async {
    await show(tester, page());
    await tap(tester, 'Morgen');
    await tap(tester, 'Weiß ich noch nicht');
    await tap(tester, 'Weiter');
    await tap(tester, place);
  }

  Map<String, dynamic> over({bool asked = false}) => {
    'id': 'over',
    'situation': 'bank',
    'at': '2026-12-23T09:00:00Z',
    'day_only': false,
    'over_at': '2026-12-23T10:00:00Z',
    'asked': asked,
    'personal': false,
    'kept': false,
    'scene': both('Du bist in der Bank.', 'You are at the bank.'),
    'phrases': [account, slower, unwell],
  };

  testWidgets('the day first, then the place, then what it is about', (
    tester,
  ) async {
    await show(tester, page());
    expect(find.text('Wann ist der Termin?'), findsOneWidget);
    expect(find.text('Um wie viel Uhr?'), findsNothing);
    await tap(tester, 'Morgen');
    // (Not on before the time, or that it isn't known.)
    await tester.tap(find.text('Weiter'), warnIfMissed: false);
    await settle(tester);
    expect(find.text('Wo ist der Termin?'), findsNothing);
    await tap(tester, 'Weiß ich noch nicht');
    await tap(tester, 'Weiter');
    await tap(tester, 'Bank');
    expect(find.textContaining('Bitte ohne Namen und Nummern'), findsOne);
    await tester.enterText(find.byType(TextField), 'Karte verloren');
    await tap(tester, 'Weiter');

    expect(find.text('Zu mir: Karte verloren.'), findsOneWidget);
    expect(find.text('Morgen'), findsOneWidget);
    expect(find.textContaining('§ 34 ZKG'), findsOneWidget);
    expect(find.textContaining('keine Rechtsberatung'), findsOneWidget);
    final sent = backend.puts.single;
    expect((sent['situation'], sent['day_only']), ('bank', true));
    expect(
      DateTime.parse(sent['at'] as String).toLocal(),
      DateTime(2026, 12, 25, 12),
    );
    expect(alerts.asked, 1);
  });

  testWidgets('the sentences are there while the phone still asks whether the '
      'app may notify', (tester) async {
    final asks = _OpenQuestion();
    alerts = asks;
    await toMatter(tester);
    await tap(tester, 'ein Konto eröffnen');
    await tap(tester, 'Weiter');
    expect(asks.asked, 1);
    expect(find.text('Können Sie das bitte langsamer sagen?'), findsOneWidget);
    expect(find.text('Jetzt üben'), findsOneWidget);
    expect(alerts.pending, isNull);

    // Closed meanwhile, and answered then: the reminder is set all the same.
    await tester.pumpWidget(const SizedBox());
    asks.answer.complete(true);
    await tester.pump();
    expect(alerts.pending, isNotNull);
  });

  testWidgets(
    'while the places and the sentences are on their way, quiet blocks '
    'stand in their place',
    (tester) async {
      void waits() {
        expect(tester.takeException(), isNull);
        final blocks = find.byType(NotebookPlaceholders);
        expect(blocks, findsOneWidget);
        expect(tester.getSize(blocks).height, greaterThan(150));
      }

      backend.holds = Completer();
      await show(tester, page());
      await tap(tester, 'Morgen');
      await tap(tester, 'Weiß ich noch nicht');
      await tap(tester, 'Weiter');
      waits();
      backend.holds!.complete();
      await settle(tester);
      await tap(tester, 'Bank');
      await tap(tester, 'ein Konto eröffnen');

      backend.holds = Completer();
      await tap(tester, 'Weiter');
      expect(find.text(AppointmentWords.writing.de), findsOneWidget);
      waits();
      backend.holds!.complete();
      await settle(tester);
      expect(find.text('Jetzt üben'), findsOneWidget);
    },
  );

  testWidgets('the calendar and the clock are German', (tester) async {
    await show(tester, page());
    await tap(tester, 'Anderer Tag');
    expect(find.text('Dezember 2026'), findsOneWidget);
    await tester.tap(find.text('30'));
    await tap(tester, 'OK');
    expect(find.text('Mittwoch, 30.12.'), findsOneWidget);
    await tap(tester, 'Uhrzeit wählen');
    await tap(tester, 'OK');
    expect(find.text('9:00 Uhr'), findsOneWidget);
  });

  testWidgets('the three sentences are to read: no speaker beside them, on a '
      'phone with a German voice too', (tester) async {
    final sound = useSound(sound: FakeUnitSound(canSay: true));
    await toMatter(tester);
    await tap(tester, 'ein Konto eröffnen');
    await tap(tester, 'Weiter');
    const sentence = 'Können Sie das bitte langsamer sagen?';
    expect(find.text(sentence), findsOneWidget);
    expect(find.byIcon(Icons.volume_up_outlined), findsNothing);
    expect(find.byIcon(Icons.volume_up_rounded), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Anhören')), findsNothing);
    await tap(tester, sentence);
    expect(sound.played, isEmpty);
  });

  testWidgets('the rehearsal is a conversation of its own', (tester) async {
    await toMatter(tester);
    await tap(tester, 'ein Konto eröffnen');
    await tap(tester, 'Weiter');
    await tap(tester, 'Jetzt üben');
    final id = backend.appointments.keys.single;
    expect(host.calls, [
      CallRequest(
        play: 'appointments',
        item: id,
        title: (de: 'Termin üben: Bank', en: 'Practising: Bank'),
        phrases: const [
          (de: 'Zu mir: ein Konto eröffnen.', en: 'My own.'),
          (
            de: 'Können Sie das bitte langsamer sagen?',
            en: 'Could you say that more slowly, please?',
          ),
          (
            de: 'Ich möchte ein Konto eröffnen.',
            en: "I'd like to open an account.",
          ),
        ],
      ),
    ]);
  });

  testWidgets('where the reason is private, it says that he keeps none', (
    tester,
  ) async {
    await toMatter(tester, place: 'Arztpraxis');
    await tester.enterText(find.byType(TextField), 'Rücken');
    await tap(tester, 'Weiter');
    expect(find.textContaining('nicht den Grund'), findsOneWidget);
    await tap(tester, 'Jetzt üben');
    // (Its wording came along, so the sentences stay.)
    expect(backend.puts, hasLength(2));
    expect(backend.puts.last['wording'], isNotNull);
    expect(host.calls, hasLength(1));
  });

  testWidgets('a backend that is away: what was written is still there', (
    tester,
  ) async {
    await toMatter(tester);
    await tester.enterText(find.byType(TextField), 'Karte verloren');
    backend.reachable = false;
    await tap(tester, 'Weiter');
    expect(find.text('Das hat gerade nicht geklappt.'), findsOneWidget);
    expect(find.text('Karte verloren'), findsOneWidget);
    backend.reachable = true;
    await tap(tester, 'Weiter');
    expect(find.text('Zu mir: Karte verloren.'), findsOneWidget);
  });

  testWidgets('without the places it says so, and tries again', (tester) async {
    backend.reachable = false;
    await show(tester, page());
    await tap(tester, 'Heute');
    await tap(tester, 'Weiß ich noch nicht');
    await tap(tester, 'Weiter');
    expect(find.text('Dafür braucht es einmal Internet.'), findsOneWidget);
    backend.reachable = true;
    await tap(tester, 'Nochmal versuchen');
    expect(find.text('Bank'), findsOneWidget);
  });

  testWidgets('back goes one question back, then the page closes', (
    tester,
  ) async {
    await toMatter(tester);
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await settle(tester);
    }

    await back();
    expect(find.text('Wo ist der Termin?'), findsOneWidget);
    await back();
    expect(find.text('Wann ist der Termin?'), findsOneWidget);
    expect(closed, 0);
    await back();
    expect(closed, 1);
  });

  testWidgets('deleted only after the question', (tester) async {
    await toMatter(tester);
    await tap(tester, 'Weiter');
    await tap(tester, 'Löschen');
    await tap(tester, 'Behalten');
    expect(backend.appointments, hasLength(1));
    await tap(tester, 'Löschen');
    await tap(tester, 'Löschen');
    expect(backend.appointments, isEmpty);
    expect(find.text('Wann ist der Termin?'), findsOneWidget);
  });

  testWidgets('changing one begins with what it is now', (tester) async {
    await toMatter(tester);
    await tap(tester, 'Weiter');
    await tap(tester, 'Ändern');
    expect(find.text('Wann ist der Termin?'), findsOneWidget);
    await tap(tester, 'Heute');
    await tap(tester, 'Weiter');
    await tap(tester, 'Bank');
    await tap(tester, 'Weiter');
    expect(backend.appointments, hasLength(1));
    expect(find.text('Heute'), findsOneWidget);
  });

  testWidgets('over: the tutor wants to know how it was', (tester) async {
    backend.appointments['over'] = over();
    await show(tester, page());
    expect(find.text('Wie war der Termin?'), findsOneWidget);
    await tap(tester, 'Davon erzählen');
    // A free conversation: he opens it with the question.
    expect(host.calls, [const CallRequest()]);
    await tap(tester, 'Neuer Termin');
    expect(find.text('Wann ist der Termin?'), findsOneWidget);
  });

  testWidgets(
    'a place with the same name in both languages stands there once',
    (tester) async {
      host.level = CefrLevel.a1;
      await toMatter(tester);
      expect(
        find.text('Bank'),
        findsNothing,
      ); // (the question about the matter)
      await tap(tester, 'ein Konto eröffnen');
      await tap(tester, 'Weiter');
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('Bank'), findsOneWidget);
    },
  );

  testWidgets('one he has asked about is over', (tester) async {
    backend.appointments['over'] = over(asked: true);
    await show(tester, page());
    expect(find.text('Wann ist der Termin?'), findsOneWidget);
  });

  testWidgets('English stands under the German for A0 and A1 alone', (
    tester,
  ) async {
    host.level = CefrLevel.a1;
    await show(tester, page());
    expect(find.text('When is the appointment?'), findsOneWidget);
  });

  testWidgets('large text on a small phone stays in its place', (tester) async {
    host.level = CefrLevel.a1;
    const small = Size(320, 568);
    await show(tester, page(), size: small, textScale: 1.6);
    await tap(tester, 'Morgen');
    await tap(tester, "Weiß ich noch nicht");
    await tap(tester, 'Weiter');
    await tap(tester, 'Arztpraxis');
    await tap(tester, 'Weiter');
    expect(tester.takeException(), isNull);
    expect(find.text('Deine drei Sätze'), findsOneWidget);
  });

  group('pictures', () {
    Future<void> picture(WidgetTester tester, String name) async {
      await tester.pump(const Duration(seconds: 1));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/$name.png'),
      );
    }

    testWidgets('the first question, in the light', (tester) async {
      host.level = CefrLevel.a1;
      await show(tester, page());
      await tap(tester, 'Morgen');
      await picture(tester, 'appointment_when_help_light');
    });

    testWidgets('what it is about, in the dark', (tester) async {
      await show(tester, page(), brightness: Brightness.dark);
      await tap(tester, 'Morgen');
      await tap(tester, 'Weiß ich noch nicht');
      await tap(tester, 'Weiter');
      await tap(tester, 'Bank');
      await picture(tester, 'appointment_matter_dark');
    });

    testWidgets('the three sentences', (tester) async {
      host.level = CefrLevel.a1;
      await toMatter(tester, place: 'Arztpraxis');
      await tester.enterText(find.byType(TextField), 'Rücken');
      await tap(tester, 'Weiter');
      await picture(tester, 'appointment_ready_help_light');
    });

    testWidgets('afterwards', (tester) async {
      backend.appointments['over'] = over();
      await show(tester, page(), brightness: Brightness.dark);
      await picture(tester, 'appointment_over_dark');
    });
  });
}
