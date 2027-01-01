// "Das nehme ich mit": the checked papers and the learner's own entries, to tick
// off. Only on the phone, and gone with the appointment.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/appointment.dart';
import 'package:german_tutor_mobile/appointments/appointment_desk.dart';
import 'package:german_tutor_mobile/appointments/appointments_place.dart';
import 'package:german_tutor_mobile/appointments/papers.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/doc_store.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';

import '../course/fake_sound.dart';
import '../places/fake_host.dart';
import 'appointments_harness.dart';

const _passport = 'Personalausweis oder Reisepass von allen, die du anmeldest';
const _landlord = 'Bestätigung vom Vermieter (Wohnungsgeberbestätigung)';

void main() {
  test('what is kept reads back, and what can\'t be read is left out', () {
    final papers = const Papers()
        .tick(_passport)
        .add('Brille')
        .add('Stift')
        .tickOwn(1);
    expect(Papers.fromJson(papers.toJson()).toJson(), {
      'ready': [_passport],
      'own': [
        {'text': 'Brille', 'ready': false},
        {'text': 'Stift', 'ready': true},
      ],
    });
    expect(papers.tick(_passport).ready, isEmpty);
    expect(papers.without(0).own.single.text, 'Stift');
    for (final odd in [
      null,
      'x',
      {'ready': 1, 'own': 'x'},
      {
        'ready': [1],
        'own': [
          1,
          {'text': 2},
        ],
      },
    ]) {
      final read = Papers.fromJson(odd);
      expect([...read.ready, ...read.own], isEmpty, reason: '$odd');
    }
  });

  group('on the page', () {
    late AppointmentsBackend backend;
    late AppDatabase db;
    late DocStore docs;
    late FakeHost host;

    setUp(() {
      useSound();
      backend = AppointmentsBackend()..all = real;
    });

    /// What the phone keeps of them.
    Map<String, dynamic>? kept() => docs.peek(AppointmentDesk.papersKey)?.json;

    Future<void> show_(
      WidgetTester tester, {
      CefrLevel level = CefrLevel.a2,
      Size size = const Size(390, 844),
      double textScale = 1,
      Brightness brightness = Brightness.light,
    }) async {
      host = FakeHost(
        features: {'appointments'},
        api: backend.api(),
        now: now,
        level: level,
        docs: docs,
      );
      await tester.pumpWidget(const SizedBox());
      await show(
        tester,
        AppointmentsPlace(alerts: MemoryAppointmentAlerts.new)
            .page(host, close: () {}),
        size: size,
        textScale: textScale,
        brightness: brightness,
      );
    }

    Future<void> open(
      WidgetTester tester, {
      String place = 'buergeramt',
      String reason = 'wohnung_anmelden',
      CefrLevel level = CefrLevel.a2,
      Size size = const Size(390, 844),
      double textScale = 1,
      Brightness brightness = Brightness.light,
    }) async {
      final one = realOne(place, reason);
      backend.appointments['a1'] = one;
      (db, docs) = (await tester.runAsync(() async {
        final (db, docs) = await phone();
        await docs.write(AppointmentDesk.placesKey, real);
        await docs.write(AppointmentDesk.mineKey, {
          'appointments': [one],
        });
        return (db, docs);
      }))!;
      addTearDown(db.close);
      await show_(
        tester,
        level: level,
        size: size,
        textScale: textScale,
        brightness: brightness,
      );
      await store(tester);
    }

    Future<void> tap(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text));
      await settle(tester);
      await tester.tap(find.text(text));
      await settle(tester);
      await store(tester);
    }

    /// What can be ticked of them. (The reminder can be, too.)
    final ticks = find.descendant(
      of: find.byType(PapersList),
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.checked != null,
      ),
    );
    bool isTicked(WidgetTester tester, String text) => tester
        .widget<Semantics>(find.ancestor(of: find.text(text), matching: ticks))
        .properties
        .checked!;

    testWidgets('the checked ones of its reason, and where they are from', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Das nehme ich mit'), findsOneWidget);
      final reason = OfficePlace.listFrom(real).first.of('wohnung_anmelden')!;
      expect(reason.papers, hasLength(4));
      for (final paper in reason.papers) {
        expect(find.text(paper.text.de), findsOneWidget);
        expect(isTicked(tester, paper.text.de), isFalse);
      }
      expect(find.text('Was in deinem Schreiben steht, zählt.'), findsOne);
      expect(
        find.text(
          'Das ist nicht überall gleich. Frag vorher, was du mitbringen '
          'sollst.',
        ),
        findsOne,
      );
      final from = {
        for (final p in reason.papers) p.source.replaceAll('§ ', '§\u00a0'),
      }.join(', ');
      expect(find.text('Geprüft am 30.12.2026 · $from'), findsOne);
    });

    testWidgets('a screen reader can tick them', (tester) async {
      final read = tester.ensureSemantics();
      await open(tester);
      Matcher row({required bool ticked}) => isSemantics(
        label: _passport,
        hasCheckedState: true,
        isChecked: ticked,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      );
      final paper = find.bySemanticsLabel(_passport);
      expect(tester.getSemantics(paper), row(ticked: false));
      await tap(tester, _passport);
      expect(tester.getSemantics(paper), row(ticked: true));
      read.dispose();
    });

    testWidgets('a tick stays on the phone, and can be taken away', (
      tester,
    ) async {
      await open(tester);
      final sent = backend.requests.length;
      for (final row in tester.widgetList(ticks)) {
        expect(tester.getSize(find.byWidget(row)).height, greaterThan(47));
      }
      await tap(tester, _passport);
      expect(isTicked(tester, _passport), isTrue);
      expect(isTicked(tester, _landlord), isFalse);
      // Opened again: it is still there.
      await show_(tester);
      await store(tester);
      expect(isTicked(tester, _passport), isTrue);
      await tap(tester, _passport);
      expect(isTicked(tester, _passport), isFalse);
      expect(kept()!['a1'], {'ready': <String>[], 'own': <Object>[]});
      // Nobody was told.
      for (final request in backend.requests.skip(sent)) {
        expect(request.method, 'GET');
      }
      expect(backend.puts, isEmpty);
    });

    testWidgets('own entries: added, ticked, taken away', (tester) async {
      await open(tester);
      await tap(tester, 'Etwas ergänzen');
      expect(find.text('Das bleibt auf deinem Handy.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '  Meine Lesebrille ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      await store(tester);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Meine Lesebrille'), findsOneWidget);
      await tap(tester, 'Meine Lesebrille');
      expect(isTicked(tester, 'Meine Lesebrille'), isTrue);
      expect(kept()!['a1'], {
        'ready': <String>[],
        'own': [
          {'text': 'Meine Lesebrille', 'ready': true},
        ],
      });
      await tester.tap(find.byTooltip('Meine Lesebrille entfernen'));
      await settle(tester);
      await store(tester);
      expect(find.text('Meine Lesebrille'), findsNothing);
    });

    testWidgets('an empty entry is none', (tester) async {
      await open(tester);
      await tap(tester, 'Etwas ergänzen');
      await tester.enterText(find.byType(TextField), '   ');
      await tap(tester, 'Hinzufügen');
      expect(find.byType(TextField), findsNothing);
      expect(find.byTooltip(' entfernen'), findsNothing);
      expect(kept(), isNull);
    });

    testWidgets('gone with the appointment', (tester) async {
      await open(tester);
      await tap(tester, _passport);
      expect(kept()!.keys, ['a1']);
      await tap(tester, 'Löschen');
      await tap(tester, 'Löschen');
      await store(tester);
      expect(backend.appointments, isEmpty);
      expect(kept(), isEmpty);
    });

    testWidgets('deleted on another phone: gone here, too', (tester) async {
      await open(tester);
      await tap(tester, _passport);
      backend.appointments.clear();
      await show_(tester);
      await store(tester);
      expect(kept(), isEmpty);
    });

    testWidgets('moved to another day: the ticks stay', (tester) async {
      await open(tester);
      await tap(tester, _passport);
      await tap(tester, 'Ändern');
      await tap(tester, 'Heute');
      await tap(tester, 'Weiß ich noch nicht');
      await tap(tester, 'Weiter');
      await tap(tester, 'Bürgeramt');
      await tap(tester, 'Weiter');
      expect(find.text('Heute'), findsOneWidget);
      expect(isTicked(tester, _passport), isTrue);
    });

    testWidgets('for a call they are what lies ready', (tester) async {
      await open(tester, place: 'brief_unterlagen', reason: 'welche');
      expect(find.text('Das lege ich bereit'), findsOneWidget);
      expect(find.text('Das nehme ich mit'), findsNothing);
      expect(find.text('Der Brief mit deinem Aktenzeichen'), findsOneWidget);
    });

    testWidgets('where none are checked there are their own alone, and '
        'nothing is made up', (tester) async {
      await open(tester, place: 'kita', reason: 'wie_es_geht');
      expect(find.text('Das nehme ich mit'), findsOneWidget);
      expect(find.text('Etwas ergänzen'), findsOneWidget);
      expect(ticks, findsNothing);
      expect(find.text('Was in deinem Schreiben steht, zählt.'), findsNothing);
    });

    testWidgets('large text on a small phone stays in its place', (
      tester,
    ) async {
      await open(
        tester,
        level: CefrLevel.a1,
        size: const Size(320, 568),
        textScale: 3.1,
      );
      await tap(tester, 'Etwas ergänzen');
      await tester.enterText(
        find.byType(TextField),
        'Ein sehr langer Eintrag für eine Liste auf einem kleinen Handy',
      );
      await tap(tester, 'Hinzufügen');
      expect(tester.takeException(), isNull);
    });

    group('pictures', () {
      Future<void> picture(WidgetTester tester, String name) async {
        await tester.ensureVisible(find.text('Das nehme ich mit'));
        await Scrollable.ensureVisible(
          tester.element(find.text('Das nehme ich mit')),
        );
        await tester.pump(const Duration(seconds: 1));
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/$name.png'),
        );
      }

      testWidgets('some ready, one of their own', (tester) async {
        await open(tester, level: CefrLevel.a1);
        await tap(tester, _passport);
        await tap(tester, 'Etwas ergänzen');
        await tester.enterText(find.byType(TextField), 'Lesebrille');
        await tap(tester, 'Hinzufügen');
        await picture(tester, 'papers_help_light');
      });

      testWidgets('adding one, in the dark', (tester) async {
        await open(tester, brightness: Brightness.dark);
        await tap(tester, _passport);
        await tap(tester, _landlord);
        await tap(tester, 'Etwas ergänzen');
        await picture(tester, 'papers_adding_dark');
      });
    });
  });
}
