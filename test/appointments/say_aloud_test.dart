// "Das wirst du gefragt": the questions on the page, and practising them (and the
// three sentences) aloud: hear, say, hear oneself, compare. No minute is used and
// nothing recorded is kept.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/appointment.dart';
import 'package:german_tutor_mobile/appointments/appointment_desk.dart';
import 'package:german_tutor_mobile/appointments/appointment_sound.dart';
import 'package:german_tutor_mobile/appointments/appointments_place.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/hear_views.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';

import '../course/fake_sound.dart';
import '../places/fake_host.dart';
import 'appointments_harness.dart';

final _places = OfficePlace.listFrom(real);
OfficeReason _reason(String place, String reason) =>
    _places.firstWhere((p) => p.id == place).of(reason)!;
final _home = _reason('buergeramt', 'wohnung_anmelden');

void main() {
  late AppointmentsBackend backend;
  late FakeHost host;
  late FakeTakes takes;
  late FakeTakePlayer player;
  late FakeUnitSound sound;
  final orb = find.byType(TutorOrb), speaker = find.byType(HearButton);

  setUp(() {
    backend = AppointmentsBackend()..all = real;
    takes = FakeTakes();
    player = FakeTakePlayer();
  });

  /// The page of that appointment; [spoken]: every one of its sentences is recorded.
  Future<void> open(
    WidgetTester tester, {
    CefrLevel level = CefrLevel.a1,
    bool spoken = false,
    String place = 'buergeramt',
    String reason = 'wohnung_anmelden',
    Size size = const Size(390, 844),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    sound = useSound();
    if (spoken) {
      final its = _reason(place, reason);
      recorded([
        for (final q in its.questions) ?q.said.sound,
        for (final s in its.said) ?s.sound,
      ]);
    }
    backend.appointments['a1'] = realOne(place, reason);
    host = FakeHost(
      features: {'appointments'},
      api: backend.api(),
      now: now,
      level: level,
      recorder: () => takes,
      player: () => player,
    );
    await show(
      tester,
      AppointmentsPlace(alerts: MemoryAppointmentAlerts.new)
          .page(host, close: () {}),
      size: size,
      textScale: textScale,
      brightness: brightness,
    );
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pump();
    await tester.tap(find.text(text));
    await settle(tester);
  }

  /// To the first question; what plays by itself has begun.
  Future<void> practise(WidgetTester tester) async {
    await tap(tester, 'Antworten üben');
    await settle(tester);
  }

  /// An answer, until it has been heard again.
  Future<void> say(WidgetTester tester) async {
    await tester.ensureVisible(orb);
    await tester.tap(orb);
    await tester.pump(const Duration(milliseconds: 100));
    takes.speak();
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
  }

  String textOf(AppointmentClip? clip) => [
    ..._home.questions.map((q) => q.said),
    ..._home.said,
  ].firstWhere((s) => s.sound == clip?.key).text.de;
  List<String> heard() => [
    for (final c in sound.played) textOf(c as AppointmentClip),
  ];

  group('what the backend sends', () {
    test('five questions for every reason, each with two good answers', () {
      final offered = [for (final p in _places) ...p.reasons];
      expect(offered, hasLength(36));
      for (final r in [...offered, for (final p in _places) ?p.general]) {
        expect(r.questions, hasLength(5), reason: r.id);
        for (final q in r.questions) {
          expect(q.answers, hasLength(2), reason: q.said.text.de);
          expect(q.said.sound, isNotNull, reason: q.said.text.de);
        }
      }
    });
  });

  testWidgets('the page shows the first two, and how many more there are', (
    tester,
  ) async {
    await open(tester, level: CefrLevel.b1);
    expect(find.text('Das wirst du gefragt'), findsOneWidget);
    for (final (i, q) in _home.questions.indexed) {
      expect(find.text(q.said.text.de), i < 2 ? findsOneWidget : findsNothing);
    }
    expect(find.text('Noch 3 Fragen, ohne Live-Minuten.'), findsOneWidget);
    // Nothing is recorded, so there is no speaker.
    expect(speaker, findsNothing);
  });

  testWidgets('each has its speaker where it is recorded', (tester) async {
    await open(tester, spoken: true);
    expect(speaker, findsNWidgets(3 + 2));
    await tester.ensureVisible(find.text(_home.questions.first.said.text.de));
    await tester.pump();
    await tester.tap(speaker.at(3));
    await tester.pump();
    expect(heard(), [_home.questions.first.said.text.de]);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a backend from before them: nothing of it is there', (
    tester,
  ) async {
    await open(tester);
    backend
      ..all = null
      ..appointments['a1'] = {
        ...realOne('buergeramt', 'wohnung_anmelden'),
        'situation': 'bank',
        'reason': null,
      };
    await tester.pumpWidget(const SizedBox());
    await show(
      tester,
      AppointmentsPlace(alerts: MemoryAppointmentAlerts.new)
          .page(host, close: () {}),
    );
    expect(find.text('Deine drei Sätze'), findsOneWidget);
    expect(find.text('Das wirst du gefragt'), findsNothing);
  });

  group('practising the answers', () {
    testWidgets(
      'all five, hearing oneself and then two good answers, without a '
      'minute',
      (tester) async {
        await open(tester);
        final asked = backend.requests.length;
        await practise(tester);
        for (final (i, q) in _home.questions.indexed) {
          expect(find.text(q.said.text.de), findsOneWidget);
          expect(find.text(q.said.text.en), findsOneWidget);
          expect(find.text('So kann man antworten'), findsNothing);
          expect(find.text('Passt'), findsNothing);
          await say(tester);
          expect(player.played, hasLength(i + 1));
          for (final a in q.answers) {
            expect(find.text(a.de), findsOneWidget, reason: q.said.text.de);
          }
          await tap(tester, 'Passt');
        }
        // At the end the way to the rehearsal.
        expect(find.text('Geschafft!'), findsOneWidget);
        expect(find.text('Mit Nico üben'), findsOneWidget);
        expect(host.calls, isEmpty);
        expect(backend.requests, hasLength(asked), reason: 'nobody was asked');
        await tap(tester, 'Jetzt üben');
        expect(host.calls.single.item, 'a1');
      },
    );

    testWidgets('their own voice comes first, then the answers', (
      tester,
    ) async {
      await open(tester);
      await practise(tester);
      await tester.tap(orb);
      await tester.pump(const Duration(milliseconds: 100));
      takes.speak();
      await settle(tester);
      expect(player.played, ['take']);
      expect(find.text('So kann man antworten'), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('So kann man antworten'), findsOneWidget);
      // Their own again, as often as they like.
      await tester.tap(find.byKey(const ValueKey('say-aloud-take')));
      await settle(tester);
      expect(player.played, ['take', 'take']);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('nothing of it is judged', (tester) async {
      await open(tester);
      await practise(tester);
      await say(tester);
      for (final word in ['richtig', 'falsch', 'Fehler', '%', 'Punkt']) {
        expect(find.textContaining(word), findsNothing);
      }
    });

    testWidgets('the question is said by itself, again, and slowly', (
      tester,
    ) async {
      await open(tester, spoken: true);
      await practise(tester);
      final first = _home.questions.first.said.text.de;
      expect(heard(), [first]);
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(speaker);
      await tester.pump();
      expect(heard(), [first, first]);
      // A second tap stops it.
      await tester.tap(speaker);
      await tester.pump();
      expect(sound.playing.value, isNull);
      await tap(tester, 'Langsamer');
      expect(heard(), [first, first, first]);
      expect(sound.speeds, [1, 1, 0.75]);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('from A2 on it is heard first, and read on asking', (
      tester,
    ) async {
      await open(tester, level: CefrLevel.a2, spoken: true);
      await practise(tester);
      final first = _home.questions.first;
      expect(find.text(first.said.text.de), findsNothing);
      await tap(tester, 'Text zeigen');
      expect(find.text(first.said.text.de), findsOneWidget);
      expect(find.text('Text zeigen'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await say(tester);
      await tap(tester, 'Passt');
      // The next one is heard first again; with the answers its text comes, too.
      final second = _home.questions[1];
      expect(find.text(second.said.text.de), findsNothing);
      await say(tester);
      expect(find.text(second.said.text.de), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('without a recording it can always be read', (tester) async {
      await open(tester, level: CefrLevel.b1);
      await practise(tester);
      expect(find.text(_home.questions.first.said.text.de), findsOneWidget);
      expect(find.text('Text zeigen'), findsNothing);
      expect(find.text('Langsamer'), findsNothing);
      expect(speaker, findsNothing);
    });

    testWidgets('who doesn\'t want to speak now reads the answers', (
      tester,
    ) async {
      await open(tester);
      await practise(tester);
      await tap(tester, 'Antworten zeigen');
      expect(find.text(_home.questions.first.answers.first.de), findsOneWidget);
      expect(takes.asked, isEmpty);
      await tap(tester, 'Passt');
      expect(find.text(_home.questions[1].said.text.de), findsOneWidget);
      expect(find.text('Antworten zeigen'), findsOneWidget);
    });

    testWidgets('without a microphone it still works', (tester) async {
      await open(tester);
      takes.fails = true;
      await practise(tester);
      await tester.tap(orb);
      await settle(tester);
      expect(
        find.text('Ohne Mikrofon: Antworte laut und vergleiche.'),
        findsOneWidget,
      );
      expect(find.text('So kann man antworten'), findsOneWidget);
      await tap(tester, 'Passt');
      expect(find.text(_home.questions[1].said.text.de), findsOneWidget);
    });

    testWidgets('nothing heard: it asks for it once more', (tester) async {
      await open(tester);
      await practise(tester);
      await tester.tap(orb);
      await tester.pump(const Duration(milliseconds: 100));
      takes.speak(loudMs: 0, quietMs: 8100);
      await settle(tester);
      expect(find.text('Nichts gehört. Noch einmal?'), findsOneWidget);
      expect(find.text('So kann man antworten'), findsNothing);
      expect(player.played, isEmpty);
    });

    testWidgets('while the mic is open nothing plays', (tester) async {
      await open(tester, spoken: true);
      await practise(tester);
      // (A tap on the orb while the question is still being said ends that.)
      expect(sound.playing.value, isNotNull);
      await tester.tap(orb);
      await settle(tester);
      expect(sound.playing.value, isNull);
      final before = sound.played.length;
      await tester.tap(speaker, warnIfMissed: false);
      await tester.tap(find.text('Langsamer'), warnIfMissed: false);
      await settle(tester);
      expect(sound.played, hasLength(before));
      takes.speak();
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets(
      'something else is tapped while the mic opens: it closes again',
      (tester) async {
        takes.opens = const Duration(milliseconds: 400);
        await open(tester, spoken: true);
        await practise(tester);
        await tester.tap(orb);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(speaker);
        await settle(tester);

        expect(takes.asked, ['start', 'stop']);
        expect(find.text('Tippen und sprechen'), findsOneWidget);
        expect(heard(), List.filled(2, _home.questions.first.said.text.de));
      },
    );

    testWidgets('tapped twice while the mic opens: it stays open for them', (
      tester,
    ) async {
      takes.opens = const Duration(milliseconds: 400);
      await open(tester);
      await practise(tester);
      await tester.tap(orb);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(orb);
      await settle(tester);

      expect(takes.asked, ['start', 'start']);
      expect(find.text('Tippen zum Beenden'), findsOneWidget);
    });

    testWidgets('left in the middle: the mic closes, and nothing is kept', (
      tester,
    ) async {
      await open(tester, spoken: true);
      await practise(tester);
      await tester.tap(orb);
      await settle(tester);
      expect(takes.asked, ['start']);
      // × leads back to the appointment.
      await tester.tap(find.byIcon(Icons.close_rounded));
      await settle(tester);
      expect(find.text('Deine drei Sätze'), findsOneWidget);
      expect(takes.asked, ['start', 'discard']);
      expect(sound.playing.value, isNull);
    });

    testWidgets('left while a take is being written: it goes, too', (
      tester,
    ) async {
      await open(tester);
      takes.writes = const Duration(seconds: 2);
      await practise(tester);
      await tester.tap(orb);
      await settle(tester);
      takes.speak();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byIcon(Icons.close_rounded));
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(takes.asked, ['start', 'stop', 'discard', 'discard']);
      expect(player.played, isEmpty);
    });

    testWidgets('the dots say where they are', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      await practise(tester);
      expect(find.bySemanticsLabel('Frage 1 von 5'), findsOneWidget);
      await tap(tester, 'Antworten zeigen');
      await tap(tester, 'Passt');
      expect(find.bySemanticsLabel('Frage 2 von 5'), findsOneWidget);
      expect(tester.widget<ProgressDots>(find.byType(ProgressDots)).marks, [
        StepMark.done,
        StepMark.current,
        for (var i = 0; i < 3; i++) StepMark.waiting,
      ]);
      semantics.dispose();
    });

    testWidgets('nothing talks over a screen reader by itself', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await open(tester, spoken: true);
      await practise(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(sound.played, isEmpty);
      await tester.tap(speaker);
      await tester.pump();
      expect(sound.played, hasLength(1));
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('once it was open, it works without the internet', (
      tester,
    ) async {
      await open(tester);
      final (db, docs) = (await tester.runAsync(() async {
        final (db, docs) = await phone();
        await docs.write(AppointmentDesk.placesKey, real);
        await docs.write(AppointmentDesk.mineKey, {
          'appointments': [realOne('buergeramt', 'wohnung_anmelden')],
        });
        return (db, docs);
      }))!;
      addTearDown(db.close);
      backend.reachable = false;
      await tester.pumpWidget(const SizedBox());
      host = FakeHost(
        features: {'appointments'},
        api: backend.api(),
        now: now,
        docs: docs,
        recorder: () => takes,
        player: () => player,
      );
      await show(
        tester,
        AppointmentsPlace(alerts: MemoryAppointmentAlerts.new)
            .page(host, close: () {}),
      );
      await practise(tester);
      await say(tester);
      expect(find.text(_home.questions.first.answers.last.de), findsOneWidget);
    });

    testWidgets('large text on a small phone stays in its place', (
      tester,
    ) async {
      for (final scale in [1.0, 2.0, 3.1]) {
        await tester.pumpWidget(const SizedBox());
        await open(
          tester,
          spoken: true,
          size: const Size(320, 568),
          textScale: scale,
        );
        await practise(tester);
        await say(tester);
        expect(tester.takeException(), isNull, reason: '$scale');
        await tester.ensureVisible(find.byType(ContinueButton));
        await tap(tester, 'Passt');
        expect(tester.takeException(), isNull, reason: '$scale');
        await tester.pump(const Duration(seconds: 2));
      }
    });
  });

  group('the three sentences', () {
    testWidgets('hear, say, compare', (tester) async {
      await open(tester, level: CefrLevel.b1, spoken: true);
      await tap(tester, 'Sätze laut üben');
      await settle(tester);
      final first = _home.said.first.text.de;
      // Always to read: they are to say just this.
      expect(find.text(first), findsOneWidget);
      expect(find.text('Antworten zeigen'), findsNothing);
      expect(heard(), [first]);
      await tester.pump(const Duration(seconds: 2));
      await say(tester);
      expect(player.played, ['take']);
      expect(heard(), [first, first], reason: 'theirs, then as it is said');
      await tap(tester, 'Passt');
      expect(find.text(_home.said[1].text.de), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('without a recording and without a microphone', (tester) async {
      await open(tester);
      takes.fails = true;
      await tap(tester, 'Sätze laut üben');
      for (final said in _home.said) {
        expect(find.text(said.text.de), findsOneWidget);
        await tester.tap(orb);
        await settle(tester);
        expect(find.text('Ohne Mikrofon: Lies den Satz laut.'), findsOneWidget);
        await tap(tester, 'Passt');
      }
      expect(find.text('Geschafft!'), findsOneWidget);
      await tap(tester, 'Zurück zum Termin');
      expect(find.text('Deine drei Sätze'), findsOneWidget);
    });
  });

  group('pictures', () {
    Future<void> picture(WidgetTester tester, String name) async {
      await tester.pump(const Duration(seconds: 1));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/$name.png'),
      );
    }

    testWidgets('the questions on the page, with their sound', (tester) async {
      await open(tester, level: CefrLevel.a2, spoken: true);
      await picture(tester, 'aloud_page_light');
    });

    testWidgets('heard, and not read yet, in the dark', (tester) async {
      await open(
        tester,
        level: CefrLevel.b1,
        spoken: true,
        brightness: Brightness.dark,
      );
      await practise(tester);
      await picture(tester, 'aloud_heard_dark');
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a question to read, with help', (tester) async {
      await open(tester);
      await practise(tester);
      await picture(tester, 'aloud_question_help_light');
    });

    testWidgets('how one can answer', (tester) async {
      await open(tester, spoken: true);
      await practise(tester);
      await say(tester);
      await picture(tester, 'aloud_answers_help_light');
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('how one can answer, in the dark', (tester) async {
      await open(tester, level: CefrLevel.b1, brightness: Brightness.dark);
      await practise(tester);
      await say(tester);
      await picture(tester, 'aloud_answers_dark');
    });

    testWidgets('after the last one', (tester) async {
      await open(tester, level: CefrLevel.a2);
      await practise(tester);
      for (var i = 0; i < 5; i++) {
        await tap(tester, 'Antworten zeigen');
        await tap(tester, 'Passt');
      }
      await picture(tester, 'aloud_done_light');
    });

    testWidgets('on a small phone, with large text', (tester) async {
      await open(
        tester,
        spoken: true,
        size: const Size(320, 568),
        textScale: 1.6,
      );
      await practise(tester);
      await picture(tester, 'aloud_small_large_text');
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
