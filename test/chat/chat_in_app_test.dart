import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/chat/chat_page.dart';
import 'package:german_tutor_mobile/chat/chat_place.dart';
import 'package:german_tutor_mobile/chat/chat_words.dart';
import 'package:german_tutor_mobile/places/places.dart';

import '../data/fake_backend.dart';
import '../places/gate_harness.dart';
import 'chat_harness.dart' show hello, line;

/// Writing with the tutor through the whole app: the menu, the page, the yes,
/// the settings; and nothing of it while it is switched off.
void main() {
  const mine = [ChatPlace()];

  FakeBackend backend() => FakeBackend()
    ..also['GET /v1/me/chat'] = ((_) => {
      'tutor': 'nico',
      'lines': [
        line(0, 'learner', 'Hallo!', at: DateTime(2026, 12, 17, 9)),
        line(1, 'tutor', 'Na!', at: DateTime(2026, 12, 17, 9)),
      ],
      'opening': hello,
      'left': 100,
      'max_chars': 1000,
    });

  Iterable<Object?> consents(FakeBackend server) sync* {
    final preferences = server.me['mia']!['preferences'] as Map;
    if (preferences['writing_consent'] case final said?) yield said;
  }

  test('the app asks the backend for it', () {
    expect(featuresOf(places), contains('chat'));
  });

  testWidgets('switched off, nothing of it is there or asked for', (
    tester,
  ) async {
    final server = backend();
    final app = await openApp(tester, places: mine, backend: server);
    await app.openMenu();
    expect(app.menu, isNot(contains('Schreiben')));
    await app.fromMenu('Einstellungen');
    await app.frames(1500);
    expect(find.text('Schreiben'), findsNothing);
    expect(server.requests.where((r) => r.url.path.contains('chat')), isEmpty);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('from the menu to the page; the yes is said once', (
    tester,
  ) async {
    final server = backend();
    final app = await openApp(
      tester,
      places: mine,
      backend: server,
      on: {'chat'},
    );
    await app.fromMenu('Schreiben');
    await app.settle();
    expect(find.byType(ChatPage), findsOneWidget);
    expect(find.text(hello['text']!), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Einverstanden'));
    await app.settle();
    expect(find.byType(TextField), findsOneWidget);
    expect(consents(server).single, {'given': true, 'version': 2});

    // Begun, left, and there again: the draft, and no second question.
    await tester.enterText(find.byType(TextField), 'Ich wollte');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close_rounded).hitTestable().first);
    await app.settle();
    expect(find.byType(ChatPage), findsNothing);
    await app.fromMenu('Schreiben');
    await app.settle();
    expect(find.text('Nico antwortet mit KI'), findsNothing);
    expect(find.text('Ich wollte'), findsOneWidget);
    expect(find.text('Na!'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded).hitTestable().first);
    await app.settle();
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('the settings take the yes back', (tester) async {
    final server = backend();
    (server.profile('mia', level: 'A1')['preferences']
        as Map)['writing_consent'] = {
      'given': true,
      'version': 2,
    };
    final app = await openApp(
      tester,
      places: mine,
      backend: server,
      on: {'chat'},
    );
    await app.fromMenu('Einstellungen');
    await app.frames(1500);
    final row = find.text('Geschriebenes an OpenAI');
    await tester.ensureVisible(row);
    await app.frames(400);
    await tester.tap(row);
    await app.frames(800);
    final no = find.text(ChatWords.deniedMeans.en);
    await tester.ensureVisible(no);
    await app.frames(400);
    await tester.tap(no);
    await app.settle();
    expect((consents(server).single! as Map)['given'], isFalse);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('after a no, a message that waits does not go', (tester) async {
    // (This backend has no answer for a message: it fails.)
    final server = backend();
    final app = await openApp(
      tester,
      places: mine,
      backend: server,
      on: {'chat'},
      level: 'A2',
    );
    int sent() => server.requests
        .where((r) => r.url.path == '/v1/me/chat/messages')
        .length;
    Future<void> close() async {
      await tester.tap(find.byIcon(Icons.close_rounded).hitTestable().first);
      await app.settle();
    }

    await app.fromMenu('Schreiben');
    await app.settle();
    await tester.tap(find.text('Einverstanden'));
    await app.settle();
    await tester.enterText(find.byType(TextField), 'Hallo Nico!');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await app.settle();
    expect(find.text('Nicht gesendet.'), findsOneWidget);
    expect(find.text('Nochmal senden'), findsOneWidget);
    await close();
    final before = sent();
    expect(before, greaterThan(0));

    // "Nicht erlaubt" in the settings.
    await app.fromMenu('Einstellungen');
    await app.frames(1500);
    final row = find.text('Geschriebenes an OpenAI');
    await tester.ensureVisible(row);
    await app.frames(400);
    await tester.tap(row);
    await app.frames(800);
    final no = find.text(ChatWords.deniedMeans.de);
    await tester.ensureVisible(no);
    await app.frames(400);
    await tester.tap(no);
    await app.settle();
    await tester.binding.handlePopRoute();
    await app.settle();

    // The page again: it is there, and stays there.
    await app.fromMenu('Schreiben');
    await app.settle();
    expect(find.text('Nico antwortet mit KI'), findsOneWidget);
    expect(find.text('Nicht gesendet.'), findsOneWidget);
    expect(find.text('Nochmal senden'), findsNothing);
    expect(find.text('Ändern'), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    await app.settle();
    expect(sent(), before);

    // With a new yes the learner decides.
    await tester.tap(find.text('Einverstanden'));
    await app.settle();
    expect(sent(), before);
    await tester.tap(find.text('Nochmal senden'));
    await app.settle();
    expect(sent(), before + 1);
    await close();
    await tester.pump(const Duration(seconds: 6));
  });
}
