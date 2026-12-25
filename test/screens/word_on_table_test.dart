import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/call_turn.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/rolling_words.dart';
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

/// Words the call teaches, on a card in the learner's place under the tutor's
/// words.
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
    await tapOrb(tester);
    await goLive(tester, page);
    page.session.teach(roll);
    await frames(tester, 600);
    expect(card, findsOneWidget);
  });

  testWidgets('it lies where the learner\'s words stand, and gives way to '
      'them; one that nobody can have read yet comes back', (tester) async {
    final page = await inCall(tester);
    final session = page.session;
    final theirs = find.text('Zwei, bitte.');
    session.show(student: 'Zwei, bitte.');
    session.show(tutor: 'Zwei Brötchen, gern!');
    await frames(tester, 400);
    final place = tester.getRect(theirs);
    session.teach(roll);
    await frames(tester, 400);
    expect(card, findsOneWidget);
    expect(theirs, findsNothing);
    expect(tester.getRect(card).overlaps(place), isTrue);
    expect(tester.getRect(card).left, place.left);

    // They answer at once.
    session.show(student: 'Und');
    await frames(tester, 400);
    expect(card, findsNothing);
    expect(find.text('Und'), findsOneWidget);
    session.teach(neighbour);
    await frames(tester, 400);
    expect(card, findsNothing);

    // The tutor has the word again: first the card nobody has read, for its
    // whole time, then the other.
    session.show(tutor: 'Ja?');
    await frames(tester, 400);
    expect(onCard(find.text('Brötchen')), findsOneWidget);
    await frames(tester, 4400);
    expect(onCard(find.text('Brötchen')), findsOneWidget);
    await frames(tester, 600);
    expect(onCard(find.text('Nachbar')), findsOneWidget);

    // Read, it doesn't come back.
    await frames(tester, 2000);
    session.show(student: 'Danke!');
    await frames(tester, 400);
    session.show(tutor: 'Bitte!');
    await frames(tester, 600);
    expect(card, findsNothing);
    expect(find.text('Danke!'), findsOneWidget);
  });

  testWidgets('what the page has to say goes before it', (tester) async {
    final page = await inCall(tester);
    page.session.teach(roll);
    await frames(tester, 400);
    page.session.show(muted: true);
    await frames(tester, 400);
    expect(card, findsNothing);
    page.session.show(muted: false, turn: CallTurn.tutor);
    await frames(tester, 400);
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

  for (final (size, insets) in const [
    (Size(402, 874), EdgeInsets.only(top: 62, bottom: 34)),
    (Size(360, 800), EdgeInsets.only(top: 24, bottom: 16)),
    // Phones with a home button.
    (Size(375, 667), EdgeInsets.only(top: 20)),
    (Size(360, 640), EdgeInsets.only(top: 24)),
  ]) {
    for (final scale in const [1.0, 1.3, 2.0]) {
      for (final tutor in Tutors.all) {
        testWidgets('${tutor.name}, ${size.width.round()} × '
            '${size.height.round()}, text × $scale: never over the face, the '
            'tutor\'s words or the orb, and large enough to read', (
          tester,
        ) async {
          final page = await inCall(
            tester,
            size: size,
            insets: insets,
            textScale: scale,
            tutor: tutor,
          );
          page.session.show(student: learnerSays);
          page.session.show(tutor: tutorSays);
          page.session.teach(roll);
          await frames(tester, 600);
          expect(tester.takeException(), isNull);
          final box = tester.getRect(find.byType(TutorCharacter));
          final face = TutorPlacement.faceIn(box.size).shift(box.topLeft);
          final shown = tester.getRect(card);
          expect(shown.overlaps(face), isFalse);
          final hers = find.ancestor(
            of: find.text(tutorSays, findRichText: true),
            matching: find.byType(RollingWords),
          );
          for (final other in [hers, orb]) {
            expect(shown.overlaps(tester.getRect(other)), isFalse);
          }
          expect(shown.right, lessThanOrEqualTo(size.width - Space.lg + 0.01));
          // On a small phone it is one line, not a small picture of a card:
          // its meaning is never drawn smaller than the app's small text.
          final meaning = tester.getRect(onCard(find.text('bread roll')));
          expect(meaning.height / 1.5, greaterThan(13));
        });
      }
    }
  }
}
