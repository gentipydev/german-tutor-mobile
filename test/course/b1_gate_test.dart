// Who gets B1's course (2027), through the whole app: the backend's switch for the
// learner decides, and nothing else. With it: Heute, Grammatik, Themen with its
// unit, and nowhere a word that the course ends at A2. Without it the app is what
// it was, whatever the phone has; and a learner below B1 finds nothing of it.
// (The pages themselves: b1_unit_test.dart.)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/auth/gate_host.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/places/place.dart';
import 'package:german_tutor_mobile/screens/grammar_screen.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/hub/today_card.dart';
import 'package:german_tutor_mobile/level/level_card.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';

import '../data/fake_backend.dart';
import '../places/gate_harness.dart';
import 'b1_course.dart';
import 'course_harness.dart' show unitsOf;

const _upToA2 = ['A0', 'A1', 'A2'], _upToB1 = [..._upToA2, 'B1'];

/// A feature's page that a rule can be opened from, as from a letter's result.
class _Letter extends Place {
  const _Letter();

  static late PlaceHost host;

  @override
  String get id => 'letters';
  @override
  PlaceCard? menu(PlaceHost host) {
    _Letter.host = host;
    return null;
  }

  @override
  Widget page(PlaceHost host, {String? item, required VoidCallback close}) =>
      const SizedBox();
}

void main() {
  tearDown(forgetB1);

  /// A backend whose sets have B1's unit, its card and its place on the path, with
  /// the course on for learners of [levels].
  FakeBackend serves(List<String> levels) {
    final backend = FakeBackend(
      grammarStages: true,
      courseLevels: levels,
      grammarPath: b1Steps(),
    )..grammarSetV2 = b1Cards();
    return backend
      ..content = [...backend.content, ...b1Units()]
      ..contentVersion = 'with b1';
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  }

  Set<String> shown(WidgetTester tester) => {
    for (final card in tester.widgetList<TopicCard>(find.byType(TopicCard)))
      card.topic.id,
  };

  testWidgets('on: Heute with its first unit, Grammatik with its rule, Themen '
      'with its unit over what there is to discuss', (tester) async {
    final backend = serves(_upToB1);
    final app = await openApp(
      tester,
      places: const [],
      level: 'B1',
      backend: backend,
    );
    // (The app says that it knows the course of B1, with every request.)
    expect(backend.requests.map((r) => r.headers[Pieces.headerName]).toSet(), {
      contains('course_b1@1'),
    });
    expect(app.menuOpen, isTrue);
    expect(app.menu, [
      'Heute',
      'Themen',
      'Grammatik',
      'Notizbuch',
      'Einstellungen',
    ]);
    expect(
      find.descendant(
        of: find.byType(TodayCard),
        matching: find.text('Das Zelt war nass · Wörter'),
      ),
      findsOneWidget,
    );
    await app.fromMenu('Themen');
    await app.frames(2500);
    expect(shown(tester), {b1Unit, ...unitsOf('B1')});
    expect(find.text(TopicsScreen.talks), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await app.frames(2500);
    await app.fromMenu('Grammatik');
    await app.frames(1500);
    final page = tester.widget<GrammarScreen>(find.byType(GrammarScreen));
    expect(page.course, isTrue);
    expect(
      [for (final card in page.cards.listFor(TopicLevel.b1)) card.key],
      [b1Rule],
    );
    expect(tester.takeException(), isNull);
    await leave(tester);
  });

  testWidgets('off: the app a B1 learner always had, though the phone still '
      'has it all', (tester) async {
    final app = await openApp(
      tester,
      places: const [_Letter()],
      on: {'letters'},
      level: 'B1',
      backend: serves(_upToA2),
    );
    expect(app.menuOpen, isFalse);
    final page = tester.widget<LiveTutorScreen>(find.byType(LiveTutorScreen));
    expect((page.today, page.onToday, page.onGrammar), (null, null, null));
    await app.openMenu();
    expect(app.menu, ['Themen', 'Notizbuch', 'Einstellungen']);
    await app.fromMenu('Themen');
    await app.frames(2500);
    expect(shown(tester), unitsOf('B1').toSet());
    expect(find.text(TopicsScreen.talks), findsNothing);
    expect(find.text(TopicsScreen.subtitle), findsOneWidget);
    expect(find.byType(StationMarks), findsNothing);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await app.frames(2500);
    // A rule from a letter's result opens as it did; B1's own isn't there.
    expect(GrammarSet.current.has(b1Rule), isTrue);
    (_Letter.host as GateHost).openGrammar('word_order.verb_final');
    await app.frames(1500);
    final rules = tester.widget<GrammarScreen>(find.byType(GrammarScreen));
    expect(rules.course, isFalse);
    expect(rules.cards.has('word_order.verb_final'), isTrue);
    expect(rules.cards.has(b1Rule), isFalse);
    expect(tester.takeException(), isNull);
    await leave(tester);
  });

  testWidgets('switched on, and off again, while the app is open', (
    tester,
  ) async {
    final backend = serves(_upToA2);
    final app = await openApp(
      tester,
      places: const [],
      level: 'B1',
      backend: backend,
    );
    await app.openMenu();
    expect(app.menu, ['Themen', 'Notizbuch', 'Einstellungen']);
    backend.courseLevels = _upToB1;
    await app.refresh();
    await app.openMenu();
    expect(app.menu, containsAllInOrder(['Heute', 'Themen', 'Grammatik']));
    backend.courseLevels = _upToA2;
    await app.refresh();
    await app.openMenu();
    expect(app.menu, ['Themen', 'Notizbuch', 'Einstellungen']);
    await leave(tester);
  });

  testWidgets('a learner at A2 finds nothing of B1, and what was there is as '
      'it was', (tester) async {
    final app = await openApp(
      tester,
      places: const [],
      level: 'A2',
      backend: serves(_upToB1),
    );
    await app.fromMenu('Themen');
    await app.frames(2500);
    expect(shown(tester), unitsOf('A2').toSet());
    expect(find.text(TopicsScreen.talks), findsNothing);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await app.frames(2500);
    await app.fromMenu('Grammatik');
    await app.frames(1500);
    final page = tester.widget<GrammarScreen>(find.byType(GrammarScreen));
    final rules = page.cards.listFor(TopicLevel.a2);
    expect(rules.map((card) => card.level).toSet(), {TopicLevel.a2});
    expect(find.text('Relativpronomen'), findsNothing);
    await leave(tester);
  });

  group('where the course ends, by the switch alone', () {
    const ends = 'Den Kurs gibt es bisher nur bis';

    for (final (levels, from, to, line) in [
      (_upToA2, 'A2', 'B1', '$ends A2. '),
      (_upToB1, 'A2', 'B1', null),
      (_upToB1, 'B1', 'B2', '$ends B1. '),
    ]) {
      testWidgets('the card that suggests $to, with the course up to '
          '${levels.last}', (tester) async {
        final app = await openApp(
          tester,
          places: const [],
          level: from,
          backend: serves(levels)
            ..features = {'level'}
            ..levelOffer = FakeBackend.levelOfferJson('up', from, to),
        );
        if (app.menuOpen) {
          await tester.tap(find.byTooltip(HubButton.closeLabel));
          await app.frames(3400);
        }
        final said = [
          for (final text in tester.widgetList<Text>(
            find.descendant(
              of: find.byType(LevelCard),
              matching: find.byType(Text),
            ),
          ))
            text.data ?? text.textSpan!.toPlainText(),
        ];
        expect(said, contains('Wie wäre es mit $to?'));
        final course = said.where((text) => text.startsWith(ends));
        if (line == null) {
          expect(course, isEmpty);
        } else {
          expect(course.single, startsWith(line));
        }
        await leave(tester);
      });
    }
  });
}
