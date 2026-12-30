import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/cheatsheet/level_cheat_sheet.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/call_button.dart';
import 'package:german_tutor_mobile/widgets/cheatsheet/cheat_sheet.dart';
import 'package:german_tutor_mobile/widgets/cheatsheet/cheat_sheet_tile.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_placement.dart';

import 'cheat_sheet_harness.dart';

// The tutor page's start of a call, and the Spickzettel in it.
//
// Until 2026-12-17 this file tested the warm-up before a call (a page of
// tiles under the tutor, his opening and start lines, "Los geht's", "Direkt
// starten", its setting). The warm-up went, and its tests with it: when it
// rose and how it closed, its lines, what it showed by level, its room
// under the tutor, its tiles' turning and their "seen", its large text and
// reduce motion. What stays is tested here: a tap on the orb starts the
// conversation as it did before the warm-up existed, and the Spickzettel is
// in the call, on its own.
void main() {
  group('a tap on the orb starts the conversation, with no page between', () {
    testWidgets('with the mic allowed: it starts at once', (tester) async {
      for (final level in CefrLevel.values) {
        final page = await openTutorPage(tester, level: level);
        expect(page.session.starts, 0);
        await tapOrb(tester);
        expect(page.session.starts, 1, reason: level.code);
        expect(page.session.topics.single, isNull);
        expect(page.micPages, 0);
        expect(page.mic.reads, 1);
        // Nothing of the warm-up's page.
        expect(find.text('Kurz aufwärmen'), findsNothing);
        expect(find.text('Direkt starten'), findsNothing);
        expect(find.text("Los geht's"), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('without the mic: the mic page as before, nothing starts', (
      tester,
    ) async {
      for (final mic in [MicPermission.undetermined, MicPermission.denied]) {
        final page = await openTutorPage(tester, mic: mic);
        await tapOrb(tester);
        expect(page.micPages, 1, reason: '$mic');
        expect(page.session.starts, 0);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a page without a mic page starts the conversation, which '
        'asks for the mic itself', (tester) async {
      for (final mic in [MicPermission.granted, MicPermission.undetermined]) {
        final page = await openTutorPage(tester, micPage: false, mic: mic);
        await tapOrb(tester);
        expect(page.session.starts, 1, reason: '$mic');
        // (It never read the mic: the session does.)
        expect(page.mic.reads, 0);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('back from the mic page with the mic allowed: the '
        'conversation starts by itself', (tester) async {
      final page = await openTutorPage(tester, startOnOpen: true);
      await frames(tester, 2000);
      expect(page.session.starts, 1);
      expect(page.session.topics.single, isNull);
    });

    testWidgets('a call from Themen starts by itself, about its topic, with '
        'its Spickzettel', (tester) async {
      final page = await openTutorPage(
        tester,
        startOnOpen: true,
        topic: 'homeoffice',
      );
      await frames(tester, 2000);
      expect(page.session.starts, 1);
      expect(page.session.topics.single, 'homeoffice');
      await goLive(tester, page);
      expect(chip, findsOneWidget);
    });

    testWidgets('the tutor and the orb stay where they are; the last '
        'conversation\'s words make way for the new one\'s', (tester) async {
      final page = await openTutorPage(tester);
      final orbBefore = tester.getRect(orb);
      final faceBefore = tester.getRect(find.byType(TutorCharacter));
      page.session.show(tutor: 'Bis morgen!', student: 'Tschüss!');
      await frames(tester, 300);
      expect(find.text('Bis morgen!'), findsOneWidget);
      await tapOrb(tester);
      expect(page.session.starts, 1);
      expect(tester.getRect(orb), orbBefore);
      expect(tester.getRect(find.byType(TutorCharacter)), faceBefore);
    });
  });

  group('whether there is a Spickzettel', () {
    testWidgets('a button beside the orb while a call runs, by default up to '
        'B1', (tester) async {
      for (final level in CefrLevel.values) {
        final page = await inCall(tester, level: level);
        final on = level.index <= CefrLevel.b1.index;
        expect(chip, on ? findsOneWidget : findsNothing, reason: level.code);
        if (on) {
          expect(
            tester.getRect(chip).right,
            lessThan(tester.getRect(orb).left),
          );
        }
        // Gone with the call.
        page.session.show(status: LiveStatus.offline);
        await tester.pump();
        expect(chip.hitTestable(), findsNothing);
        await frames(tester, 400);
        expect(chip, findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('not before the call runs, and not without one', (
      tester,
    ) async {
      final page = await openTutorPage(tester);
      expect(chip, findsNothing);
      await tapOrb(tester);
      // Connecting.
      expect(page.session.status, LiveStatus.connecting);
      expect(chip, findsNothing);
      await goLive(tester, page);
      expect(chip, findsOneWidget);
    });

    testWidgets('"Aus": none, at any level; what the warm-up\'s setting kept '
        'holds', (tester) async {
      // Until 2026-12-17 the Spickzettel showed only while the warm-up was
      // on; a learner who had switched that off has `warmup.<id>.on = off`
      // on the device, and keeps the Spickzettel off.
      for (final level in [CefrLevel.a0, CefrLevel.a2, CefrLevel.b1]) {
        await inCall(tester, level: level, store: _chose('off'));
        expect(chip, findsNothing, reason: level.code);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('"An": from B2 too (its own setting now: until 2026-12-17 '
        'it stopped at B1 whatever was chosen)', (tester) async {
      for (final level in [CefrLevel.b2, CefrLevel.c1]) {
        await inCall(tester, level: level, store: _chose('on'));
        expect(chip, findsOneWidget, reason: level.code);
        await openSheet(tester);
        expect(tiles, findsNWidgets(3));
        expect(find.text('Es kommt darauf an.'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a page without its setup has none, and is as it always '
        'was', (tester) async {
      final page = await openTutorPage(tester, withCheatSheet: false);
      await tapOrb(tester);
      expect(page.session.starts, 1);
      await goLive(tester, page);
      expect(chip, findsNothing);
    });

    testWidgets('a choice made between two calls holds for the next one', (
      tester,
    ) async {
      final page = await inCall(tester);
      expect(chip, findsOneWidget);
      page.session.show(status: LiveStatus.offline);
      await frames(tester, 300);
      await page.prefs.choose(false);
      await tapOrb(tester);
      await goLive(tester, page);
      expect(chip, findsNothing);
      page.session.show(status: LiveStatus.offline);
      await frames(tester, 300);
      await page.prefs.choose(null);
      await tapOrb(tester);
      await goLive(tester, page);
      expect(chip, findsOneWidget);
    });
  });

  group('the Spickzettel', () {
    testWidgets('it opens over the lower half, under the tutor\'s face, the '
        'first sentence first, then the Rettungssätze; it never touches the '
        'call', (tester) async {
      final page = await inCall(tester);
      final asked = [...page.session.asked];
      await openSheet(tester);
      expect(sheet, findsOneWidget);
      final plan = tester.widget<CheatSheet>(sheet).plan;
      expect(plan.sheet.first, isA<FirstLineItem>());
      expect(plan.sheet[1], isA<LifelinesItem>());
      final sheetTiles = find.descendant(of: sheet, matching: tiles);
      final first = tester.widget<CheatSheetTile>(sheetTiles.first).item;
      // The learner's own sentence, ready to read.
      expect(first, isA<FirstLineItem>());
      expect(
        find.text('Hallo Nico! Ich heiße Ana und ich lerne Deutsch.'),
        findsOneWidget,
      );
      // Half the page at most, and never over the face.
      final page_ = tester.view.physicalSize / tester.view.devicePixelRatio;
      final top = tester
          .getRect(
            find.descendant(of: sheet, matching: find.text(CheatSheet.label)),
          )
          .top;
      expect(top, greaterThanOrEqualTo(page_.height / 2));
      final faceBox = tester.getRect(find.byType(TutorCharacter));
      final chin = faceBox.top + TutorPlacement.faceIn(faceBox.size).bottom;
      expect(top, greaterThanOrEqualTo(chin));
      // The tutor keeps talking: nothing was asked of the call.
      expect(page.session.asked, asked);
      expect(page.session.status, LiveStatus.live);
      // A swipe down closes it; still nothing asked.
      await tester.drag(
        find.descendant(of: sheet, matching: find.text(CheatSheet.label)),
        const Offset(0, 300),
      );
      await frames(tester, 700);
      expect(sheet, findsNothing);
      expect(page.session.asked, asked);
    });

    testWidgets('a tap above it, its "×" and back close it too', (
      tester,
    ) async {
      final page = await inCall(tester);
      final asked = [...page.session.asked];
      Future<void> open() async {
        await openSheet(tester);
        expect(sheet, findsOneWidget);
      }

      await open();
      await tester.tapAt(const Offset(200, 300));
      await frames(tester, 700);
      expect(sheet, findsNothing);

      await open();
      await tester.tap(find.byTooltip('Schließen'));
      await frames(tester, 700);
      expect(sheet, findsNothing);

      await open();
      await tester.binding.handlePopRoute();
      await frames(tester, 700);
      expect(sheet, findsNothing);
      expect(page.session.asked, asked);
    });

    testWidgets('the microphone\'s switch stays within reach over it', (
      tester,
    ) async {
      final page = await inCall(tester);
      await openSheet(tester);
      await tester.tap(find.byType(MicSwitch));
      await frames(tester, 100);
      expect(page.session.asked.last, 'mute true');
      expect(sheet, findsOneWidget);
    });

    testWidgets('it closes with the call', (tester) async {
      final page = await inCall(tester);
      await openSheet(tester);
      expect(sheet, findsOneWidget);
      page.session.show(status: LiveStatus.offline);
      await frames(tester, 400);
      expect(sheet, findsNothing);
      expect(chip, findsNothing);
      // The next call's is closed to begin with.
      await tapOrb(tester);
      await goLive(tester, page);
      expect(chip, findsOneWidget);
      expect(sheet, findsNothing);
    });

    testWidgets('what it holds, by level: the first sentence and the '
        'Rettungssätze, then the level\'s own; nothing of the warm-up\'s '
        'page', (tester) async {
      const held = {
        CefrLevel.a0: [FirstLineItem, LifelinesItem, WordItem, WordItem],
        CefrLevel.a1: [FirstLineItem, LifelinesItem, WordItem, PhraseItem],
        CefrLevel.a2: [FirstLineItem, LifelinesItem, PhraseItem, PatternItem],
        CefrLevel.b1: [LifelinesItem, StartersItem, PatternItem],
      };
      for (final MapEntry(key: level, value: kinds) in held.entries) {
        await inCall(tester, level: level);
        await openSheet(tester);
        final plan = tester.widget<CheatSheet>(sheet).plan;
        expect(
          [for (final item in plan.sheet) item.runtimeType],
          kinds,
          reason: level.code,
        );
        for (final gone in ["So geht's", 'Probe', 'Keine Sorge']) {
          expect(find.textContaining(gone), findsNothing, reason: level.code);
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('A0: German and English both visible; A2: English on a '
        'tile\'s back', (tester) async {
      await inCall(tester, level: CefrLevel.a0);
      await openSheet(tester);
      expect(find.text('Langsamer, bitte.'), findsOneWidget);
      expect(find.text('Slower, please.'), findsOneWidget);
      expect(find.text(CheatSheet.labelEn), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      await inCall(tester, level: CefrLevel.a2);
      await openSheet(tester);
      expect(find.text('Noch einmal, bitte.'), findsOneWidget);
      expect(find.text(CheatSheet.labelEn), findsNothing);
      // Its meaning is on the back, which doesn't show until it's turned.
      expect(find.text('Once more, please.').hitTestable(), findsNothing);
      await tester.tap(tileOf<LifelinesItem>());
      await frames(tester, 700);
      expect(find.text('Once more, please.').hitTestable(), findsOneWidget);
    });

    testWidgets('a tap turns a tile to its back, with a light tap; another '
        'turns it back', (tester) async {
      final page = await inCall(tester, level: CefrLevel.a1);
      await openSheet(tester);
      page.haptics.clear();
      const back = 'Einfach laut vorlesen.';
      expect(find.text(back).hitTestable(), findsNothing);
      await tester.tap(tileOf<FirstLineItem>());
      await frames(tester, 700);
      expect(find.text(back).hitTestable(), findsOneWidget);
      expect(page.haptics, ['lightImpact']);
      await tester.tap(tileOf<FirstLineItem>());
      await frames(tester, 700);
      expect(find.text(back).hitTestable(), findsNothing);
    });

    testWidgets('it shows the first sentence the learner picked while the '
        'warm-up let them', (tester) async {
      // The warm-up's page offered three first sentences at A1 and kept the
      // pick on the device (`warmup.<id>.first.A1`): it is still theirs.
      await inCall(
        tester,
        store: MemoryStore()..values['warmup.mia.first.A1'] = '2',
      );
      await openSheet(tester);
      expect(
        find.text('Hallo Nico! Ich bin Ana. Heute möchte ich viel sprechen.'),
        findsOneWidget,
      );
      expect(
        find.text('Hallo Nico! Ich heiße Ana und ich lerne Deutsch.'),
        findsNothing,
      );
    });

    testWidgets('with "Sie", the learner\'s own lines are formal', (
      tester,
    ) async {
      final page = await openTutorPage(
        tester,
        level: CefrLevel.a2,
        formal: true,
        store: MemoryStore()..values['warmup.mia.first.A2'] = '2',
      );
      await tapOrb(tester);
      await goLive(tester, page);
      await openSheet(tester);
      expect(
        find.text(
          'Hallo Nico! Ich bin Ana. Bitte korrigieren Sie meine Fehler.',
        ),
        findsOneWidget,
      );
    });
  });

  group('what a call puts first (the seam for a Sprechzeit\'s phrases and '
      'a learner\'s own words)', () {
    const phrases = [
      PhraseItem(
        phrase: Said('Ich hätte gern …', "I'd like …"),
        example: Said('Ich hätte gern zwei Brötchen.', "I'd like two rolls."),
      ),
      PhraseItem(
        phrase: Said('Was kostet das?', 'How much is that?'),
        example: Said('Was kostet das Brot?', 'How much is the bread?'),
      ),
    ];

    testWidgets('the source is asked as each call starts, with the topic '
        'the call is about', (tester) async {
      final source = TopicFirstSource(phrases);
      final page = await openTutorPage(
        tester,
        startOnOpen: true,
        topic: 'baecker',
        source: source,
      );
      await frames(tester, 2000);
      expect(source.asked, [(CefrLevel.a1, 'baecker')]);
      await goLive(tester, page);
      await openSheet(tester);
      final plan = tester.widget<CheatSheet>(sheet).plan;
      expect(plan.sheet.take(2), phrases);
      expect(plan.sheet[2], isA<FirstLineItem>());
      expect(plan.sheet[3], isA<LifelinesItem>());
      final shown = find.descendant(of: sheet, matching: tiles);
      expect(tester.widget<CheatSheetTile>(shown.first).item, phrases.first);
      expect(find.text('Ich hätte gern …'), findsOneWidget);
      // The next call is a free one: asked again, the level's own alone.
      page.session.show(status: LiveStatus.offline);
      await frames(tester, 300);
      await tapOrb(tester);
      expect(source.asked.last, (CefrLevel.a1, null));
      await goLive(tester, page);
      await openSheet(tester);
      expect(
        tester.widget<CheatSheet>(sheet).plan.sheet.first,
        isA<FirstLineItem>(),
      );
      expect(find.text('Ich hätte gern …'), findsNothing);
    });

    testWidgets('a source that fails leaves the call as it is, without a '
        'Spickzettel', (tester) async {
      final page = await inCall(tester, source: _Broken());
      expect(page.session.starts, 1);
      expect(chip, findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('reduce motion, large text, dark, both tutors', () {
    testWidgets('with reduce motion it is there, and gone, at once', (
      tester,
    ) async {
      await inCall(tester, reduceMotion: true);
      await tester.tap(chip);
      await tester.pump();
      await tester.pump();
      expect(sheet, findsOneWidget);
      final page_ = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(
        tester.getRect(find.byTooltip('Schließen')).top,
        greaterThanOrEqualTo(page_.height / 2),
      );
      await tester.tap(tileOf<FirstLineItem>());
      await tester.pump();
      expect(find.text('Einfach laut vorlesen.').hitTestable(), findsOneWidget);
      await tester.tap(find.byTooltip('Schließen'));
      await tester.pump();
      await tester.pump();
      expect(sheet, findsNothing);
    });

    testWidgets('large text, on a small phone too: it scrolls, nothing '
        'overflows', (tester) async {
      for (final level in [CefrLevel.a0, CefrLevel.a1, CefrLevel.b1]) {
        await inCall(
          tester,
          level: level,
          textScale: 1.6,
          size: const Size(360, 640),
        );
        await openSheet(tester);
        expect(sheet, findsOneWidget, reason: level.code);
        await tester.drag(
          find.descendant(of: sheet, matching: find.byType(ListView)),
          const Offset(0, -200),
        );
        await frames(tester, 300);
        expect(tester.takeException(), isNull, reason: level.code);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('it opens, turns and closes in the dark theme and with '
        'Emma', (tester) async {
      for (final tutor in Tutors.all) {
        for (final brightness in Brightness.values) {
          final page = await inCall(
            tester,
            tutor: tutor,
            brightness: brightness,
          );
          expect(page.session.starts, 1);
          await openSheet(tester);
          expect(sheet, findsOneWidget);
          expect(
            find.text(
              'Hallo ${tutor.name}! Ich heiße Ana und ich lerne Deutsch.',
            ),
            findsOneWidget,
          );
          await tester.tap(tileOf<LifelinesItem>());
          await frames(tester, 700);
          expect(
            find.text('Jederzeit erlaubt. ${tutor.name} hilft gern.'),
            findsOneWidget,
          );
          await tester.tap(find.byTooltip('Schließen'));
          await frames(tester, 700);
          expect(sheet, findsNothing);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  });
}

/// A store in which the learner chose "An" or "Aus" (the warm-up's key,
/// which the Spickzettel's setting reads and writes).
MemoryStore _chose(String value) =>
    MemoryStore()..values['warmup.mia.on'] = value;

/// A source that can't say what the sheet holds.
class _Broken implements CheatSheetSource {
  @override
  bool onByDefault(CheatSheetLearner learner) => true;

  @override
  Future<CheatSheetPlan> sheetFor(CheatSheetLearner learner, {String? topic}) =>
      Future.error(StateError('no sheet'));
}
