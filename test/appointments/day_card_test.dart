// The card for the day: what stands on it, where it is opened from, and that it is
// there without a connection, with the screen on for as long as it is open.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/appointment.dart';
import 'package:german_tutor_mobile/appointments/appointment_desk.dart';
import 'package:german_tutor_mobile/appointments/appointments_page.dart';
import 'package:german_tutor_mobile/appointments/appointments_place.dart';
import 'package:german_tutor_mobile/appointments/day_card.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/course/unit_clips.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/doc_store.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/places/place.dart';
import 'package:german_tutor_mobile/widgets/topics/hear_views.dart';

import '../course/fake_sound.dart';
import '../places/fake_host.dart';
import 'appointments_harness.dart';

const _show = 'Ich lerne Deutsch. Bitte sprechen Sie langsam.';
const _repeat = 'Können Sie das bitte wiederholen?';
const _passport = 'Personalausweis oder Reisepass von allen, die du anmeldest';

void main() {
  late AppointmentsBackend backend;
  late AppDatabase db;
  late DocStore docs;
  late FakeHost host;
  late FakeUnitSound sound;
  late int closed;

  /// Today at half past eleven: an hour and a half from [now].
  final today = DateTime(2026, 12, 24, 11, 30);

  setUp(() async {
    sound = useSound();
    backend = AppointmentsBackend()..all = real;
    closed = 0;
    (db, docs) = await phone();
    await docs.write(AppointmentDesk.placesKey, real);
  });
  tearDown(() => db.close());

  /// The page with [all], opened at [item], as in a later run: the phone has had
  /// them before.
  Future<void> open(
    WidgetTester tester,
    List<Map<String, dynamic>> all, {
    String? item,
    DateTime? clock,
    CefrLevel level = CefrLevel.a2,
    Brightness brightness = Brightness.light,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    for (final a in all) {
      backend.appointments[a['id'] as String] = a;
    }
    await tester.runAsync(
      () => docs.write(AppointmentDesk.mineKey, {'appointments': all}),
    );
    host = FakeHost(
      features: {'appointments'},
      api: backend.api(),
      now: clock ?? now,
      level: level,
      docs: docs,
    );
    await show(
      tester,
      AppointmentsPlace(alerts: MemoryAppointmentAlerts.new)
          .page(host, item: item, close: () => closed++),
      brightness: brightness,
      size: size,
      textScale: textScale,
    );
    await store(tester);
  }

  final card = find.byType(DayCard);
  final entry = find.text('Karte für den Termin');
  final cross = find.byIcon(Icons.close_rounded).hitTestable();
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await settle(tester);
    await tester.tap(finder);
    await settle(tester);
    await store(tester);
  }

  /// What stands on the card, in its order.
  List<String> texts(WidgetTester tester) => [
    for (final t in tester.widgetList<Text>(
      find.descendant(of: card, matching: find.byType(Text)),
    ))
      t.data!,
  ];

  group('what stands on it', () {
    testWidgets(
      'at an office: the line to show, the sentences, the papers, and '
      'what to say when one does not understand',
      (tester) async {
        final one = realOne('buergeramt', 'wohnung_anmelden', at: today);
        final reason = OfficePlace.listFrom(real).first.of('wohnung_anmelden');
        final listed = [for (final p in reason!.papers) p.text.de];
        expect(listed, hasLength(4));
        await open(tester, [one], item: AppointmentsPage.cardOf('a1'));
        expect(find.text('Heute, 11:30 Uhr'), findsOneWidget);
        expect(find.text('Bürgeramt'), findsOneWidget);
        expect(
          find.text('auch: Bürgerbüro, Einwohnermeldeamt'),
          findsOneWidget,
        );
        expect(texts(tester), [
          _show,
          'Deine drei Sätze',
          for (final p in one['phrases'] as List) (p as Map)['de'],
          'Das nehme ich mit',
          ...listed,
          'Was in deinem Schreiben steht, zählt.',
          'Wenn du etwas nicht verstehst',
          _repeat,
          'Können Sie bitte langsamer sprechen?',
          'Können Sie mir das bitte aufschreiben?',
          'Können Sie das bitte einfacher sagen?',
        ]);
      },
    );

    testWidgets('where there are important numbers, these too', (tester) async {
      await open(tester, [
        realOne('arzt', 'schmerzen', at: today),
      ], item: AppointmentsPage.cardOf('a1'));
      expect(
        texts(tester),
        containsAllInOrder([
          'Wichtige Nummern',
          '112',
          'Notruf, Tag und Nacht: Jemand ist in Lebensgefahr, oder es brennt.',
          '116117',
          'Geprüft am 30.12.2026 · gesund.bund.de',
        ]),
      );
    });

    testWidgets('for a call: what to say first, and how to read it meanwhile', (
      tester,
    ) async {
      await open(tester, [
        realOne('brief_unterlagen', 'welche', at: DateTime(2026, 12, 24, 12)),
      ], item: AppointmentsPage.cardOf('a1'));
      expect(find.text('Heute'), findsOneWidget);
      expect(find.text('Anruf: Unterlagen fehlen'), findsOneWidget);
      final all = texts(tester);
      expect(all.take(3), [
        'Guten Tag, mein Name ist …',
        _show,
        'Mach beim Anruf den Lautsprecher an. Dann kannst du hier mitlesen.',
      ]);
      // (Nobody writes anything down for you on the phone.)
      expect(all, contains('Können Sie mir das bitte schriftlich geben?'));
      expect(all, isNot(contains('Können Sie mir das bitte aufschreiben?')));
    });

    testWidgets('every reason there is has one', (tester) async {
      for (final place in [
        ...(real['situations'] as List),
        ...(real['letters'] as List),
      ].cast<Map<String, dynamic>>()) {
        for (final reason in [
          ...(place['reasons'] as List),
          place['general'],
        ].cast<Map<String, dynamic>>()) {
          final id = '${place['id']}.${reason['id']}';
          await tester.pumpWidget(const SizedBox());
          await open(
            tester,
            [realOne(place['id'] as String, reason['id'] as String)],
            item: AppointmentsPage.cardOf('a1'),
            level: CefrLevel.a1,
          );
          final all = texts(tester);
          expect(all, contains(_show), reason: id);
          for (final key in ['phrases', 'papers', 'numbers']) {
            for (final text in (reason[key] as List).cast<Map>()) {
              expect(all, contains(text['de']), reason: id);
            }
          }
          expect(tester.takeException(), isNull, reason: id);
        }
      }
    });

    testWidgets('a backend from before it: the app\'s own line, and the three '
        'sentences', (tester) async {
      backend = AppointmentsBackend();
      final old = Map.of(backend.situations)..remove('day');
      await tester.runAsync(() => docs.write(AppointmentDesk.placesKey, old));
      final one = realOne('bank', 'konto_eroeffnen', at: today)
        ..remove('reason')
        ..['phrases'] = [account, papers, slower];
      await open(tester, [one], item: AppointmentsPage.cardOf('a1'));
      expect(texts(tester), [
        _show,
        'Deine drei Sätze',
        account['de'],
        papers['de'],
        slower['de'],
      ]);
    });
  });

  group('where it is opened from', () {
    testWidgets('before the day at the end of the page; × and back lead to it '
        'again', (tester) async {
      await open(tester, [realOne('buergeramt', 'wohnung_anmelden')]);
      expect(entry, findsOneWidget);
      expect(
        tester.getTopLeft(entry).dy,
        greaterThan(tester.getTopLeft(find.text('Gut zu wissen')).dy),
      );
      await tap(tester, entry);
      expect(card, findsOneWidget);
      expect(find.text('Morgen, 9:30 Uhr'), findsOneWidget);
      await tester.tap(cross);
      await settle(tester);
      expect(card, findsNothing);
      expect(find.text('Mit Nico üben'), findsOneWidget);
      expect(closed, 0);
      await tap(tester, entry);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(card, findsNothing);
      expect(find.text('Mit Nico üben'), findsOneWidget);
    });

    testWidgets('on the day right under the time', (tester) async {
      await open(tester, [
        realOne('buergeramt', 'wohnung_anmelden', at: today),
      ]);
      expect(entry, findsOneWidget);
      expect(
        tester.getTopLeft(entry).dy,
        lessThan(tester.getTopLeft(find.text('Deine drei Sätze')).dy),
      );
    });

    testWidgets('also when it should be over: one waits long there', (
      tester,
    ) async {
      final one = realOne('buergeramt', 'wohnung_anmelden', at: today);
      await open(tester, [one], clock: DateTime(2026, 12, 24, 12, 45));
      expect(find.text('Wie war der Termin?'), findsOneWidget);
      await tap(tester, entry);
      expect(card, findsOneWidget);
      expect(find.text('Heute, 11:30 Uhr'), findsOneWidget);
      // On the next day nobody needs it any more.
      await tester.pumpWidget(const SizedBox());
      await open(tester, [one], clock: DateTime(2026, 12, 25, 9));
      expect(find.text('Wie war der Termin?'), findsOneWidget);
      expect(entry, findsNothing);
    });

    testWidgets('open, it stays when the appointment is over', (tester) async {
      await open(tester, [
        realOne('buergeramt', 'wohnung_anmelden', at: today),
      ], item: AppointmentsPage.cardOf('a1'));
      host.now = DateTime(2026, 12, 24, 12, 45);
      // Back in the app: the page looks again.
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      await store(tester);
      expect(card, findsOneWidget);
      await tester.tap(cross);
      await settle(tester);
      expect(find.text('Wie war der Termin?'), findsOneWidget);
    });

    testWidgets('of two, the one that was tapped', (tester) async {
      await open(tester, [
        realOne('buergeramt', 'wohnung_anmelden', at: today),
        realOne(
          'brief_zahlung',
          'raten',
          id: 'c1',
          at: DateTime(2026, 12, 28, 12),
        ),
      ]);
      await tap(tester, find.text('Anruf: Eine Zahlung'));
      await tap(tester, find.text('Karte für den Anruf'));
      expect(find.text('Anruf: Eine Zahlung'), findsOneWidget);
      expect(find.text('Montag, 28.12.'), findsOneWidget);
    });
  });

  group('in Heute and in the menu', () {
    final place = AppointmentsPlace(alerts: MemoryAppointmentAlerts.new);

    /// What both say at [clock] with [all].
    Future<(TodayOffer?, PlaceCard)> says(
      List<Map<String, dynamic>> all, {
      DateTime? clock,
      CefrLevel level = CefrLevel.b1,
    }) async {
      await docs.write(AppointmentDesk.mineKey, {'appointments': all});
      final host = FakeHost(
        features: {'appointments'},
        docs: docs,
        now: clock ?? now,
        level: level,
      );
      return (place.today(host), place.menu(host)!);
    }

    final one = realOne('bank', 'konto_eroeffnen', at: today);
    final call = realOne(
      'brief_zahlung',
      'raten',
      id: 'c1',
      at: DateTime(2026, 12, 24, 12),
    );

    test(
      'on the day Heute has the card, and the menu says when it is',
      () async {
        final (offer, menu) = await says([one]);
        expect(offer!.line.de, 'Heute, 11:30 Uhr: alles für den Termin.');
        expect(offer.line.en, 'Today, 11:30: everything for the appointment.');
        expect(offer.item, AppointmentsPage.cardOf('a1'));
        expect(offer.turn, TodayTurn.first);
        expect((menu.line, menu.lineEn), ('Heute, 11:30 Uhr', 'Today, 11:30'));
      },
    );

    test('a call about a letter, too', () async {
      final (offer, menu) = await says([call]);
      expect(offer!.line.de, 'Heute: alles für den Anruf beim Amt.');
      expect(offer.item, AppointmentsPage.cardOf('c1'));
      expect(menu.line, 'Heute: Anruf beim Amt');
    });

    test('the day before Heute asks to practise, and opens the page', () async {
      final (offer, menu) = await says([
        one,
      ], clock: DateTime(2026, 12, 23, 20));
      expect(offer!.line.de, 'Morgen ist der Termin. Noch einmal üben?');
      expect(offer.item, 'a1');
      expect(menu.line, 'Morgen, 11:30 Uhr');
    });

    test('further off the menu alone says it; then what it is for', () async {
      final (offer, menu) = await says([
        one,
      ], clock: DateTime(2026, 12, 20, 20));
      expect(offer, isNull);
      expect(menu.line, 'Donnerstag, 24.12., 11:30 Uhr');
      final (none, usual) = await says(const []);
      expect(none, isNull);
      expect(usual.line, 'Amt, Arzt oder ein Brief: vorher einmal üben.');
      // Over: Heute asks, and the menu is as always.
      final (how, after) = await says([one], clock: DateTime(2026, 12, 24, 13));
      expect(how!.line.de, 'Wie war der Termin?');
      expect(after.line, usual.line);
    });

    test('neither names a place or a letter', () async {
      for (final all in [
        [one],
        [call],
      ]) {
        final (offer, menu) = await says(all);
        for (final name in ['Bank', 'Konto', 'Zahlung', 'Raten']) {
          expect('${offer!.line} ${menu.line}', isNot(contains(name)));
        }
      }
    });
  });

  group('on the day itself', () {
    final one = realOne('buergeramt', 'wohnung_anmelden', at: today);

    testWidgets('all of it is there without a connection, to tick off too', (
      tester,
    ) async {
      final papers = {
        'a1': {
          'ready': [_passport],
          'own': [
            {'text': 'Lesebrille', 'ready': false},
          ],
        },
      };
      await tester.runAsync(
        () => docs.write(AppointmentDesk.papersKey, papers),
      );
      backend.reachable = false;
      await open(tester, [one], item: AppointmentsPage.cardOf('a1'));
      expect(
        texts(tester),
        containsAllInOrder([_show, _passport, 'Lesebrille', _repeat]),
      );
      // Ticked, not added to and not taken away from.
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(find.text('Etwas ergänzen'), findsNothing);
      expect(find.byTooltip('Lesebrille entfernen'), findsNothing);
      await tap(tester, find.text('Lesebrille'));
      expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(2));
      final kept = docs.peek(AppointmentDesk.papersKey)!.json['a1'] as Map;
      expect((kept['own'] as List).single, {
        'text': 'Lesebrille',
        'ready': true,
      });
    });

    testWidgets('the screen stays on while it is open, and only then', (
      tester,
    ) async {
      final asked = <Object?>[];
      const channel = MethodChannel('deutsch_mit_nico/screen');
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(
          channel,
          (c) async => asked.add(c.arguments),
        );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await open(tester, [one]);
      expect(asked, isEmpty);
      await tap(tester, entry);
      expect(asked, [true]);
      await tester.tap(cross);
      await settle(tester);
      expect(asked, [true, false]);
      // The whole page goes at once.
      await tap(tester, entry);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      expect(asked, [true, false, true, false]);
    });

    testWidgets(
      'with sound: a tap on a sentence says it, a second one stops it, '
      'and so does closing',
      (tester) async {
        recorded([
          'ich_lerne_deutsch_bitte_152332ad',
          'koennen_sie_das_bitte_9ff10460',
        ]);
        String? plays() => (sound.playing.value as UnitClip?)?.key;
        await open(tester, [one], item: AppointmentsPage.cardOf('a1'));
        // Beside these two, and beside no other.
        expect(find.byType(HearButton), findsNWidgets(2));
        await tester.tap(find.text(_show));
        await tester.pump();
        expect(plays(), 'ich_lerne_deutsch_bitte_152332ad');
        await tester.tap(find.text(_show));
        await tester.pump();
        expect(plays(), isNull);
        await tester.ensureVisible(find.text(_repeat));
        await settle(tester);
        await tester.tap(find.text(_repeat));
        await tester.pump();
        expect(plays(), 'koennen_sie_das_bitte_9ff10460');
        await tester.tap(cross);
        await settle(tester);
        expect(plays(), isNull);
        expect(sound.played, hasLength(2));
      },
    );

    testWidgets('without sound there is nothing to tap on', (tester) async {
      await open(tester, [one], item: AppointmentsPage.cardOf('a1'));
      expect(find.byType(HearButton), findsNothing);
      await tester.tap(find.text(_show));
      await settle(tester);
      expect(sound.played, isEmpty);
    });
  });

  group('pictures', () {
    Future<void> picture(WidgetTester tester, String name) => expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'),
    );
    Future<void> down(WidgetTester tester, Finder to) async {
      await Scrollable.ensureVisible(tester.element(to), alignment: 0.9);
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('at an office, with help', (tester) async {
      await open(
        tester,
        [realOne('buergeramt', 'wohnung_anmelden', at: today)],
        item: AppointmentsPage.cardOf('a1'),
        level: CefrLevel.a1,
      );
      await picture(tester, 'day_card_help_light');
    });

    testWidgets('at the doctor\'s, with sound, in the dark', (tester) async {
      final one = realOne('arzt', 'schmerzen', at: today);
      recorded([
        'ich_lerne_deutsch_bitte_152332ad',
        for (final p in (one['phrases'] as List).cast<Map>())
          ?p['sound'] as String?,
      ]);
      await open(
        tester,
        [one],
        item: AppointmentsPage.cardOf('a1'),
        level: CefrLevel.b1,
        brightness: Brightness.dark,
      );
      await picture(tester, 'day_card_sound_dark');
    });

    testWidgets('and the numbers at its end', (tester) async {
      await open(tester, [
        realOne('arzt', 'schmerzen', at: today),
      ], item: AppointmentsPage.cardOf('a1'));
      await down(tester, find.textContaining('Geprüft am'));
      await picture(tester, 'day_card_numbers_light');
    });

    testWidgets('for a call', (tester) async {
      await open(tester, [
        realOne('brief_unterlagen', 'welche', at: DateTime(2026, 12, 24, 12)),
      ], item: AppointmentsPage.cardOf('a1'));
      await picture(tester, 'day_card_call_light');
    });

    testWidgets('large text on a small phone stays in its place', (
      tester,
    ) async {
      await open(
        tester,
        [realOne('auslaenderbehoerde', 'verlaengern', at: today)],
        item: AppointmentsPage.cardOf('a1'),
        level: CefrLevel.a1,
        size: const Size(320, 568),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await picture(tester, 'day_card_small_large_text');
    });

    testWidgets('the page on the day itself', (tester) async {
      await open(tester, [
        realOne('buergeramt', 'wohnung_anmelden', at: today),
      ], level: CefrLevel.a1);
      await picture(tester, 'appointment_on_the_day_help_light');
    });

    testWidgets('and the end of it before the day', (tester) async {
      await open(tester, [realOne('buergeramt', 'wohnung_anmelden')]);
      await down(tester, find.text('Löschen'));
      await picture(tester, 'appointment_end_light');
    });
  });
}
