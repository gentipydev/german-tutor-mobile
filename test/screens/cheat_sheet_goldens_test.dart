import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/cheatsheet/cheat_sheet_items.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';

import 'cheat_sheet_harness.dart';

// How the Spickzettel looks in a call: its chip under the orb, and the
// sheet over the lower half, light and dark, with Nico's and with Emma's
// names. (The tutor's face doesn't load in a test: its place is the empty
// room above.)
//
// Until 2026-12-17 these were two of the warm-up's goldens; the page of
// tiles before a call went, and its seven goldens (each shape by level)
// with it. The chip's are the same pictures as before, bit for bit; the
// sheet's changed with what it holds (no Mut, So geht's or Probe).
void main() {
  Future<void> golden(WidgetTester tester, String name) async {
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/cheat_sheet_$name.png'),
    );
  }

  for (final (tutor, brightness) in [
    (Tutors.nico, Brightness.light),
    (Tutors.emma, Brightness.dark),
  ]) {
    testWidgets('the Spickzettel in a call: ${tutor.name}, '
        '${brightness.name}', (tester) async {
      final page = await openTutorPage(
        tester,
        level: CefrLevel.a1,
        tutor: tutor,
        brightness: brightness,
      );
      await tapOrb(tester);
      await frames(tester, 2500);
      page.session.show(
        status: LiveStatus.live,
        tutor: 'Hallo Ana! Schön, dass du da bist. Wie geht es dir heute?',
      );
      await frames(tester, 400);
      await golden(tester, 'call_chip_${tutor.id}_${brightness.name}');
      await openSheet(tester);
      await frames(tester, 200);
      await golden(tester, 'sheet_${tutor.id}_${brightness.name}');
    });
  }

  testWidgets('B1, the words to gain time, a tile turned: Emma, light', (
    tester,
  ) async {
    await inCall(tester, level: CefrLevel.b1, tutor: Tutors.emma);
    await openSheet(tester);
    await tester.tap(tileOf<StartersItem>());
    await frames(tester, 900);
    await golden(tester, 'sheet_b1_emma_light_turned');
  });

  testWidgets('A0, large text: Nico, dark', (tester) async {
    await inCall(
      tester,
      level: CefrLevel.a0,
      brightness: Brightness.dark,
      textScale: 1.6,
    );
    await openSheet(tester);
    await frames(tester, 200);
    await golden(tester, 'sheet_a0_nico_dark_large');
  });
}
