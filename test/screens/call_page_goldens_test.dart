// How a call looks, moment by moment (2026-12-25): the tutor's words and the
// learner's in their two places, the orb alone, the buttons beside it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/call_turn.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';

import 'cheat_sheet_harness.dart';

const _question =
    'Ja, gern! Was machst du denn bei der Arbeit? Erzähl mir ein bisschen von '
    'deinem Tag, zum Beispiel: Wann fängst du an, und mit wem arbeitest du?';
const _answer = 'Ich möchte heute über meine Arbeit sprechen, weil';

void main() {
  /// A call that runs, with its time around the orb.
  Future<FakeSession> call(
    WidgetTester tester, {
    Size size = const Size(440, 956),
    EdgeInsets insets = const EdgeInsets.only(top: 62, bottom: 34),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    final page = await openTutorPage(
      tester,
      tutor: Tutors.emma,
      level: CefrLevel.a1,
      size: size,
      insets: insets,
      textScale: textScale,
      brightness: brightness,
    );
    await tapOrb(tester);
    page.session
      ..limits = const LiveLimits(limitSeconds: 600)
      ..show(status: LiveStatus.live, tutor: 'Hallo Ana!');
    // (The wave the tap sent has gone.)
    await frames(tester, 1600);
    return page.session;
  }

  Future<void> looks(WidgetTester tester, String name) async {
    await frames(tester, 1600);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(AmbientWash).first,
      matchesGoldenFile('goldens/call_$name.png'),
    );
  }

  testWidgets('it connects', (tester) async {
    await openTutorPage(tester, tutor: Tutors.emma);
    await tapOrb(tester);
    await looks(tester, 'connecting_light');
  });

  for (final brightness in Brightness.values) {
    testWidgets('the tutor speaks, then the learner: ${brightness.name}', (
      tester,
    ) async {
      final session = await call(tester, brightness: brightness);
      session
        ..show(student: _answer)
        ..show(tutor: _question);
      await looks(tester, 'tutor_speaks_${brightness.name}');
      session.show(student: 'Ich fange um acht Uhr an.');
      await looks(tester, 'learner_speaks_${brightness.name}');
    });
  }

  testWidgets('the learner says nothing', (tester) async {
    final session = await call(tester);
    session
      ..show(tutor: _question)
      ..show(turn: CallTurn.learner, waits: true);
    await looks(tester, 'learner_waits_light');
  });

  testWidgets('the microphone is off', (tester) async {
    final session = await call(tester, brightness: Brightness.dark);
    session
      ..show(student: _answer)
      ..show(tutor: _question, muted: true);
    await looks(tester, 'muted_dark');
  });

  testWidgets('a word on a card, on a tall phone and on a small one', (
    tester,
  ) async {
    for (final (name, size, insets) in const [
      ('tall', Size(440, 956), EdgeInsets.only(top: 62, bottom: 34)),
      ('small', Size(360, 640), EdgeInsets.only(top: 24)),
    ]) {
      final session = await call(tester, size: size, insets: insets);
      session
        ..show(student: _answer)
        ..show(tutor: 'Schön! Und wer ist die Kollegin auf dem Bild?')
        ..teach(const LiveWord('Kollegin', article: 'die', gloss: 'colleague'));
      await looks(tester, 'word_$name');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
    }
  });

  testWidgets('large text', (tester) async {
    final session = await call(
      tester,
      size: const Size(402, 874),
      textScale: 2,
    );
    session
      ..show(student: _answer)
      ..show(tutor: _question);
    await looks(tester, 'large_text');
  });
}
