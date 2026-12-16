import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/warmup/level_warm_up.dart';
import 'package:german_tutor_mobile/widgets/warmup/cheat_sheet.dart';
import 'package:german_tutor_mobile/widgets/warmup/warm_up_view.dart';

import 'warm_up_harness.dart';

// How the warm-up looks on the tutor page (2026-12-16): each shape, light
// and dark, with Nico's and with Emma's names. (The tutor's face doesn't
// load in a test: its place is the empty room above.)
void main() {
  Future<void> golden(WidgetTester tester, String name) async {
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/warm_up_$name.png'),
    );
  }

  testWidgets('A0, full and roomy: Nico, light', (tester) async {
    await openTutorPage(tester, level: CefrLevel.a0);
    await tapOrb(tester);
    await frames(tester, 1500);
    await golden(tester, 'a0_nico_light');
  });

  testWidgets('A0, scrolled on: Emma, dark', (tester) async {
    await openTutorPage(
      tester,
      level: CefrLevel.a0,
      tutor: Tutors.emma,
      brightness: Brightness.dark,
    );
    await tapOrb(tester);
    await bringUp(tester, tileOf<RehearsalItem>());
    await frames(tester, 1500);
    await golden(tester, 'a0_emma_dark_probe');
  });

  testWidgets('A1, a tile turned and a first sentence picked: Emma, light', (
    tester,
  ) async {
    await openTutorPage(tester, level: CefrLevel.a1, tutor: Tutors.emma);
    await tapOrb(tester);
    await tester.tap(tileOf<CourageItem>());
    await frames(tester, 700);
    final second = find.text(
      'Hallo Emma! Ich bin Ana. Ich spreche noch langsam.',
    );
    await bringUp(tester, second);
    await tester.tap(second);
    await frames(tester, 1500);
    await golden(tester, 'a1_emma_light_picked');
  });

  testWidgets('A2, the Probe answered: Nico, dark', (tester) async {
    await openTutorPage(
      tester,
      level: CefrLevel.a2,
      brightness: Brightness.dark,
    );
    await tapOrb(tester);
    final right = find.text('Schön! Ich habe Freunde getroffen.');
    await bringUp(tester, right);
    await tester.tap(right);
    await frames(tester, 2000);
    await golden(tester, 'a2_nico_dark_probe');
  });

  testWidgets('B1, compact: Emma, light', (tester) async {
    await openTutorPage(tester, level: CefrLevel.b1, tutor: Tutors.emma);
    await tapOrb(tester);
    await frames(tester, 1500);
    await golden(tester, 'b1_emma_light');
  });

  testWidgets('B2, turned on, all seen: Nico, dark', (tester) async {
    await openTutorPage(
      tester,
      level: CefrLevel.b2,
      brightness: Brightness.dark,
      store: MemoryStore()..values['warmup.mia.on'] = 'on',
    );
    await tapOrb(tester);
    for (var i = 0; i < 3; i++) {
      await tester.ensureVisible(tiles.at(i));
      await frames(tester, 300);
      await tester.tap(tiles.at(i));
      await frames(tester, 600);
    }
    await frames(tester, 2000);
    await golden(tester, 'b2_nico_dark_ready');
  });

  testWidgets('large text, one column: Nico, light', (tester) async {
    await openTutorPage(tester, level: CefrLevel.a1, textScale: 1.6);
    await tapOrb(tester);
    await frames(tester, 1500);
    await golden(tester, 'a1_nico_light_large');
  });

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
      await tester.tap(find.text(WarmUpView.start));
      await frames(tester, 2500);
      page.session.show(
        status: LiveStatus.live,
        tutor: 'Hallo Ana! Schön, dass du da bist. Wie geht es dir heute?',
      );
      await frames(tester, 400);
      await golden(tester, 'call_chip_${tutor.id}_${brightness.name}');
      await tester.tap(find.byType(CheatSheetChip));
      await frames(tester, 900);
      await golden(tester, 'sheet_${tutor.id}_${brightness.name}');
    });
  }
}
