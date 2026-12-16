import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/warmup/level_warm_up.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_card.dart';
import 'package:german_tutor_mobile/widgets/orb_waves.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_placement.dart';
import 'package:german_tutor_mobile/widgets/warmup/cheat_sheet.dart';
import 'package:german_tutor_mobile/widgets/warmup/warm_up_tile.dart';
import 'package:german_tutor_mobile/widgets/warmup/warm_up_view.dart';

import 'warm_up_harness.dart';

// The warm-up before a call, on the tutor page (2026-12-16).
void main() {
  group('when it shows', () {
    testWidgets('a tap on the orb with the mic allowed: the warm-up rises, '
        'and nothing starts', (tester) async {
      final page = await openTutorPage(tester);
      expect(warmUp, findsNothing);
      await tapOrb(tester);
      expect(warmUp, findsOneWidget);
      expect(find.text(WarmUpView.heading), findsOneWidget);
      expect(page.session.starts, 0);
      expect(page.micPages, 0);
      expect(page.mic.reads, 1);
    });

    testWidgets('without the mic: the mic page as before, no warm-up', (
      tester,
    ) async {
      for (final mic in [MicPermission.undetermined, MicPermission.denied]) {
        final page = await openTutorPage(tester, mic: mic);
        await tapOrb(tester);
        expect(warmUp, findsNothing, reason: '$mic');
        expect(page.micPages, 1, reason: '$mic');
        expect(page.session.starts, 0);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a page without a mic page reads the mic itself: allowed, the '
        'warm-up; not allowed, the conversation asks for it as before', (
      tester,
    ) async {
      var page = await openTutorPage(tester, micPage: false);
      await tapOrb(tester);
      expect(warmUp, findsOneWidget);
      expect(page.session.starts, 0);
      await tester.pumpWidget(const SizedBox());

      page = await openTutorPage(
        tester,
        micPage: false,
        mic: MicPermission.undetermined,
      );
      await tapOrb(tester);
      expect(warmUp, findsNothing);
      expect(page.session.starts, 1);
    });

    testWidgets('back from the mic page with the mic allowed: the warm-up, '
        'not the conversation by itself', (tester) async {
      final page = await openTutorPage(tester, startOnOpen: true);
      await frames(tester, 2000);
      expect(warmUp, findsOneWidget);
      expect(page.session.starts, 0);
    });

    testWidgets('a call from Themen starts by itself, without it', (
      tester,
    ) async {
      final page = await openTutorPage(
        tester,
        startOnOpen: true,
        topic: 'homeoffice',
      );
      await frames(tester, 2000);
      expect(warmUp, findsNothing);
      expect(page.session.starts, 1);
      expect(page.session.heldFor.single, isNull);
      // Its Spickzettel all the same, once the call runs.
      page.session.show(status: LiveStatus.live);
      await frames(tester, 300);
      expect(find.byType(CheatSheetChip), findsOneWidget);
    });

    testWidgets('without a warm-up the page is as it always was', (
      tester,
    ) async {
      final page = await openTutorPage(tester, withWarmUp: false);
      await tapOrb(tester);
      expect(warmUp, findsNothing);
      expect(page.session.starts, 1);
      page.session.show(status: LiveStatus.live);
      await frames(tester, 300);
      expect(find.byType(CheatSheetChip), findsNothing);
    });

    testWidgets('the last conversation\'s words clear first; the orb and the '
        'tutor stay where they are', (tester) async {
      final page = await openTutorPage(tester);
      final orbBefore = tester.getRect(orb);
      final faceBefore = tester.getRect(find.byType(TutorCharacter));
      page.session.show(tutor: 'Bis morgen!', student: 'Tschüss!');
      await frames(tester, 300);
      expect(find.text('Bis morgen!'), findsOneWidget);
      await tapOrb(tester);
      expect(find.text('Bis morgen!'), findsNothing);
      expect(warmUp, findsOneWidget);
      expect(tester.getRect(orb), orbBefore);
      expect(tester.getRect(find.byType(TutorCharacter)), faceBefore);
      // The warm-up is in the room under his figure (his artboard, fitted
      // and centred in his box), and its tiles end above the orb.
      const art = TutorCharacter.artboard;
      final scale =
          (faceBefore.width / art.width) < (faceBefore.height / art.height)
          ? faceBefore.width / art.width
          : faceBefore.height / art.height;
      final figureEnd = faceBefore.center.dy + art.height * scale / 2;
      final heading = tester.getRect(find.text(WarmUpView.heading));
      expect(heading.top, greaterThanOrEqualTo(figureEnd));
      final list = tester.getRect(
        find.descendant(
          of: warmUp,
          matching: find.byType(SingleChildScrollView),
        ),
      );
      expect(list.bottom, lessThanOrEqualTo(orbBefore.top));
      expect(list.height, greaterThan(100));
    });
  });

  group('the lines', () {
    testWidgets('the opening line plays, every time it opens', (tester) async {
      final page = await openTutorPage(tester);
      final opening = page.tutor.lines.warmUp.opening;
      await tapOrb(tester);
      expect(page.voice.played, [opening.clip]);
      // Closed and opened again: again.
      await tester.tap(menuButton);
      await frames(tester, 1200);
      expect(warmUp, findsNothing);
      await tapOrb(tester);
      expect(page.voice.played, [opening.clip, opening.clip]);
    });

    testWidgets('the start lines take turns, and the call\'s sound waits for '
        'the line', (tester) async {
      final page = await openTutorPage(tester, level: CefrLevel.a2);
      final go = page.tutor.lines.warmUp.go;
      final said = <String>[];
      for (var call = 0; call < 3; call++) {
        await tapOrb(tester);
        // Let the opening line end, so only the start line sounds.
        await frames(tester, page.tutor.lines.warmUp.opening.end);
        await tester.tap(orb);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        final session = page.session;
        expect(session.starts, call + 1, reason: 'it connects at once');
        final line = go[call % 2];
        expect(page.voice.played.last, line.clip);
        said.add(page.voice.played.last);
        // The call's sound waits for the line: not done while it is said…
        var done = false;
        unawaited(session.heldFor.last!.then((_) => done = true));
        await frames(tester, line.end - 200);
        expect(done, isFalse, reason: 'still saying ${line.text}');
        // …and done as it ends.
        await frames(tester, 400);
        expect(done, isTrue);
        // The call runs and ends; the next tap opens the warm-up again.
        session.show(status: LiveStatus.live);
        await frames(tester, 200);
        session.show(status: LiveStatus.offline);
        await frames(tester, 1000);
      }
      expect(said, [go[0].clip, go[1].clip, go[0].clip]);
    });

    testWidgets('started while he still says the opening line: that one '
        'makes way', (tester) async {
      final page = await openTutorPage(tester);
      final script = page.tutor.lines.warmUp;
      await tester.tap(orb);
      await frames(tester, 600);
      expect(page.voice.playing, [script.opening.clip]);
      await tester.tap(orb);
      await frames(tester, 100);
      expect(page.voice.faded, [script.opening.clip]);
      expect(page.voice.playing, [script.go.first.clip]);
    });

    testWidgets('a start that fails stops the line, and holds nothing', (
      tester,
    ) async {
      final page = await openTutorPage(tester);
      await tapOrb(tester);
      await tester.tap(orb);
      await frames(tester, 100);
      var done = false;
      unawaited(page.session.heldFor.single!.then((_) => done = true));
      page.session
        ..status = LiveStatus.error
        ..problem = LiveProblem.unreachable
        ..show();
      await frames(tester, 100);
      expect(done, isTrue);
      expect(page.voice.playing, isEmpty);
      await frames(tester, 4000);
    });

    testWidgets('his face: encouraging while he says them; for A0–A1 warm '
        'until the learner starts, otherwise his own again', (tester) async {
      var page = await openTutorPage(tester, level: CefrLevel.a0);
      await tapOrb(tester);
      await frames(tester, page.tutor.lines.warmUp.opening.end + 600);
      expect(face(tester).mood, TutorMood.encouraging);
      expect(face(tester).calm, isTrue);
      await tester.pumpWidget(const SizedBox());

      page = await openTutorPage(tester, level: CefrLevel.b1);
      await tester.tap(orb);
      await frames(tester, 500);
      expect(face(tester).mood, TutorMood.encouraging);
      await frames(tester, page.tutor.lines.warmUp.opening.end + 600);
      expect(face(tester).mood, isNot(TutorMood.encouraging));
    });

    testWidgets('Emma says hers', (tester) async {
      final page = await openTutorPage(tester, tutor: Tutors.emma);
      await tapOrb(tester);
      expect(page.voice.played, ['audio/emma/warmup/opening.m4a']);
      await tester.tap(orb);
      await frames(tester, 100);
      expect(page.voice.played.last, 'audio/emma/warmup/go_a.m4a');
    });
  });

  group('starting and closing', () {
    testWidgets('"Los geht\'s": the orb\'s line; it starts the conversation, '
        'the tiles go into the orb, a medium tap at the end', (tester) async {
      final page = await openTutorPage(tester);
      await tapOrb(tester);
      expect(find.text(LiveTutorScreen.letsGo), findsOneWidget);
      expect(tester.getSemantics(orb).label, contains(LiveTutorScreen.letsGo));
      page.haptics.clear();
      await tester.tap(orb);
      await tester.pump();
      expect(page.session.starts, 1);
      // On their way: still there, moving towards the orb; the orb's line
      // has changed over to the call's.
      await frames(tester, 400);
      expect(find.text(LiveTutorScreen.letsGo), findsNothing);
      expect(warmUp, findsOneWidget);
      await frames(tester, 1000);
      expect(warmUp, findsNothing);
      expect(page.haptics.last, 'mediumImpact');
      // The items shown were handed to the hook (which sends nothing yet).
      expect(page.carry.calls, hasLength(1));
    });

    testWidgets('"Direkt starten" does the same', (tester) async {
      final page = await openTutorPage(tester);
      await tapOrb(tester);
      await tester.tap(find.text(WarmUpView.start));
      await tester.pump();
      expect(page.session.starts, 1);
      expect(page.session.heldFor.single, isNotNull);
      await frames(tester, 1500);
      expect(warmUp, findsNothing);
      expect(page.voice.played.last, page.tutor.lines.warmUp.go.first.clip);
    });

    testWidgets('"×" closes it without starting; the menu\'s button is back', (
      tester,
    ) async {
      final page = await openTutorPage(tester);
      final orbBefore = tester.getRect(orb);
      await tapOrb(tester);
      expect(tester.getSemantics(menuButton).label, HubButton.closeLabel);
      await tester.tap(menuButton);
      await frames(tester, 1200);
      expect(warmUp, findsNothing);
      expect(page.session.starts, 0);
      expect(find.text(LiveTutorScreen.letsGo), findsNothing);
      expect(tester.getSemantics(menuButton).label, HubButton.openLabel);
      expect(tester.getRect(orb), orbBefore, reason: 'the orb never moved');
      // The opening line doesn't go on over the page.
      expect(page.voice.playing, isEmpty);
    });

    testWidgets('a swipe down closes it, like "×"', (tester) async {
      final page = await openTutorPage(tester);
      await tapOrb(tester);
      await tester.dragFrom(const Offset(200, 200), const Offset(0, 120));
      await frames(tester, 1200);
      expect(warmUp, findsNothing);
      expect(page.session.starts, 0);
    });

    testWidgets('pulling the tiles down past their top closes it too', (
      tester,
    ) async {
      final page = await openTutorPage(tester);
      await tapOrb(tester);
      await tester.drag(tiles.first, const Offset(0, 140));
      await frames(tester, 1200);
      expect(warmUp, findsNothing);
      expect(page.session.starts, 0);
    });

    testWidgets('back closes it', (tester) async {
      final page = await openTutorPage(tester);
      await tapOrb(tester);
      await tester.binding.handlePopRoute();
      await frames(tester, 1200);
      expect(warmUp, findsNothing);
      expect(page.session.starts, 0);
    });

    testWidgets('the toolbar\'s pages stay out of reach while it shows', (
      tester,
    ) async {
      final page = await openTutorPage(tester);
      await tapOrb(tester);
      // A swipe up doesn't open the menu; its cards aren't there to tap.
      await tester.dragFrom(const Offset(200, 300), const Offset(0, -260));
      await frames(tester, 900);
      expect(warmUp, findsOneWidget);
      for (final card in find.byType(HubCard).evaluate()) {
        expect(
          find.byWidget(card.widget).hitTestable(),
          findsNothing,
          reason: 'a menu card takes taps',
        );
      }
      // And during the call the button is gone, as always.
      await tester.tap(orb);
      await frames(tester, 1500);
      page.session.show(status: LiveStatus.live);
      await frames(tester, 200);
      expect(menuButton, findsNothing);
    });
  });

  group('the setting', () {
    testWidgets('its default by level: on up to B1, off from B2', (
      tester,
    ) async {
      for (final level in CefrLevel.values) {
        final page = await openTutorPage(tester, level: level);
        await tapOrb(tester);
        final on = level.index <= CefrLevel.b1.index;
        expect(warmUp, on ? findsOneWidget : findsNothing, reason: level.code);
        expect(page.session.starts, on ? 0 : 1, reason: level.code);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('off: the orb starts the conversation at once, as before', (
      tester,
    ) async {
      final store = MemoryStore();
      final page = await openTutorPage(tester, store: store);
      await page.prefs.choose(false);
      await tapOrb(tester);
      expect(warmUp, findsNothing);
      expect(page.session.starts, 1);
      expect(page.session.heldFor.single, isNull);
      expect(page.voice.played, isEmpty);
      // And no Spickzettel in that call.
      page.session.show(status: LiveStatus.live);
      await frames(tester, 300);
      expect(find.byType(CheatSheetChip), findsNothing);
    });

    testWidgets('a choice is kept, whatever the level', (tester) async {
      final store = MemoryStore();
      var page = await openTutorPage(tester, level: CefrLevel.b2, store: store);
      await page.prefs.choose(true);
      await tester.pumpWidget(const SizedBox());

      // The next time, at B2 and at C1: still on (German only, compact).
      for (final level in [CefrLevel.b2, CefrLevel.c1]) {
        page = await openTutorPage(tester, level: level, store: store);
        await tapOrb(tester);
        expect(warmUp, findsOneWidget, reason: level.code);
        expect(find.text('Es kommt darauf an.'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }

      // Turned off at A0: off, though A0's default is on.
      page = await openTutorPage(tester, level: CefrLevel.a0, store: store);
      await page.prefs.choose(false);
      await tester.pumpWidget(const SizedBox());
      page = await openTutorPage(tester, level: CefrLevel.a0, store: store);
      await tapOrb(tester);
      expect(warmUp, findsNothing);
      expect(page.session.starts, 1);
    });
  });

  group('what it shows', () {
    testWidgets('A0: full, German and English both visible, nothing to tap', (
      tester,
    ) async {
      await openTutorPage(tester, level: CefrLevel.a0, tutor: Tutors.emma);
      await tapOrb(tester);
      expect(find.text(WarmUpView.headingEn), findsOneWidget);
      final view = tester.widget<WarmUpView>(warmUp);
      expect(view.plan.shape, WarmUpShape.full);
      expect(view.plan.roomy, isTrue);
      expect(
        find.text('Keine Sorge: Fehler gehören dazu. Emma hilft.'),
        findsOneWidget,
      );
      expect(
        find.text("Don't worry: mistakes are part of it. Emma helps."),
        findsOneWidget,
      );
      expect(find.text('Fragen auf Englisch sind okay.'), findsOneWidget);
      await bringUp(tester, tileOf<HowToItem>());
      expect(
        find.text("So geht's  ·  How it works").hitTestable(),
        findsOneWidget,
      );
      // One list that scrolls down.
      final scroll = tester.widget<SingleChildScrollView>(
        find.descendant(
          of: warmUp,
          matching: find.byType(SingleChildScrollView),
        ),
      );
      expect(scroll.scrollDirection, Axis.vertical);
      expect(tiles, findsNWidgets(view.plan.items.length));
    });

    testWidgets('A2: English only on a tile\'s back', (tester) async {
      await openTutorPage(tester, level: CefrLevel.a2);
      await tapOrb(tester);
      expect(find.text(WarmUpView.headingEn), findsNothing);
      final tile = tileOf<LifelinesItem>();
      await bringUp(tester, tile);
      // (A tile's back is there, turned away, until it is tapped.)
      expect(find.text('Once more, please.').hitTestable(), findsNothing);
      expect(find.text('Noch einmal, bitte.').hitTestable(), findsOneWidget);
      await tester.tap(tile);
      await frames(tester, 700);
      expect(find.text('Once more, please.').hitTestable(), findsOneWidget);
    });

    testWidgets('B1: compact, one slim row', (tester) async {
      await openTutorPage(tester, level: CefrLevel.b1);
      await tapOrb(tester);
      final view = tester.widget<WarmUpView>(warmUp);
      expect(view.plan.shape, WarmUpShape.compact);
      // One row that runs sideways, resting just above the orb.
      final sideways = find.descendant(
        of: warmUp,
        matching: find.byWidgetPredicate(
          (w) =>
              w is SingleChildScrollView &&
              w.scrollDirection == Axis.horizontal,
        ),
      );
      expect(sideways, findsOneWidget);
      final rects = [
        for (final e in tiles.evaluate())
          tester.getRect(find.byWidget(e.widget)),
      ];
      for (var i = 1; i < rects.length; i++) {
        expect(rects[i].left, greaterThan(rects[i - 1].right));
        expect(rects[i].top, rects.first.top);
      }
      final orbTop = tester.getRect(orb).top;
      expect(orbTop - tester.getRect(sideways).bottom, inInclusiveRange(0, 24));
      expect(find.text('Ich finde, dass …'), findsOneWidget);
    });

    testWidgets('"So geht\'s" only in the first three calls', (tester) async {
      final store = MemoryStore();
      for (var call = 0; call < 5; call++) {
        final page = await openTutorPage(
          tester,
          level: CefrLevel.a0,
          store: store,
        );
        await tapOrb(tester);
        expect(
          tileOf<HowToItem>(),
          call < 3 ? findsOneWidget : findsNothing,
          reason: 'call ${call + 1}',
        );
        // The call starts, goes live (it counts now) and ends.
        await tester.tap(find.text(WarmUpView.start));
        await frames(tester, 1500);
        page.session.show(status: LiveStatus.live);
        await frames(tester, 100);
        expect(page.prefs.calls, call + 1);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('the Erster Satz has both names', (tester) async {
      await openTutorPage(tester, level: CefrLevel.a0, tutor: Tutors.emma);
      await tapOrb(tester);
      final tile = tileOf<FirstLineItem>();
      await bringUp(tester, tile);
      expect(
        find.text('Hallo Emma! Ich heiße Ana und ich lerne Deutsch.'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());

      await openTutorPage(tester, level: CefrLevel.a0, name: 'Luan');
      await tapOrb(tester);
      expect(
        find.text('Hallo Nico! Ich heiße Luan und ich lerne Deutsch.'),
        findsOneWidget,
      );
    });

    testWidgets('A1: the first sentence is picked from three, and the pick '
        'is kept as the learner\'s', (tester) async {
      final store = MemoryStore();
      var page = await openTutorPage(tester, store: store);
      await tapOrb(tester);
      final second = find.text(
        'Hallo Nico! Ich bin Ana. Ich spreche noch langsam.',
      );
      await bringUp(tester, second);
      await tester.tap(second);
      await frames(tester, 500);
      expect(page.prefs.firstLineAt(CefrLevel.a1), 1);
      final view = tester.widget<WarmUpView>(warmUp);
      expect(view.plan.firstLine!.picked, 1);
      await tester.pumpWidget(const SizedBox());

      // The next warm-up has it picked already.
      page = await openTutorPage(tester, store: store);
      await tapOrb(tester);
      expect(tester.widget<WarmUpView>(warmUp).plan.firstLine!.picked, 1);
    });

    testWidgets('the Probe: one exchange at A0, two at A1', (tester) async {
      await openTutorPage(tester, level: CefrLevel.a0);
      await tapOrb(tester);
      await bringUp(tester, tileOf<RehearsalItem>());
      expect(find.text("Wie geht's?"), findsOneWidget);
      expect(find.text('Gut, danke! Und dir?'), findsOneWidget);
      expect(find.text('Was machst du gern?'), findsNothing);
      await tester.pumpWidget(const SizedBox());

      await openTutorPage(tester, level: CefrLevel.a1);
      await tapOrb(tester);
      await bringUp(tester, tileOf<RehearsalItem>());
      expect(find.text("Wie geht's?"), findsOneWidget);
      expect(find.text('Was machst du gern?'), findsOneWidget);
      expect(find.text('Ich koche gern. Und du?'), findsOneWidget);
    });

    testWidgets('the Probe at A2: the answer is picked from three cards; a '
        'wrong pick shows the right one', (tester) async {
      await openTutorPage(tester, level: CefrLevel.a2);
      await tapOrb(tester);
      await bringUp(tester, tileOf<RehearsalItem>());
      expect(find.text('Wie war dein Wochenende?'), findsOneWidget);
      final wrong = find.text('Ich treffe morgen Freunde.');
      await bringUp(tester, wrong);
      await tester.tap(wrong);
      await frames(tester, 1200);
      // The right one's meaning shows; the tile counts as seen.
      expect(find.text('Nice! I met friends.'), findsOneWidget);
      final tile = tester.widget<WarmUpTile>(tileOf<RehearsalItem>());
      expect(tile.seen, isTrue);
      // A second tap changes nothing.
      await tester.tap(find.text('Ja, ich habe ein Wochenende.'));
      await frames(tester, 300);
      expect(find.text('Nice! I met friends.'), findsOneWidget);
    });

    testWidgets('the Probe at B1: an open question with sentence starters', (
      tester,
    ) async {
      await openTutorPage(tester, level: CefrLevel.b1);
      await tapOrb(tester);
      // In the slim row the tutor's name stands before the question, on its
      // line.
      expect(
        find.textContaining(
          'Nico:  Was hast du am Wochenende gemacht?',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.text('Am Samstag war ich …'), findsOneWidget);
    });

    testWidgets('with "Sie", the Probe and the learner\'s lines are formal', (
      tester,
    ) async {
      await openTutorPage(tester, level: CefrLevel.a0, formal: true);
      await tapOrb(tester);
      await bringUp(tester, tileOf<RehearsalItem>());
      expect(find.text('Wie geht es Ihnen?'), findsOneWidget);
      expect(find.text('Gut, danke! Und Ihnen?'), findsOneWidget);
    });

    testWidgets('"Fragen auf … sind okay" not with "Nur Deutsch"', (
      tester,
    ) async {
      await openTutorPage(
        tester,
        level: CefrLevel.a1,
        amount: ExplanationAmount.germanOnly,
      );
      await tapOrb(tester);
      expect(find.textContaining('Keine Sorge'), findsOneWidget);
      expect(find.textContaining('Fragen auf'), findsNothing);
    });
  });

  group('in the room under the tutor', () {
    /// How far the tiles' list has moved.
    double moved(WidgetTester tester) {
      final list = tester.widget<SingleChildScrollView>(
        find
            .descendant(
              of: warmUp,
              matching: find.byWidgetPredicate(
                (w) =>
                    w is SingleChildScrollView &&
                    w.scrollDirection == Axis.vertical,
              ),
            )
            .first,
      );
      return list.controller!.offset;
    }

    testWidgets('"Direkt starten" stands in the top row, opposite the "×", '
        'with its English for A0–A1 only', (tester) async {
      for (final level in [CefrLevel.a1, CefrLevel.a2]) {
        await openTutorPage(tester, level: level);
        expect(find.text(WarmUpView.start), findsNothing);
        await tapOrb(tester);
        final start = tester.getRect(find.text(WarmUpView.start));
        final close = tester.getRect(menuButton);
        expect(start.right, lessThan(402 / 2), reason: level.code);
        expect(close.left, greaterThan(402 / 2));
        expect(start.center.dy, closeTo(close.center.dy, 12));
        // Above the tutor's room, so it takes none of the tiles'.
        expect(start.bottom, lessThan(tester.getRect(warmUp).top));
        expect(
          find.text(WarmUpView.startEn),
          level == CefrLevel.a1 ? findsOneWidget : findsNothing,
          reason: level.code,
        );
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('full: the heading goes with the tiles as they scroll', (
      tester,
    ) async {
      await openTutorPage(tester, level: CefrLevel.a0);
      await tapOrb(tester);
      final heading = find.text(WarmUpView.heading);
      final before = tester.getRect(heading).top;
      // It starts right under him.
      expect(before - tester.getRect(warmUp).top, lessThan(24));
      await tester.drag(tiles.first, const Offset(0, -80));
      await frames(tester, 300);
      expect(tester.getRect(heading).top, lessThan(before - 40));
    });

    testWidgets('the tiles lean up once, to show there is more, and settle '
        'back', (tester) async {
      await openTutorPage(tester, level: CefrLevel.a0);
      await tester.tap(orb);
      var most = 0.0;
      for (var t = 0; t < 5000; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        if (warmUp.evaluate().isNotEmpty) {
          most = most < moved(tester) ? moved(tester) : most;
        }
      }
      expect(most, closeTo(WarmUpView.nudge, 0.5));
      expect(moved(tester), 0);
      // Once: nothing more after it.
      await frames(tester, 3000);
      expect(moved(tester), 0);
    });

    testWidgets('no lean once the learner has touched them', (tester) async {
      await openTutorPage(tester, level: CefrLevel.a0);
      await tester.tap(orb);
      await frames(tester, 900);
      await tester.tap(tileOf<CourageItem>());
      for (var t = 0; t < 4000; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(moved(tester), 0);
      }
    });

    testWidgets('none with reduce motion, and none where all of it shows', (
      tester,
    ) async {
      await openTutorPage(tester, level: CefrLevel.a0, reduceMotion: true);
      await tester.tap(orb);
      for (var t = 0; t < 4000; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        if (warmUp.evaluate().isNotEmpty) expect(moved(tester), 0);
      }
      await tester.pumpWidget(const SizedBox());
      // One column of a few slim lines (large text at B2): nothing below.
      await openTutorPage(
        tester,
        level: CefrLevel.b2,
        size: const Size(440, 956),
        textScale: 1.31,
        store: _on(),
      );
      await tester.tap(orb);
      for (var t = 0; t < 4000; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        if (warmUp.evaluate().isNotEmpty &&
            tester
                    .widget<SingleChildScrollView>(
                      find
                          .descendant(
                            of: warmUp,
                            matching: find.byType(SingleChildScrollView),
                          )
                          .first,
                    )
                    .controller
                    ?.position
                    .maxScrollExtent ==
                0) {
          expect(moved(tester), 0);
        }
      }
    });

    testWidgets('compact: the heading shows whole above the slim row, the row '
        'clear of the orb, on a small phone too', (tester) async {
      for (final size in [const Size(402, 874), const Size(375, 667)]) {
        for (final level in [CefrLevel.b1, CefrLevel.b2]) {
          await openTutorPage(tester, level: level, size: size, store: _on());
          await tapOrb(tester);
          final reason = '${level.code} $size';
          final room = tester.getRect(warmUp);
          final heading = tester.getRect(find.text(WarmUpView.heading));
          expect(heading.top, greaterThanOrEqualTo(room.top), reason: reason);
          final first = tester.getRect(tiles.first);
          expect(
            first.top,
            greaterThanOrEqualTo(heading.bottom),
            reason: reason,
          );
          // The next tile shows at the edge: there is more to the side.
          final second = tester.getRect(tiles.at(1));
          expect(second.left, lessThan(size.width), reason: reason);
          expect(second.right, greaterThan(size.width), reason: reason);
          if (size.height > 800) {
            // All of the row, above the orb.
            final orbTop = tester.getRect(orb).top;
            for (final e in tiles.evaluate()) {
              expect(
                tester.getRect(find.byWidget(e.widget)).bottom,
                lessThanOrEqualTo(orbTop),
                reason: reason,
              );
            }
          }
          expect(tester.takeException(), isNull, reason: reason);
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  });

  group('touching it', () {
    testWidgets('a tap turns a tile to its back, with a light tap; another '
        'turns it back; it keeps a quiet "seen" edge', (tester) async {
      final page = await openTutorPage(tester, level: CefrLevel.a0);
      await tapOrb(tester);
      final tile = tileOf<CourageItem>();
      expect(tester.widget<WarmUpTile>(tile).seen, isFalse);
      page.haptics.clear();
      await tester.tap(tile);
      await frames(tester, 700);
      expect(page.haptics, ['lightImpact']);
      expect(
        find.text('Jeder fängt mal klein an.').hitTestable(),
        findsOneWidget,
      );
      expect(tester.widget<WarmUpTile>(tile).seen, isTrue);
      await tester.tap(tile);
      await frames(tester, 700);
      expect(
        find
            .text('Keine Sorge: Fehler gehören dazu. Nico hilft.')
            .hitTestable(),
        findsOneWidget,
      );
      expect(tester.widget<WarmUpTile>(tile).seen, isTrue);
    });

    testWidgets('the tutor looks at a tile that is tapped', (tester) async {
      final page = await openTutorPage(tester, level: CefrLevel.a0);
      await tapOrb(tester);
      final look = face(tester).look!;
      expect(look.aimed, isFalse);
      await tester.tap(tileOf<CourageItem>());
      await tester.pump();
      expect(look.aimed, isTrue);
      expect(page.session.starts, 0);
    });

    testWidgets('all seen: one ring of light, a nod, and the orb a little '
        'brighter', (tester) async {
      await openTutorPage(tester, level: CefrLevel.b2, store: _on());
      await tapOrb(tester);
      final gestures = <TutorGesture>[];
      final sub = face(tester).gestures!.listen(gestures.add);
      addTearDown(sub.cancel);
      expect(tester.widget<TutorOrb>(orb).glow, OrbLight.besideWords);
      final count = tiles.evaluate().length;
      expect(count, 3);
      for (var i = 0; i < count; i++) {
        final tile = tiles.at(i);
        await tester.ensureVisible(tile);
        await frames(tester, 400);
        expect(tester.widget<TutorOrb>(orb).glow, OrbLight.besideWords);
        await tester.tap(tile);
        await frames(tester, 300);
      }
      expect(tester.widget<TutorOrb>(orb).glow, OrbLight.ready);
      expect(gestures.where((g) => g == TutorGesture.nod), hasLength(1));
      expect(tester.state<WarmUpViewState>(warmUp).allSeen, isTrue);
      await frames(tester, 1500);
    });
  });

  group('the Spickzettel', () {
    Future<WarmPage> inCall(
      WidgetTester tester, {
      CefrLevel level = CefrLevel.a1,
      MemoryStore? store,
    }) async {
      final page = await openTutorPage(tester, level: level, store: store);
      await tapOrb(tester);
      await tester.tap(find.text(WarmUpView.start));
      await frames(tester, 2500);
      page.session.show(status: LiveStatus.live, tutor: 'Hallo Ana!');
      await frames(tester, 300);
      return page;
    }

    testWidgets('a chip under the orb while a call runs, up to B1', (
      tester,
    ) async {
      for (final level in [
        CefrLevel.a0,
        CefrLevel.a1,
        CefrLevel.a2,
        CefrLevel.b1,
      ]) {
        final page = await inCall(tester, level: level);
        expect(find.byType(CheatSheetChip), findsOneWidget, reason: level.code);
        final chip = tester.getRect(find.byType(CheatSheetChip));
        expect(chip.top, greaterThan(tester.getRect(orb).bottom));
        // Gone with the call.
        page.session.show(status: LiveStatus.offline);
        await frames(tester, 300);
        expect(find.byType(CheatSheetChip), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('not from B2, even with the warm-up on', (tester) async {
      await inCall(tester, level: CefrLevel.b2, store: _on());
      expect(find.byType(CheatSheetChip), findsNothing);
    });

    testWidgets('it opens over the lower half, under his face, the first '
        'sentence first, then the Rettungssätze; it never touches the call', (
      tester,
    ) async {
      final page = await inCall(tester);
      final asked = [...page.session.asked];
      await tester.tap(find.byType(CheatSheetChip));
      await frames(tester, 700);
      expect(find.byType(CheatSheet), findsOneWidget);
      final sheet = tester.widget<CheatSheet>(find.byType(CheatSheet));
      expect(sheet.plan.cheatSheet.first, isA<FirstLineItem>());
      expect(sheet.plan.cheatSheet[1], isA<LifelinesItem>());
      final sheetTiles = find.descendant(
        of: find.byType(CheatSheet),
        matching: tiles,
      );
      final first = tester.widget<WarmUpTile>(sheetTiles.first).item;
      // The learner's own sentence, ready to read: no choice here.
      expect(first, isA<FirstLineItem>());
      expect((first as FirstLineItem).choosing, isFalse);
      // Half the page at most, and never over his face.
      final page_ = tester.view.physicalSize / tester.view.devicePixelRatio;
      final top = tester
          .getRect(
            find.descendant(
              of: find.byType(CheatSheet),
              matching: find.text(CheatSheetChip.label),
            ),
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
        find.descendant(
          of: find.byType(CheatSheet),
          matching: find.text(CheatSheetChip.label),
        ),
        const Offset(0, 300),
      );
      await frames(tester, 700);
      expect(find.byType(CheatSheet), findsNothing);
      expect(page.session.asked, asked);
    });

    testWidgets('a tap above it, its "×" and back close it too', (
      tester,
    ) async {
      final page = await inCall(tester);
      final asked = [...page.session.asked];
      Future<void> open() async {
        await tester.tap(find.byType(CheatSheetChip));
        await frames(tester, 700);
        expect(find.byType(CheatSheet), findsOneWidget);
      }

      await open();
      await tester.tapAt(const Offset(200, 300));
      await frames(tester, 700);
      expect(find.byType(CheatSheet), findsNothing);

      await open();
      await tester.tap(find.byTooltip('Schließen'));
      await frames(tester, 700);
      expect(find.byType(CheatSheet), findsNothing);

      await open();
      await tester.binding.handlePopRoute();
      await frames(tester, 700);
      expect(find.byType(CheatSheet), findsNothing);
      expect(page.session.asked, asked);
    });

    testWidgets('the call\'s own buttons stay within reach under it', (
      tester,
    ) async {
      final page = await inCall(tester);
      await tester.tap(find.byType(CheatSheetChip));
      await frames(tester, 700);
      await tester.tap(find.byTooltip('Mute microphone'));
      await frames(tester, 100);
      expect(page.session.asked.last, 'mute true');
      expect(find.byType(CheatSheet), findsOneWidget);
    });

    testWidgets('it shows the first sentence the learner picked', (
      tester,
    ) async {
      final page = await openTutorPage(tester);
      await tapOrb(tester);
      final third = find.text(
        'Hallo Nico! Ich bin Ana. Heute möchte ich viel sprechen.',
      );
      await bringUp(tester, third);
      await tester.tap(third);
      await frames(tester, 300);
      await tester.tap(find.text(WarmUpView.start));
      await frames(tester, 2500);
      page.session.show(status: LiveStatus.live);
      await frames(tester, 300);
      await tester.tap(find.byType(CheatSheetChip));
      await frames(tester, 700);
      final sheet = tester.widget<CheatSheet>(find.byType(CheatSheet));
      expect(sheet.plan.firstLine!.picked, 2);
    });
  });

  group('reduce motion', () {
    testWidgets('no rising: everything is there at once', (tester) async {
      await openTutorPage(tester, level: CefrLevel.a0, reduceMotion: true);
      await tester.tap(orb);
      // A few frames for the tap to be read, none for anything to move.
      for (var i = 0; i < 6; i++) {
        await tester.pump();
      }
      expect(warmUp, findsOneWidget);
      expect(find.text(LiveTutorScreen.letsGo), findsOneWidget);
      final heading = tester.getRect(find.text(WarmUpView.heading));
      final first = tester.getRect(tiles.first);
      for (final fade in tester.widgetList<FadeTransition>(
        find.descendant(of: warmUp, matching: find.byType(FadeTransition)),
      )) {
        expect(fade.opacity.value, 1);
      }
      await frames(tester, 1000);
      expect(tester.getRect(find.text(WarmUpView.heading)), heading);
      expect(tester.getRect(tiles.first), first);
    });

    testWidgets('a tile changes at once; starting, nothing travels', (
      tester,
    ) async {
      final page = await openTutorPage(
        tester,
        level: CefrLevel.a0,
        reduceMotion: true,
      );
      await tapOrb(tester);
      await tester.tap(tileOf<CourageItem>());
      await tester.pump();
      expect(
        find.text('Jeder fängt mal klein an.').hitTestable(),
        findsOneWidget,
      );
      await tester.tap(orb);
      await tester.pump();
      await tester.pump();
      expect(warmUp, findsNothing);
      expect(page.session.starts, 1);
      expect(page.haptics.last, 'mediumImpact');
    });
  });

  group('large text', () {
    testWidgets('one column that scrolls, at every level', (tester) async {
      for (final level in [CefrLevel.a0, CefrLevel.a1, CefrLevel.b1]) {
        await openTutorPage(tester, level: level, textScale: 1.6);
        await tapOrb(tester);
        expect(tester.takeException(), isNull, reason: level.code);
        final scroll = tester.widget<SingleChildScrollView>(
          find.descendant(
            of: warmUp,
            matching: find.byType(SingleChildScrollView),
          ),
        );
        expect(scroll.scrollDirection, Axis.vertical, reason: level.code);
        // Each tile as wide as the column allows: none beside another.
        final rects = [
          for (final e in tiles.evaluate())
            tester.getRect(find.byWidget(e.widget)),
        ];
        for (var i = 1; i < rects.length; i++) {
          expect(
            rects[i].top,
            greaterThanOrEqualTo(rects[i - 1].bottom),
            reason: '${level.code}: tile $i under tile ${i - 1}',
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('on a small phone too, nothing overflows', (tester) async {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final level in [CefrLevel.a0, CefrLevel.b1]) {
          await openTutorPage(
            tester,
            level: level,
            size: const Size(375, 667),
            textScale: scale,
          );
          await tapOrb(tester);
          expect(
            tester.takeException(),
            isNull,
            reason: '${level.code} ×$scale',
          );
          expect(warmUp, findsOneWidget);
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  });

  group('dark, and both tutors', () {
    testWidgets('it opens, turns, starts and shows the Spickzettel in the '
        'dark theme and with Emma', (tester) async {
      for (final tutor in Tutors.all) {
        for (final brightness in Brightness.values) {
          final page = await openTutorPage(
            tester,
            level: CefrLevel.a1,
            tutor: tutor,
            brightness: brightness,
          );
          await tapOrb(tester);
          expect(warmUp, findsOneWidget);
          expect(
            find.text('Keine Sorge: Fehler gehören dazu. ${tutor.name} hilft.'),
            findsOneWidget,
          );
          await tester.tap(tileOf<CourageItem>());
          await frames(tester, 700);
          await tester.tap(orb);
          await frames(tester, 2500);
          expect(page.session.starts, 1);
          page.session.show(status: LiveStatus.live);
          await frames(tester, 300);
          await tester.tap(find.byType(CheatSheetChip));
          await frames(tester, 700);
          expect(find.byType(CheatSheet), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  });
}

/// A store in which the learner has turned the warm-up on.
MemoryStore _on() => MemoryStore()..values['warmup.mia.on'] = 'on';
