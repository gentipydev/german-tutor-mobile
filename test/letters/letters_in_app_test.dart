import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/chat/chat_words.dart';
import 'package:german_tutor_mobile/letters/letter_desk.dart';
import 'package:german_tutor_mobile/letters/letter_models.dart';
import 'package:german_tutor_mobile/letters/letters_page.dart';
import 'package:german_tutor_mobile/letters/letters_place.dart';
import 'package:german_tutor_mobile/letters/letters_words.dart';
import 'package:german_tutor_mobile/places/places.dart';

import '../data/fake_backend.dart';
import '../places/gate_harness.dart';
import 'letters_harness.dart' show LettersBackend, course, written;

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

  testWidgets('a yes from before the letters: asked once more, and only once', (
    tester,
  ) async {
    final server = backend();
    Map<Object?, Object?> preferences() =>
        server.me['mia']!['preferences'] as Map;
    // (Version 1 was about the messages alone.)
    preferences()['writing_consent'] = {'given': true, 'version': 1};
    final app = await openApp(
      tester,
      places: mine,
      backend: server,
      on: {'letters'},
    );
    // One that was handed in on this phone waits: the old yes isn't for it.
    await tester.runAsync(
      () => app.data
          .docsFor('mia')!
          .write(
            LetterDesk.openKey,
            OpenLetter(
              tasks: [LetterTask.fromJson(course)!],
              startedAt: DateTime.now(),
              task: 'kurs',
              texts: const {'kurs': written},
              key: 'letter-0001',
              seconds: 900,
            ).toJson(),
          ),
    );
    Iterable<Object> sent() => server.requests.where(
      (r) => r.method == 'POST' && r.url.path == '/v1/me/letters',
    );
    await app.fromMenu('Prüfungsbrief');
    await app.settle();
    expect(find.text(LetterWords.notSent.de), findsOneWidget);
    expect(sent(), isEmpty);
    await tester.tap(find.text(LetterWords.sendAgain.de));
    await app.settle();
    expect(find.text(LetterWords.anAi.de), findsOneWidget);
    expect(sent(), isEmpty);

    // Now they agree to the letters, too: it goes, and nobody asks again.
    server.also['POST /v1/me/letters'] = (_) =>
        LettersBackend.letter('waiting');
    server.also['GET /v1/me/letters/l1'] = (_) =>
        LettersBackend.letter('marked');
    await tester.tap(find.text(ChatWords.agree.de));
    await app.settle();
    expect(sent(), hasLength(1));
    expect(preferences()['writing_consent'], {'given': true, 'version': 2});
    await tester.tap(find.byIcon(Icons.close_rounded).hitTestable().first);
    await app.settle();
    await app.fromMenu('Prüfungsbrief');
    await app.settle();
    await tester.tap(find.text(LetterWords.begin.de));
    await app.settle();
    expect(find.text(LetterWords.anAi.de), findsNothing);
    expect(find.text(LetterWords.choose.de), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded).hitTestable().first);
    await app.settle();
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
