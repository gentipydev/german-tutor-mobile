import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/topics/word_drawings.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_placement.dart';
import 'package:german_tutor_mobile/widgets/word_on_table.dart';

import 'cheat_sheet_harness.dart';

const roll = LiveWord('Brötchen', article: 'das', gloss: 'bread roll');
const neighbour = LiveWord('Nachbar', article: 'der', gloss: 'neighbour');
const pay = LiveWord('bezahlen', gloss: 'to pay');

const tutorSays =
    'Genau, das Brötchen! Möchtest du noch etwas dazu, '
    'vielleicht einen Kaffee oder ein Stück Kuchen?';
const learnerSays = 'Ich möchte bitte zwei Brötchen und einen Kaffee.';

/// Words the call teaches, on a card between the tutor and the captions.
void main() {
  final card = find.byType(WordCard);
  Finder onCard(Finder what) => find.descendant(of: card, matching: what);
  final drawing = onCard(find.byType(WordDrawingView));

  testWidgets('a word comes with its drawing, article and meaning, and goes '
      'by itself', (tester) async {
    final page = await inCall(tester);
    expect(card, findsNothing);
    page.session.teach(roll);
    await frames(tester, 500);
    expect(onCard(find.text('Brötchen')), findsOneWidget);
    expect(onCard(find.byType(ArticleChip)), findsOneWidget);
    expect(onCard(find.text('bread roll')), findsOneWidget);
    expect(tester.widget<WordDrawingView>(drawing).drawing, 'roll');
    await frames(tester, 4200);
    expect(card, findsOneWidget);
    await frames(tester, 1000);
    expect(card, findsNothing);
  });

  testWidgets('a word the topics have no drawing of comes without one', (
    tester,
  ) async {
    final page = await inCall(tester);
    page.session.teach(neighbour);
    await frames(tester, 500);
    expect(onCard(find.text('Nachbar')), findsOneWidget);
    expect(drawing, findsNothing);
  });

  testWidgets('one at a time, each once a call; of too many the oldest go', (
    tester,
  ) async {
    final page = await inCall(tester);
    const words = [
      roll,
      LiveWord('eins'),
      LiveWord('zwei'),
      roll,
      LiveWord('drei'),
    ];
    words.forEach(page.session.teach);
    for (final now in ['Brötchen', 'zwei', 'drei']) {
      await frames(tester, 600);
      expect(card, findsOneWidget);
      expect(onCard(find.text(now)), findsOneWidget);
      await frames(tester, 4400);
    }
    await frames(tester, 600);
    page.session.teach(roll);
    await frames(tester, 600);
    expect(card, findsNothing);
    // The next call may teach it again.
    page.session.show(status: LiveStatus.offline);
    await frames(tester, 600);
    await goLive(tester, page);
    page.session.teach(roll);
    await frames(tester, 600);
    expect(card, findsOneWidget);
  });

  testWidgets('the call ends: the card goes with it', (tester) async {
    final page = await inCall(tester);
    page.session.teach(roll);
    await frames(tester, 500);
    page.session.show(status: LiveStatus.offline);
    await frames(tester, 500);
    expect(card, findsNothing);
  });

  testWidgets('with reduce motion the drawing is there at once', (
    tester,
  ) async {
    final page = await inCall(tester, reduceMotion: true);
    page.session.teach(pay);
    await tester.pump();
    await tester.pump();
    expect(tester.widget<WordDrawingView>(drawing).progress.value, 1);
  });

  for (final size in const [
    Size(402, 874),
    Size(360, 800),
    Size(375, 667),
    Size(360, 640),
  ]) {
    for (final scale in const [1.0, 1.3, 2.0]) {
      for (final tutor in Tutors.all) {
        testWidgets('${tutor.name}, ${size.width.round()} × '
            '${size.height.round()}, text × $scale: never over the face, the '
            'captions or the orb', (tester) async {
          final page = await inCall(
            tester,
            size: size,
            textScale: scale,
            tutor: tutor,
          );
          // A call as the backend limits every one: without the stand-in
          // buttons of the lesson engine.
          page.session.limits = const LiveLimits(limitSeconds: 600);
          if (size.height < 700) {
            // A phone with a home button.
            tester.view.padding = const FakeViewPadding(top: 20 * 3);
          }
          page.session.show(tutor: tutorSays, student: learnerSays);
          page.session.teach(roll);
          await frames(tester, 600);
          expect(tester.takeException(), isNull);
          if (scale == 2) {
            // No room that anyone could read it in, with captions this long.
            expect(card, findsNothing);
            page.session.show(tutor: 'Ja!', student: '');
            await frames(tester, 100);
            if (size.height < 700) return;
          }
          final box = tester.getRect(find.byType(TutorCharacter));
          final face = TutorPlacement.faceIn(box.size).shift(box.topLeft);
          final shown = tester.getRect(card);
          expect(shown.overlaps(face), isFalse);
          final others = scale == 2
              ? [find.text('Ja!'), orb]
              : [find.text(tutorSays), find.text(learnerSays), orb];
          for (final other in others) {
            expect(shown.overlaps(tester.getRect(other)), isFalse);
          }
        });
      }
    }
  }
}
