import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/places/place.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/widgets/course/course_page.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_drawings.dart';
import 'package:german_tutor_mobile/widgets/hub/today_card.dart';
import 'package:german_tutor_mobile/widgets/settings/settings_parts.dart';

import '../course/speaking_data_test.dart' show allowanceJson;
import '../data/fake_backend.dart';
import 'gate_harness.dart';

/// The whole chain, for a feature that is only here: switched on by the
/// backend, in the menu, on its page, in Heute, in the settings, and in a call
/// of its own.
class _Walk extends Place {
  const _Walk({this.turn, this.fails = false});

  final TodayTurn? turn;
  final bool fails;

  @override
  String get id => 'walk';

  @override
  PlaceCard menu(PlaceHost host) => fails
      ? throw StateError('no card')
      : const PlaceCard(
          title: 'Spaziergang',
          titleEn: 'A walk',
          line: 'Draußen sprechen.',
          lineEn: 'Speaking outside.',
          drawing: HubDrawing.cards,
        );

  @override
  TodayOffer? today(PlaceHost host) => switch (turn) {
    final turn? => TodayOffer(
      line: (de: 'Spaziergang im Park', en: 'A walk in the park'),
      turn: turn,
      item: 'park',
    ),
    null => null,
  };

  @override
  Widget settings(PlaceHost host, SettingsRows rows) => SettingsSection(
    title: 'Spaziergänge',
    children: [
      SettingRow(
        key: rows.keyOf('way'),
        label: 'Weg',
        value: 'Kurz',
        open: rows.isOpen('way'),
        onToggle: () => rows.toggle('way'),
        choices: SettingOption(
          text: 'Lang',
          selected: false,
          onPressed: () => rows.closeSoon('way'),
        ),
      ),
    ],
  );

  @override
  Widget page(PlaceHost host, {String? item, required VoidCallback close}) =>
      CoursePageFrame(
        onClose: close,
        fromCard: host.fromCard,
        child: Column(
          children: [
            Text('Weg: ${item ?? 'alle'}'),
            TextButton(
              onPressed: () =>
                  host.call(CallRequest(play: 'walk', item: item ?? 'alle')),
              child: const Text('Sprechen'),
            ),
            TextButton(
              onPressed: () => host.open('walk', item: 'see'),
              child: const Text('Zum See'),
            ),
            TextButton(
              onPressed: () => host.open('swim'),
              child: const Text('Schwimmen'),
            ),
            TextButton(
              onPressed: () => host.openTopic('baecker'),
              child: const Text('Zum Bäcker'),
            ),
          ],
        ),
      );
}

const _swim = _Swim();

class _Swim extends EmptyPlace {
  const _Swim();

  @override
  String get id => 'swim';
}

/// Writing with the tutor, as `lib/chat/` has it.
class _Chat extends Place {
  const _Chat();

  @override
  String get id => 'chat';

  @override
  Widget page(PlaceHost host, {String? item, required VoidCallback close}) =>
      CoursePageFrame(
        onClose: close,
        fromCard: host.fromCard,
        child: const Text('Hier wird geschrieben.'),
      );
}

void main() {
  Finder close() => find.byIcon(Icons.close_rounded).hitTestable();
  CoursePageFrame frame(WidgetTester tester) =>
      tester.widget(find.byType(CoursePageFrame));

  testWidgets('switched off, nothing of it is there', (tester) async {
    final app = await openApp(tester, places: const [_Walk()]);
    await app.openMenu();
    expect(app.menu, isNot(contains('Spaziergang')));
    expect(app.menu, containsAll(['Themen', 'Notizbuch', 'Einstellungen']));
    await app.fromMenu('Einstellungen');
    await app.frames(1500);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Spaziergänge'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('the minutes are used up: writing goes on, over the tutor\'s '
      'page and back to it', (tester) async {
    final tomorrow = DateTime.now().toUtc().add(const Duration(days: 1));
    for (final on in [true, false]) {
      final app = await openApp(
        tester,
        places: const [_Chat()],
        on: {if (on) 'chat'},
        backend: FakeBackend()
          ..limitLevels = const ['A1']
          ..allowance = allowanceJson(
            left: 0,
            used: 600,
            starts: DateTime.now().toUtc().toIso8601String(),
            resets: tomorrow.toIso8601String(),
          ),
      );
      // (As after a call: the backend says what is left.)
      tester
          .widget<LiveTutorScreen>(find.byType(LiveTutorScreen))
          .onCallEnded!();
      await app.settle();
      if (app.menuOpen) {
        await tester.tap(find.byTooltip(HubButton.closeLabel));
        await app.frames(1600);
      }
      expect(find.text('deine Minuten mit Nico'), findsOneWidget);
      final writing = find.text('Schreiben geht weiter.');
      expect(writing, on ? findsOneWidget : findsNothing);
      if (on) {
        await tester.tap(writing);
        await app.frames(1000);
        expect(find.text('Hier wird geschrieben.'), findsOneWidget);
        expect(frame(tester).fromCard, isFalse);
        await tester.tap(close());
        await app.frames(1000);
        expect(find.byType(LiveTutorScreen), findsOneWidget);
        expect(app.menuOpen, isFalse);
        expect(writing, findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    }
  });

  testWidgets('switched on: its card stands before the notebook, opens its '
      'page, and × is back in the menu', (tester) async {
    final app = await openApp(tester, places: const [_Walk()], on: {'walk'});
    expect(
      app.backend.requests
          .firstWhere((r) => r.url.path == '/v1/bootstrap')
          .url
          .queryParameters['can'],
      contains('walk'),
    );
    await app.openMenu();
    expect(app.menu.indexOf('Spaziergang'), app.menu.indexOf('Notizbuch') - 1);
    await app.fromMenu('Spaziergang');
    expect(find.text('Weg: alle'), findsOneWidget);
    expect(find.byType(LiveTutorScreen), findsNothing);
    expect(frame(tester).fromCard, isTrue);
    await tester.tap(close());
    await app.frames(1500);
    expect(find.text('Weg: alle'), findsNothing);
    expect(app.menuOpen, isTrue);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('its conversation: the tutor comes and starts it, once', (
    tester,
  ) async {
    final app = await openApp(tester, places: const [_Walk()], on: {'walk'});
    await app.fromMenu('Spaziergang');
    await tester.tap(find.text('Sprechen'));
    await app.frames(3000);
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(app.calls, [const CallRequest(play: 'walk', item: 'alle')]);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a page over a page closes back to it; a call from up there '
      'leaves both', (tester) async {
    final app = await openApp(
      tester,
      places: const [_Walk(), _swim],
      on: {'walk', 'swim'},
    );
    await app.fromMenu('Spaziergang');
    // One that isn't built does nothing, whatever is switched on.
    await tester.tap(find.text('Schwimmen'));
    await app.frames(600);
    expect(find.text('Weg: alle'), findsOneWidget);
    await tester.tap(find.text('Zum See'));
    await app.frames(1000);
    expect(find.text('Weg: see'), findsOneWidget);
    expect(find.text('Weg: alle'), findsNothing);
    await tester.tap(close());
    await app.frames(1000);
    expect(find.text('Weg: alle'), findsOneWidget);
    await tester.tap(find.text('Zum See'));
    await app.frames(1000);
    await tester.tap(find.text('Sprechen'));
    await app.frames(3000);
    expect(find.byType(CoursePageFrame, skipOffstage: false), findsNothing);
    expect(app.calls, [const CallRequest(play: 'walk', item: 'see')]);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('it can lead to a topic of Themen', (tester) async {
    final app = await openApp(tester, places: const [_Walk()], on: {'walk'});
    await app.fromMenu('Spaziergang');
    await tester.tap(find.text('Zum Bäcker'));
    await app.frames(2500);
    expect(find.byType(TopicsScreen), findsOneWidget);
    expect(
      tester.widget<TopicsScreen>(find.byType(TopicsScreen)).openTopic,
      'baecker',
    );
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('what it suggests for today is Heute\'s, and opens it there', (
    tester,
  ) async {
    final app = await openApp(
      tester,
      places: const [_Walk(turn: TodayTurn.first)],
      on: {'walk'},
    );
    await app.openMenu();
    expect(find.text('Spaziergang im Park'), findsOneWidget);
    await tester.tap(find.byType(TodayCard));
    await app.frames(1500);
    expect(find.text('Weg: park'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('its part of the settings, before Datenschutz, one row open at '
      'a time', (tester) async {
    final app = await openApp(tester, places: const [_Walk()], on: {'walk'});
    await app.fromMenu('Einstellungen');
    await app.frames(1500);
    final way = find.text('Weg');
    await tester.ensureVisible(way);
    await app.frames(300);
    expect(
      tester.getTopLeft(find.text('Spaziergänge')).dy,
      lessThan(tester.getTopLeft(find.text(SettingsScreen.privacy)).dy),
    );
    SettingRow row(String label) => tester
        .widgetList<SettingRow>(find.byType(SettingRow))
        .firstWhere((r) => r.label == label);
    await tester.tap(way);
    await app.frames(800);
    expect(row('Weg').open, isTrue);
    final voice = find.text(SettingsScreen.voiceLabel);
    await tester.ensureVisible(voice);
    await app.frames(300);
    await tester.tap(voice);
    await app.frames(800);
    expect(row('Weg').open, isFalse);
    expect(row(SettingsScreen.voiceLabel).open, isTrue);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('switched off again: the next start-up call takes it away', (
    tester,
  ) async {
    final backend = FakeBackend()..features = {'walk'};
    final app = await openApp(
      tester,
      places: const [_Walk()],
      backend: backend,
    );
    await app.openMenu();
    expect(app.menu, contains('Spaziergang'));
    backend.features = {};
    final gate = tester.widget<LiveTutorScreen>(find.byType(LiveTutorScreen));
    expect(gate.places, hasLength(1));
    await app.refresh();
    expect(app.menu, isNot(contains('Spaziergang')));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('one that fails costs nobody the tutor\'s page', (tester) async {
    final app = await openApp(
      tester,
      places: const [_Walk(fails: true)],
      on: {'walk'},
    );
    expect(tester.takeException(), isStateError);
    expect(find.byType(LiveTutorScreen), findsOneWidget);
    expect(app.menu, isNot(contains('Spaziergang')));
  });
}
