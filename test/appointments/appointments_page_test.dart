import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/appointment_desk.dart';
import 'package:german_tutor_mobile/appointments/appointments_place.dart';
import 'package:german_tutor_mobile/appointments/appointments_words.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';

import '../course/fake_sound.dart';
import '../places/fake_host.dart';
import '../widgets/how_visible.dart';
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

  testWidgets('one page after the other', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: page()));
    await settle(tester);
    await tester.tap(find.text(AppointmentWords.gotLetter.de));
    await tester.pump();
    await expectOneAfterTheOther(
      tester,
      before: AppointmentWords.when.de,
      after: AppointmentWords.whichLetter.de,
    );
  });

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
    expect(find.textContaining('§\u00a034 ZKG'), findsOneWidget);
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
    // (He won't have it; but a rehearsal is a conversation like any other.)
    expect(find.textContaining('danach im Notizbuch'), findsOneWidget);
    await tap(tester, 'Jetzt üben');
    // (Its wording came along, so the sentences stay.)
    expect(backend.puts, hasLength(2));
    expect(backend.puts.last['wording'], isNotNull);
    expect(host.calls, hasLength(1));
  });

  group('"Mit Nico üben"', () {
    const matter = 'Ich möchte ein Konto eröffnen.';
    setUp(() => backend.rounds = true);

    /// An appointment for [reason], made on this phone.
    Future<void> made(
      WidgetTester tester, {
      String place = 'Bank',
      String reason = matter,
    }) async {
      await toMatter(tester, place: place);
      await tap(tester, reason);
      await tap(tester, 'Weiter');
    }

    List<AnswerChip> rounds(WidgetTester tester) => [
      ...tester.widgetList<AnswerChip>(find.byType(AnswerChip)),
    ];
    Finder worked() => find.bySemanticsLabel(RegExp(AppointmentWords.worked));
    int chosen(WidgetTester tester) =>
        int.parse(rounds(tester).singleWhere((r) => r.selected).lead!);
    LiveAllowance minutes(
      int left, {
      bool limited = true,
      MinutesPeriod period = MinutesPeriod.week,
      int mission = 300,
    }) => LiveAllowance(
      limited: limited,
      period: period,
      totalSeconds: 600,
      leftSeconds: left,
      minCallSeconds: 45,
      missionSeconds: mission,
      freeSeconds: 600,
      startsAt: DateTime(2026, 12, 21),
      renewsAt: DateTime(2026, 12, 28),
      todaySeconds: 0,
    );

    testWidgets('three rounds, the first one chosen, each at any time', (
      tester,
    ) async {
      final read = tester.ensureSemantics();
      await made(tester);
      expect(find.text('Mit Nico üben'), findsOneWidget);
      expect(
        [for (final r in rounds(tester)) r.label],
        ['1 · Langsam', '2 · Normal', '3 · Wie in echt'],
      );
      expect(chosen(tester), 1);
      expect(find.textContaining('erfundene Person'), findsOneWidget);
      await tap(tester, 'Jetzt üben');
      expect(
        (host.calls.last.round, host.calls.last.play),
        (1, 'appointments'),
      );
      // The appointment alone says where the page opens after the call.
      expect(host.calls.last.item, backend.appointments.keys.single);
      await tester.pumpWidget(const SizedBox());
      await show(tester, page());
      await tester.tap(find.bySemanticsLabel('3 · Wie in echt'));
      await settle(tester);
      expect(chosen(tester), 3);
      await tap(tester, 'Jetzt üben');
      expect(host.calls.last.round, 3);
      read.dispose();
    });

    testWidgets('a backend that knows none: as it was', (tester) async {
      backend.rounds = false;
      await toMatter(tester);
      await tap(tester, 'ein Konto eröffnen');
      await tap(tester, 'Weiter');
      expect(rounds(tester), isEmpty);
      expect(find.textContaining('erfundene Person'), findsNothing);
      await tap(tester, 'Jetzt üben');
      expect(host.calls.single.round, isNull);
    });

    testWidgets('what has worked has a tick, and the next round is chosen', (
      tester,
    ) async {
      final read = tester.ensureSemantics();
      final (db, docs) = (await tester.runAsync(phone))!;
      addTearDown(db.close);
      host = FakeHost(
        features: {'appointments'},
        api: backend.api(),
        now: now,
        docs: docs,
      );
      await made(tester);
      final id = backend.appointments.keys.single;
      expect(worked(), findsNothing);
      await tap(tester, 'Jetzt üben');
      Map<String, dynamic> result({bool ended = true}) => {
        'id': 'c1',
        'mode': 'mission',
        'end_reason': ended ? 'idle' : null,
        'mission': ended
            ? {
                'appointment': id,
                'round': 1,
                'used': [0, 2],
                'done': true,
                'turns': 6,
                'seconds': 90,
              }
            : null,
      };
      backend.calls['c1'] = result(ended: false);
      unawaited(
        AppointmentDesk.rehearsed(host, alerts, host.calls.single, 'c1'),
      );
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      // Back on the page before the backend has written how it went.
      await show(tester, page());
      expect(chosen(tester), 1);
      expect(worked(), findsNothing);
      backend.calls['c1'] = result();
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(worked(), findsNWidgets(2));
      expect(chosen(tester), 2);
      expect(rounds(tester).first.label, '1 · Langsam · geschafft');
      // Done once, it can be chosen all the same.
      await tester.tap(find.bySemanticsLabel('1 · Langsam · geschafft'));
      await settle(tester);
      expect(chosen(tester), 1);
      // About something else, nothing has worked yet.
      await tap(tester, 'Ändern');
      await tap(tester, 'Weiter');
      await tap(tester, 'Bank');
      await tap(tester, 'Ich habe meine Karte verloren.');
      await tap(tester, 'Weiter');
      expect(worked(), findsNothing);
      expect(rounds(tester).first.label, '1 · Langsam');
      expect(chosen(tester), 1);
      await tester.pump(const Duration(seconds: 15));
      read.dispose();
    });

    testWidgets('under it, what a round takes and what is left', (
      tester,
    ) async {
      const takes = 'Eine Runde dauert 2 bis 4 Minuten.';
      await made(tester);
      Future<void> says(
        LiveAllowance? left,
        String line, {
        bool on = true,
      }) async {
        host.allowance = left;
        await show(tester, const SizedBox());
        await show(tester, page());
        expect(find.text(line), findsOneWidget, reason: line);
        final button = tester.widget<ContinueButton>(
          find.widgetWithText(ContinueButton, 'Jetzt üben'),
        );
        expect(button.onPressed != null, on, reason: line);
      }

      // Not known, and not limited: nothing about the week.
      await says(null, takes);
      await says(minutes(0, limited: false), takes);
      await says(minutes(370), '$takes Diese Woche sind noch 6 da.');
      await says(minutes(240), '$takes Diese Woche sind noch 4 da.');
      await says(
        minutes(500, period: MinutesPeriod.day),
        '$takes Heute sind noch 8 da.',
      );
      // Too few for a whole round.
      const short = 'Das ist etwas kurz für eine ganze Runde.';
      await says(minutes(150), 'Diese Woche sind noch 2 Minuten da. $short');
      await says(minutes(70), 'Diese Woche ist noch 1 Minute da. $short');
      // (A round of theirs is shorter at A0.)
      await says(
        minutes(200, mission: 180),
        '$takes Diese Woche sind noch 3 da.',
      );
      // None left: it rests, and says when they are back.
      await says(
        minutes(44),
        MinutesWords.usedUp(MinutesPeriod.week),
        on: false,
      );
      expect(find.textContaining('Am Montag'), findsOneWidget);
      final calls = host.calls.length;
      await tester.ensureVisible(find.text('Jetzt üben'));
      await tester.tap(find.text('Jetzt üben'), warnIfMissed: false);
      await settle(tester);
      expect(host.calls, hasLength(calls));
      // Monday has come meanwhile.
      host.now = DateTime(2026, 12, 28, 9);
      backend.appointments.updateAll(
        (_, a) => {
          ...a,
          'at': DateTime(2026, 12, 28, 15).toUtc().toIso8601String(),
          'over_at': DateTime(2026, 12, 28, 16).toUtc().toIso8601String(),
        },
      );
      await says(minutes(44), '$takes Diese Woche sind noch 10 da.');
    });

    testWidgets('a private place says what the tutor remembers, whatever was '
        'picked', (tester) async {
      await made(tester, place: 'Arztpraxis', reason: 'Ich habe Schmerzen.');
      expect(find.text('Ich habe das seit drei Tagen.'), findsOneWidget);
      expect(find.textContaining('nicht den Grund'), findsOneWidget);
      expect(find.textContaining('danach im Notizbuch'), findsOneWidget);
      expect(find.textContaining('§\u00a0203 StGB'), findsOneWidget);
    });

    testWidgets('and with nothing said about the reason', (tester) async {
      await toMatter(tester, place: 'Arztpraxis');
      await tap(tester, 'Weiter');
      expect(find.textContaining('nicht den Grund'), findsOneWidget);
      expect(find.textContaining('danach im Notizbuch'), findsOneWidget);
    });

    testWidgets('elsewhere it says nothing of the kind', (tester) async {
      await made(tester);
      expect(find.textContaining('nicht den Grund'), findsNothing);
      expect(find.text('Gilt für Deutschland.'), findsOneWidget);
      // The facts are those of the reason.
      expect(find.textContaining('§\u00a012 GwG'), findsOneWidget);
      expect(find.textContaining('§\u00a034 ZKG'), findsNothing);
    });

    testWidgets('large text on a small phone stays in its place', (
      tester,
    ) async {
      host
        ..level = CefrLevel.a1
        ..allowance = minutes(150);
      const small = Size(320, 568);
      await show(tester, page(), size: small, textScale: 1.6);
      await tap(tester, 'Morgen');
      await tap(tester, "Weiß ich noch nicht");
      await tap(tester, 'Weiter');
      await tap(tester, 'Arztpraxis');
      await tap(tester, 'Ich habe Schmerzen.');
      await tap(tester, 'Weiter');
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Gilt für Deutschland.'));
      expect(tester.takeException(), isNull);
    });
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

  group('a letter', () {
    const letter = 'Ich habe einen Brief vom Amt';
    Future<void> toCall(WidgetTester tester) async {
      await show(tester, page());
      await tap(tester, letter);
      await tap(tester, 'Eine Zahlung');
      await tap(tester, 'Morgen');
      await tap(tester, 'Weiter');
      await tester.enterText(find.byType(TextField), '240 Euro');
      await tap(tester, 'Weiter');
    }

    testWidgets('which kind, the day of the call, what it is about', (
      tester,
    ) async {
      await show(tester, page());
      await tap(tester, letter);
      expect(find.text('Was steht im Brief?'), findsOneWidget);
      expect(find.text('Bank'), findsNothing);
      await tap(tester, 'Eine Zahlung');
      expect(find.text('Wann möchtest du anrufen?'), findsOneWidget);
      await tap(tester, 'Morgen');
      expect(find.text('Um wie viel Uhr?'), findsNothing);
      await tap(tester, 'Weiter');
      await tester.enterText(find.byType(TextField), '240 Euro');
      await tap(tester, 'Weiter');

      expect(find.text('Anruf: Eine Zahlung'), findsOneWidget);
      expect(find.text('Zu mir: 240 Euro.'), findsOneWidget);
      expect(find.textContaining('nicht, was im Brief steht'), findsOneWidget);
      final sent = backend.puts.single;
      expect((sent['situation'], sent['day_only']), ('brief_zahlung', true));
      expect(
        DateTime.parse(sent['at'] as String).toLocal(),
        DateTime(2026, 12, 25, 12),
      );
      await tap(tester, 'Jetzt üben');
      final call = host.calls.single;
      expect(call.play, 'appointments');
      expect(call.title!.de, 'Anruf üben: Eine Zahlung');
    });

    testWidgets('and an appointment beside it: one is shown, a tap changes', (
      tester,
    ) async {
      await toCall(tester);
      await tap(tester, 'Neuer Termin');
      expect(find.text(letter), findsNothing); // (there is one)
      await tap(tester, 'Heute');
      await tap(tester, 'Weiß ich noch nicht');
      await tap(tester, 'Weiter');
      await tap(tester, 'Bank');
      await tap(tester, 'ein Konto eröffnen');
      await tap(tester, 'Weiter');
      expect(backend.appointments, hasLength(2));
      expect(find.text('Zu mir: ein Konto eröffnen.'), findsOneWidget);
      expect(find.text('Neuer Termin'), findsNothing);
      await tap(tester, 'Anruf: Eine Zahlung');
      expect(find.text('Zu mir: 240 Euro.'), findsOneWidget);
      expect(find.text('Zu mir: ein Konto eröffnen.'), findsNothing);
      // The one that is shown is the one that goes.
      await tap(tester, 'Löschen');
      expect(find.text('Diesen Anruf löschen?'), findsOneWidget);
      await tap(tester, 'Löschen');
      expect(backend.appointments.values.single['situation'], 'bank');
      expect(find.text('Zu mir: ein Konto eröffnen.'), findsOneWidget);
      expect(find.text(letter), findsOneWidget);
    });

    testWidgets('opens at the one the app asked for', (tester) async {
      await toCall(tester);
      final id = backend.appointments.keys.single;
      backend.appointments['bank'] = {
        ...over(),
        'at': '2026-12-24T15:00:00Z',
        'over_at': '2026-12-24T16:00:00Z',
      };
      await tester.pumpWidget(const SizedBox());
      await show(
        tester,
        AppointmentsPlace(alerts: () => alerts)
            .page(host, item: id, close: () {}),
      );
      expect(find.text('Zu mir: 240 Euro.'), findsOneWidget);
      expect(find.text('Bank'), findsOneWidget); // (its card)
    });

    testWidgets('back goes one question back, then to the first', (
      tester,
    ) async {
      await show(tester, page());
      await tap(tester, letter);
      await tap(tester, 'Eine Zahlung');
      await tap(tester, 'Morgen');
      await tap(tester, 'Weiter');
      for (final asks in [
        'Wann möchtest du anrufen?',
        'Was steht im Brief?',
        'Wann ist der Termin?',
      ]) {
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(find.text(asks), findsOneWidget);
      }
      expect(closed, 0);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(closed, 1);
    });

    testWidgets('in the evening nobody is phoned today', (tester) async {
      host.now = DateTime(2026, 12, 24, 17);
      await show(tester, page());
      expect(find.text('Heute'), findsOneWidget); // (an appointment may be)
      await tap(tester, letter);
      await tap(tester, 'Eine Zahlung');
      expect(find.text('Heute'), findsNothing);
      expect(find.text('Morgen'), findsOneWidget);
    });

    testWidgets('over: the tutor wants to know how the call was', (
      tester,
    ) async {
      backend.appointments['over'] = {...over(), 'letter': true};
      await show(tester, page());
      expect(find.text('Wie war der Anruf?'), findsOneWidget);
      expect(find.text('Wie war der Termin?'), findsNothing);
    });

    testWidgets('a backend without them: nothing of it is there', (
      tester,
    ) async {
      backend.hasLetters = false;
      await show(tester, page());
      expect(find.text('Wann ist der Termin?'), findsOneWidget);
      expect(find.text(letter), findsNothing);
    });

    testWidgets('on a small phone "Weiter" stays above the keyboard', (
      tester,
    ) async {
      host.level = CefrLevel.a1; // (with the English, which takes room)
      await show(tester, page(), size: const Size(375, 667));
      tester.view.padding = const FakeViewPadding(top: 20 * 3);
      await tap(tester, letter);
      await tap(tester, 'Eine Zahlung');
      await tap(tester, 'Morgen');
      await tap(tester, 'Weiter');
      await tester.tap(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 304 * 3);
      await settle(tester);
      expect(tester.getRect(find.text('Weiter')).bottom, lessThan(667 - 304));
      final focus = FocusManager.instance.primaryFocus!;
      expect(focus.context, isNotNull);
      expect(find.byType(TextField).hitTestable(), findsOneWidget);
      // (The keyboard's own key closes it: a few words need no second line.)
      expect(
        tester.testTextInput.setClientArgs!['inputAction'],
        'TextInputAction.done',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(focus.hasFocus, isFalse);
    });

    testWidgets('large text on a small phone stays in its place', (
      tester,
    ) async {
      host.level = CefrLevel.a1;
      await show(tester, page(), size: const Size(320, 568), textScale: 1.6);
      await tap(tester, letter);
      await tap(tester, 'Eine Zahlung');
      await tap(tester, 'Morgen');
      await tap(tester, 'Weiter');
      await tap(tester, 'Weiter');
      expect(tester.takeException(), isNull);
      expect(find.text('Deine drei Sätze'), findsOneWidget);
    });

    testWidgets('picture: the way in, and the kinds', (tester) async {
      host.level = CefrLevel.a1;
      await show(tester, page());
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/letter_way_in_help_light.png'),
      );
      await tap(tester, letter);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/letter_kinds_help_light.png'),
      );
    });

    testWidgets('picture: the day of the call, in the dark', (tester) async {
      await show(tester, page(), brightness: Brightness.dark);
      await tap(tester, letter);
      await tap(tester, 'Eine Zahlung');
      await tap(tester, 'Morgen');
      await tester.pump(const Duration(seconds: 1));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/letter_day_dark.png'),
      );
    });

    testWidgets('picture: the call, with an appointment beside it', (
      tester,
    ) async {
      backend.appointments['bank'] = {
        ...over(),
        // (Ten o'clock wherever the test runs: the picture shows it.)
        'at': DateTime(2026, 12, 28, 10).toUtc().toIso8601String(),
        'over_at': DateTime(2026, 12, 28, 11).toUtc().toIso8601String(),
      };
      await show(tester, page());
      await tap(tester, letter);
      await tap(tester, 'Eine Zahlung');
      await tap(tester, 'Morgen');
      await tap(tester, 'Weiter');
      await tap(tester, 'Weiter');
      await tester.pump(const Duration(seconds: 1));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/letter_ready_light.png'),
      );
    });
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

    /// The registration of a new home, practised once: [level], with [left]
    /// seconds of the week.
    Future<void> practised(
      WidgetTester tester, {
      required CefrLevel level,
      required int left,
      Brightness brightness = Brightness.light,
    }) async {
      backend
        ..rounds = true
        ..appointments['a1'] = {
          ...over(),
          'id': 'a1',
          'at': DateTime(2026, 12, 25, 9, 30).toUtc().toIso8601String(),
          'over_at': DateTime(2026, 12, 25, 10, 30).toUtc().toIso8601String(),
          'personal': true,
          'kept': true,
          'reason': 'konto_eroeffnen',
          'phrases': [account, papers, slower],
        };
      final (db, docs) = (await tester.runAsync(() async {
        final (db, docs) = await phone();
        await docs.write(AppointmentDesk.practisedKey, {
          'a1': {
            'said': [account['de'], papers['de'], slower['de']],
            'sentences': [0, 1],
            'rounds': [1],
            'calls': <String>[],
          },
        });
        return (db, docs);
      }))!;
      addTearDown(db.close);
      host = FakeHost(
        features: {'appointments'},
        api: backend.api(),
        now: now,
        level: level,
        docs: docs,
        allowance: LiveAllowance(
          limited: true,
          period: MinutesPeriod.week,
          totalSeconds: 600,
          leftSeconds: left,
          minCallSeconds: 45,
          missionSeconds: 240,
          freeSeconds: 600,
          startsAt: DateTime(2026, 12, 21),
          renewsAt: DateTime(2026, 12, 28),
          todaySeconds: 0,
        ),
      );
      await show(tester, page(), brightness: brightness);
      // (The store answers in real time.)
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await settle(tester);
      }
    }

    testWidgets('the rounds, one of them done, in the light', (tester) async {
      await practised(tester, level: CefrLevel.a2, left: 370);
      await picture(tester, 'appointment_rounds_light');
    });

    testWidgets('the rounds with help', (tester) async {
      await practised(tester, level: CefrLevel.a1, left: 130);
      await tester.ensureVisible(find.text('Gilt für Deutschland.'));
      await settle(tester);
      await picture(tester, 'appointment_rounds_help_light');
    });

    testWidgets('no minutes left, in the dark', (tester) async {
      await practised(
        tester,
        level: CefrLevel.b1,
        left: 20,
        brightness: Brightness.dark,
      );
      await picture(tester, 'appointment_rounds_used_up_dark');
    });

    testWidgets('afterwards', (tester) async {
      backend.appointments['over'] = over();
      await show(tester, page(), brightness: Brightness.dark);
      await picture(tester, 'appointment_over_dark');
    });
  });
}
