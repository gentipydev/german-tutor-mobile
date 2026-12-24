import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/facts/facts_place.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';

import '../appointments/appointments_harness.dart';
import '../places/fake_host.dart';

/// "Was Nico weiß": every fact is there, and each can go.
void main() {
  late AppointmentsBackend backend;
  late FakeHost host;
  final rows = FakeRows();

  setUp(() {
    backend = AppointmentsBackend()
      ..facts = [
        {
          'id': 'f1',
          'kind': 'plan',
          'text_de': 'Termin bei der Bank',
          'happens_at': '2026-12-28T09:00:00Z',
          'day_only': false,
        },
        {
          'id': 'f2',
          'kind': 'likes',
          'text_de': 'Kocht gern',
          'happens_at': null,
          'day_only': false,
        },
      ];
    host = FakeHost(
      features: {'facts', 'appointments'},
      api: backend.api(),
      now: now,
    );
    rows.opened = null;
  });

  Future<void> section(WidgetTester tester) => show(
    tester,
    Material(
      type: MaterialType.transparency,
      child: StatefulBuilder(
        builder: (context, set) => ListView(
          padding: const EdgeInsets.fromLTRB(24, 60, 24, 0),
          children: [const FactsPlace().settings(host, _Rows(rows, set))!],
        ),
      ),
    ),
  );

  Future<void> open(WidgetTester tester) async {
    await section(tester);
    await tester.tap(find.text('Ansehen und löschen'));
    await settle(tester);
  }

  testWidgets('it is read when the row opens, not before', (tester) async {
    await section(tester);
    expect(find.text('Was Nico weiß'), findsOneWidget);
    expect(backend.requests, isEmpty);
    await tester.tap(find.text('Ansehen und löschen'));
    await settle(tester);
    expect(find.text('Termin bei der Bank · 28.12.'), findsOneWidget);
    expect(find.text('Kocht gern'), findsOneWidget);
    expect(find.textContaining('In diese Liste kommt nichts'), findsOneWidget);
  });

  testWidgets('each can be deleted', (tester) async {
    await open(tester);
    await tester.tap(find.byIcon(Icons.delete_outline_rounded).last);
    await settle(tester);
    expect(find.text('Kocht gern'), findsNothing);
    expect(backend.facts.single['id'], 'f1');
    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await settle(tester);
    expect(find.textContaining('Hier steht, was du'), findsOneWidget);
  });

  testWidgets('one that could not be deleted stays, and it says so', (
    tester,
  ) async {
    await open(tester);
    backend.reachable = false;
    await tester.tap(find.byIcon(Icons.delete_outline_rounded).first);
    await settle(tester);
    expect(find.text('Termin bei der Bank · 28.12.'), findsOneWidget);
    expect(find.textContaining('nicht löschen'), findsOneWidget);
  });

  testWidgets('without a connection it can be tried again', (tester) async {
    backend.reachable = false;
    await open(tester);
    expect(find.textContaining('nicht laden'), findsOneWidget);
    backend.reachable = true;
    await tester.tap(find.text('Nochmal versuchen'));
    await settle(tester);
    expect(find.text('Kocht gern'), findsOneWidget);
  });

  testWidgets('its picture', (tester) async {
    host.level = CefrLevel.a1;
    await open(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/facts_help_light.png'),
    );
  });
}

/// The rows of a page that builds again after a tap, as the settings do.
class _Rows extends FakeRows {
  _Rows(this.rows, this.set);

  final FakeRows rows;
  final StateSetter set;

  @override
  bool isOpen(String row) => rows.isOpen(row);

  @override
  void toggle(String row) => set(() => rows.toggle(row));
}
