import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/chat/chat_words.dart';
import 'package:german_tutor_mobile/letters/letters_page.dart';
import 'package:german_tutor_mobile/letters/letters_place.dart';
import 'package:german_tutor_mobile/letters/letters_words.dart';
import 'package:german_tutor_mobile/places/places.dart';

import '../data/fake_backend.dart';
import '../places/gate_harness.dart';
import 'letters_harness.dart' show LettersBackend, written;

/// The exam letter through the whole app: its card, the yes, what the phone
/// keeps; and nothing of it while it is switched off.
void main() {
  const mine = [LettersPlace()];

  FakeBackend backend() {
    final server = FakeBackend();
    final page = LettersBackend().page;
    server.also['GET /v1/me/letters'] = (_) => page;
    server.profile('mia', level: 'A2')['exam'] = 'dtz';
    return server;
  }

  test('the app asks the backend for it', () {
    expect(featuresOf(places), contains('letters'));
  });

  testWidgets('switched off, nothing of it is there or asked for', (
    tester,
  ) async {
    final server = backend();
    final app = await openApp(tester, places: mine, backend: server);
    await app.openMenu();
    expect(app.menu, isNot(contains('Prüfungsbrief')));
    expect(
      server.requests.where((r) => r.url.path.contains('letters')),
      isEmpty,
    );
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('begun, left, and there again', (tester) async {
    final server = backend();
    final app = await openApp(
      tester,
      places: mine,
      backend: server,
      on: {'letters'},
    );
    await app.fromMenu('Prüfungsbrief');
    await app.settle();
    expect(find.byType(LettersPage), findsOneWidget);
    await tester.tap(find.text(LetterWords.begin.de));
    await app.settle();
    await tester.tap(find.text('Einverstanden'));
    await app.settle();
    final preferences = server.me['mia']!['preferences'] as Map;
    expect(preferences['writing_consent'], {'given': true, 'version': 2});
    await tester.tap(find.text(LetterWords.take.de).first);
    await app.settle();
    await tester.enterText(find.byType(TextField), written);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close_rounded).hitTestable().first);
    await app.settle();
    expect(find.byType(LettersPage), findsNothing);

    await app.fromMenu('Prüfungsbrief');
    await app.settle();
    expect(find.text(written), findsOneWidget);
    expect(find.textContaining('Noch '), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded).hitTestable().first);
    await app.settle();

    // The yes is in the settings, also without the chat.
    await app.fromMenu('Einstellungen');
    await app.frames(1500);
    expect(find.text(ChatWords.setting.de), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });
}
