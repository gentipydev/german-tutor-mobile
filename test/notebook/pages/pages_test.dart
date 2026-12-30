import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/chat/chat_bubbles.dart';
import 'package:german_tutor_mobile/notebook/notebook_api.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/tutors/tutor_texts.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/grammar/practice_ring.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/book_parts.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/home_page.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/practice_page.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/talk_page.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/talks_page.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/words_page.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_parts.dart';
import 'package:german_tutor_mobile/widgets/tutor_placement.dart';

import 'harness.dart';

/// The notebook in pages (2026-12-26): what stands on each of them, and where
/// each row leads.
void main() {
  /// A text, also one of several styles ("Ich **bin** …"), whatever spaces hold
  /// it together.
  Finder said(String text) => find.byWidgetPredicate(
    (w) =>
        w is RichText && w.text.toPlainText().replaceAll('\u00a0', ' ') == text,
    description: '"$text"',
  );

  /// The page's name at its top. (The small one in the bar is there too, and
  /// isn't seen until the page is scrolled.)
  Finder titled(String text) => find.text(text).hitTestable();

  group('Notizbuch', () {
    testWidgets('the last conversation with all of its recap, and something '
        'of every part', (tester) async {
      await openBook(tester);
      await run(tester);
      expect(find.byType(HomePage), findsOneWidget);
      expect(titled('Notizbuch'), findsOneWidget);
      expect(find.text('Heute, 14 Minuten mit Nico'), findsOneWidget);
      expect(find.text('Ein Tag in Hamburg'), findsOneWidget);
      expect(
        find.textContaining('zum Beispiel ich bin gefahren.'),
        findsOneWidget,
      );
      expect(
        said('das Fischbrötchen, der Hafen, das Brötchen'), //
        findsOneWidget,
      );
      expect(find.text('14 Wörter'), findsOneWidget);
      expect(find.text('Geschafft: Verb an Position 2'), findsOneWidget);
      expect(said('3 zum Üben, 2 werden besser, 1 geschafft'), findsOneWidget);
      expect(find.text('Beim Arzt, Mein Feierabend'), findsOneWidget);
      expect(find.text('12 Gespräche, 190 Minuten'), findsOneWidget);
      // From A2 on all of it is German; no switch for light and dark here.
      expect(find.byType(HelpLine), findsNothing);
      expect(find.byType(IconButton), findsOneWidget); // the ×
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('A1: the names in both languages, the quiet lines in English, '
        'the recap in both', (tester) async {
      await openBook(tester, source: FixedNotebook(level: 'A1'));
      await run(tester);
      for (final name in ['Notebook', 'Vocabulary', 'Practice']) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      expect(find.text('Conversations'), findsOneWidget);
      expect(find.text('Today, 14 minutes with Nico'), findsOneWidget);
      expect(find.text('Heute, 14 Minuten mit Nico'), findsNothing);
      expect(find.text('14 words'), findsOneWidget);
      expect(find.textContaining('Du warst am Hafen, schön!'), findsOneWidget);
      expect(find.textContaining('You were at the harbour'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('after the first conversation: only what there is', (
      tester,
    ) async {
      await openBook(tester, source: _First());
      await run(tester);
      expect(find.text('Gespräch mit Emma'), findsOneWidget);
      expect(find.text('Wir haben uns begrüßt.'), findsOneWidget);
      expect(find.byType(NotebookCard), findsOneWidget);
      for (final (:de, en: _) in [
        WordsPage.title,
        PracticePage.title,
        TalksPage.title,
      ]) {
        expect(find.text(de), findsNothing, reason: de);
      }
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('while it is looked at: that; then the recap comes', (
      tester,
    ) async {
      await openBook(tester, source: FixedNotebook(reviewPolls: 1));
      await run(tester, 1000);
      expect(find.text(Tutors.nico.stillLooking), findsOneWidget);
      expect(find.text('Gespräch mit Nico'), findsOneWidget);
      // In place of what was mastered, their own sentence, right.
      expect(said('Ich bin nach Hamburg gefahren'), findsOneWidget);
      expect(find.byType(PracticeRing), findsOneWidget);
      await run(tester, 4000);
      expect(find.text(Tutors.nico.stillLooking), findsNothing);
      expect(find.text('Ein Tag in Hamburg'), findsOneWidget);
      expect(find.textContaining('Wir haben über deine Reise'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('before the first conversation: what will be here, and at the '
        'lower edge the way to it', (tester) async {
      final book = await openBook(
        tester,
        source: FixedNotebook(level: 'EMPTY'),
      );
      await run(tester);
      expect(find.text(Tutors.nico.notesHere), findsOneWidget);
      expect(find.byType(NotebookCard), findsNothing);
      final talk = find.widgetWithText(FilledButton, Tutors.nico.talk);
      expect(tester.getBottomLeft(talk).dy, greaterThan(844 - 34 - 40));
      await tester.tap(talk);
      await run(tester);
      expect(book.closed, [1]);
      // The orb is there: the tutor comes down to the stage.
      expect(book.presence.handedOverPlace, TutorPlace.stage);
    });

    testWidgets('it can\'t be read: that, and a way to try again', (
      tester,
    ) async {
      final source = FixedNotebook()
        ..failing = const ApiException(ApiFailure.offline);
      await openBook(tester, source: source);
      await run(tester);
      expect(find.text(NotebookErrorLine.text), findsOneWidget);
      expect(find.text(Tutors.nico.notesHere), findsNothing);
      source.failing = null;
      await tester.tap(find.text(NotebookErrorLine.retry));
      await run(tester, 400);
      expect(find.text(NotebookErrorLine.text), findsNothing);
      expect(find.text('Ein Tag in Hamburg'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('what was read stays when it can\'t be brought up to date', (
      tester,
    ) async {
      final source = FixedNotebook();
      final book = await openBook(tester, source: source);
      await run(tester);
      source.failing = const ApiException(ApiFailure.offline);
      await book.store.refresh();
      await run(tester, 200);
      expect(find.text(NotebookStaleLine.text), findsOneWidget);
      expect(find.text('Ein Tag in Hamburg'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a slow answer: soft bars, no spinner', (tester) async {
      await openBook(
        tester,
        source: FixedNotebook(delay: const Duration(seconds: 1)),
      );
      await run(tester, 500);
      expect(find.byType(NotebookPlaceholders), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await run(tester, 1000);
      expect(find.byType(NotebookPlaceholders), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('Wortschatz', () {
    testWidgets('the words under the day they came, the newest first, all of '
        'them', (tester) async {
      await openBook(tester);
      await run(tester);
      await into(tester, 'Wortschatz');
      expect(find.text('14 Wörter'), findsOneWidget);
      expect(find.text('Heute mit Nico'), findsOneWidget);
      expect(find.text('Gestern mit Nico'), findsOneWidget);
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('Heute mit Nico'), lessThan(top('Fischbrötchen')));
      expect(top('Fischbrötchen'), lessThan(top('Hafen')));
      expect(top('Hafen'), lessThan(top('Gestern mit Nico')));
      expect(top('Gestern mit Nico'), lessThan(top('Termin')));
      // Its meaning is on its line; all the words begin under each other.
      expect(top('harbour'), closeTo(top('Hafen'), 4));
      double left(String text) => tester.getTopLeft(find.text(text)).dx;
      expect(left('Hafen'), left('umsteigen'));
      expect(left('Hafen'), greaterThan(left('Heute mit Nico')));
      // Nothing says "new", and nothing is kept apart.
      expect(find.text('Neu'), findsNothing);
      await reach(tester, find.text('Wochenende'));
      expect(find.text('Am 30. Oktober mit Nico'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a tap opens the sentence it came in, and the way there; back '
        'it is still open', (tester) async {
      await openBook(tester);
      await run(tester);
      await into(tester, 'Wortschatz');
      await run(tester, 600);
      const sentence = 'Dann sind wir zum Hafen gegangen.';
      expect(said(sentence), findsNothing);
      await tester.tap(find.text('Hafen'));
      await run(tester, 500);
      expect(said(sentence), findsOneWidget);
      // The word in it is bold.
      final bold = <String>[];
      tester.widget<RichText>(said(sentence)).text.visitChildren((span) {
        if (span is TextSpan && span.style?.fontWeight == FontWeight.w700) {
          bold.add(span.text!);
        }
        return true;
      });
      expect(bold, ['Hafen']);

      final way = find.text('Aus „Ein Tag in Hamburg“');
      expect(tester.getSize(find.byType(BookWay)).height, 48);
      await tester.tap(way);
      await run(tester);
      expect(find.byType(TalkPage), findsOneWidget);
      expect(titled('Ein Tag in Hamburg'), findsOneWidget);
      await cross(tester);
      expect(find.byType(TalkPage), findsNothing);
      expect(said(sentence), findsOneWidget);
      await tester.tap(find.text('Hafen'));
      await run(tester, 500);
      expect(said(sentence), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('no sentence found: only the way; a word of a topic opens '
        'nothing', (tester) async {
      await openBook(tester, source: _TopicWords());
      await run(tester);
      await into(tester, 'Wortschatz');
      await run(tester, 600);
      expect(find.text('Aus „Im Supermarkt“'), findsOneWidget);
      await tester.tap(find.text('Kasse'));
      await run(tester, 400);
      expect(find.byType(BookWay), findsNothing);
      await tester.tap(find.text('Brezel'));
      await run(tester, 400);
      expect(find.text('Zum Gespräch'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('new words come in one after the other, once', (tester) async {
      final book = await openBook(tester);
      await run(tester);
      await into(tester, 'Wortschatz', ms: 0);
      final coming = find.byType(RiseIn);
      double seen(String word) {
        var opacity = 1.0;
        for (final fade in tester.widgetList<Opacity>(
          find.ancestor(of: find.text(word), matching: find.byType(Opacity)),
        )) {
          opacity *= fade.opacity;
        }
        for (final fade in tester.widgetList<FadeTransition>(
          find.descendant(
            of: find.ancestor(of: find.text(word), matching: coming),
            matching: find.byType(FadeTransition),
          ),
        )) {
          opacity *= fade.opacity.value;
        }
        return opacity;
      }

      await run(tester, 350);
      expect(coming, findsNWidgets(3));
      expect(seen('Brötchen'), lessThan(seen('Fischbrötchen')));
      await run(tester, 900);
      expect(seen('Brötchen'), 1);
      expect(book.store.isFresh(book.store.words.data!.first), isFalse);

      // One that is open stays open, whatever the page hears.
      await tester.tap(find.text('Hafen'));
      await run(tester, 500);
      await book.store.refresh();
      await run(tester, 200);
      expect(said('Dann sind wir zum Hafen gegangen.'), findsOneWidget);

      // The next time they are simply there.
      await cross(tester);
      await into(tester, 'Wortschatz', ms: 350);
      expect(coming, findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('one that comes while the page is open comes in as well', (
      tester,
    ) async {
      final source = _Growing();
      final book = await openBook(tester, source: source);
      await run(tester);
      await into(tester, 'Wortschatz');
      await run(tester, 900);
      await tester.tap(find.text('Wort 2'));
      await run(tester, 500);
      expect(said('Das ist Wort 2.'), findsOneWidget);
      source.words_ = 4;
      await book.store.refresh();
      await tester.pump();
      expect(find.text('Wort 4'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await run(tester, 900);
      expect(said('Das ist Wort 2.'), findsOneWidget);
      expect(book.store.isFresh(book.store.words.data!.first), isFalse);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('300 words: only those that show are built, and the end is '
        'reached', (tester) async {
      await openBook(tester, source: _Growing(words: 300, perDay: 6));
      await run(tester);
      expect(find.text('300 Wörter'), findsOneWidget);
      await into(tester, 'Wortschatz');
      expect(find.text('300 Wörter'), findsOneWidget);
      await run(tester, 900);
      expect(find.byType(WordLine).evaluate().length, lessThan(60));
      await reach(tester, find.text('Wort 1'), by: 700);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('more that can\'t be loaded: a line at the end tries again', (
      tester,
    ) async {
      final source = _Growing(words: 60, perDay: 6);
      await openBook(tester, source: source);
      await run(tester);
      source.failing = const ApiException(ApiFailure.offline);
      await into(tester, 'Wortschatz');
      await reach(tester, find.byType(NotebookStaleLine));
      final asked = source.asked;
      await run(tester, 1000);
      expect(source.asked, asked); // it doesn't ask again by itself
      source.failing = null;
      await tester.tap(find.byType(NotebookStaleLine).last);
      await run(tester, 400);
      expect(find.byType(NotebookStaleLine), findsNothing);
      await reach(tester, find.text('Wort 1'));
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('one word', (tester) async {
      await openBook(tester, source: _Growing(words: 1));
      await run(tester);
      expect(find.text('1 Wort'), findsOneWidget);
      await into(tester, 'Wortschatz');
      expect(find.byType(WordLine), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('Üben', () {
    testWidgets('practised, getting better, mastered: each with the sentence '
        'as it is right, and the ring', (tester) async {
      await openBook(tester);
      await run(tester);
      await into(tester, 'Üben');
      final names = [
        'Perfekt: sein oder haben?',
        'Dativ nach mit, bei, von …',
        'Verb am Ende (weil, dass …)',
        'Trennbare Verben',
        'der, die oder das?',
        'Verb an Position 2',
      ];
      final tops = [
        for (final name in names) tester.getTopLeft(find.text(name)).dy,
      ];
      expect(tops, [...tops]..sort());
      expect(said('Ich bin nach Hamburg gefahren'), findsOneWidget);
      expect(said('Ich habe nach Hamburg gefahren'), findsNothing);
      expect(find.text('Noch 1 Gespräch bis geschafft'), findsOneWidget);
      final shares = [
        for (final ring in tester.widgetList<PracticeRing>(
          find.byType(PracticeRing),
        ))
          ring.share,
      ];
      expect(shares.first, 0);
      expect(shares[3], closeTo(2 / 3, 0.01));
      expect(shares.last, 1);
      expect(find.text('Geschafft'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a row is a page: the rule, what was said and what is right, '
        'the way to its exercises', (tester) async {
      final log = <String>[];
      await openBook(
        tester,
        source: FixedNotebook(level: 'A1'), //
        course: aCourse(log),
      );
      await run(tester);
      await into(tester, 'Üben');
      await tester.tap(find.text('Perfekt: sein oder haben?'));
      await run(tester);
      final page = find.byType(PatternPage);
      expect(page, findsOneWidget);
      Finder on(Finder what) => find.descendant(of: page, matching: what);
      expect(on(find.textContaining('for movement or change')), findsOneWidget);
      expect(
        on(find.text('Gesagt und geschrieben')),
        findsNothing,
      ); // (in one line)
      expect(
        on(said('Gesagt und geschrieben  Said and written')), //
        findsOneWidget,
      );
      expect(on(find.text('Ich habe nach Hamburg gefahren')), findsOneWidget);
      expect(on(said('Ich bin nach Hamburg gefahren')), findsOneWidget);
      expect(on(find.text('Wir haben spät aufgestanden')), findsOneWidget);
      await tester.tap(on(find.text(PatternPage.rule.de)));
      expect(log, ['grammar tense.perfekt_auxiliary']);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('without the course no button; without today\'s cards no row '
        'for them', (tester) async {
      await openBook(tester);
      await run(tester);
      await into(tester, 'Üben');
      expect(find.text(PracticePage.review.de), findsNothing);
      await tester.tap(find.text('Trennbare Verben'));
      await run(tester);
      expect(find.byType(FilledButton), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpWidget(const SizedBox());

      await openBook(tester, course: aCourse([], cards: false));
      await run(tester);
      await into(tester, 'Üben');
      expect(find.text(PracticePage.review.de), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('first the cards of today', (tester) async {
      final log = <String>[];
      await openBook(tester, course: aCourse(log));
      await run(tester);
      await into(tester, 'Üben');
      final cards = find.text(PracticePage.review.de);
      expect(
        tester.getTopLeft(cards).dy,
        lessThan(tester.getTopLeft(find.text('Perfekt: sein oder haben?')).dy),
      );
      await tester.tap(cards);
      expect(log, ['review']);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('only the cards of today: the first page has the row', (
      tester,
    ) async {
      await openBook(
        tester,
        source: FixedNotebook(level: 'A0'), //
        course: aCourse([]),
      );
      await run(tester);
      expect(find.text(PracticePage.cards.en), findsOneWidget);
      await into(tester, 'Üben');
      expect(find.text('For a start, we collect words.'), findsOneWidget);
      expect(find.byType(NotebookCard), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('Gespräche', () {
    testWidgets('each by what it was about; one from before the titles by the '
        'first sentence of its recap', (tester) async {
      await openBook(tester);
      await run(tester);
      await into(tester, 'Gespräche');
      expect(find.text('12 Gespräche, 190 Minuten'), findsOneWidget);
      expect(find.text('Ein Tag in Hamburg'), findsOneWidget);
      expect(find.text('Gestern, 11 Minuten mit Nico'), findsOneWidget);
      // Nothing was said that is worth a title: with whom it was.
      expect(find.text('Gespräch mit Nico'), findsOneWidget);
      expect(find.text('Vorgestern, 2 Minuten'), findsOneWidget);
      // (All of a recap is in its conversation.)
      expect(find.textContaining('Wir haben über deine Reise'), findsNothing);
      await reach(
        tester,
        find.text('Wir haben über einen Film gesprochen, den du gesehen hast.'),
      );
      expect(find.text('Am 30. Oktober, 12 Minuten mit Nico'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('one that is being looked at says so', (tester) async {
      await openBook(tester, source: FixedNotebook(reviewPolls: 1000));
      await run(tester);
      await into(tester, 'Gespräche');
      expect(find.text(Tutors.nico.stillLooking), findsOneWidget);
      await cross(tester);
      await cross(tester); // (out of the notebook: it stops asking)
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a row opens its page, and back the list is where it was', (
      tester,
    ) async {
      await openBook(tester, size: const Size(375, 667));
      await run(tester);
      await into(tester, 'Gespräche');
      final row = await reach(tester, find.text('Mein Feierabend'));
      final was = tester.getTopLeft(row);
      await tester.tap(row);
      await run(tester);
      final page = find.byType(TalkPage);
      expect(
        find.descendant(of: page, matching: find.text('Mein Feierabend')),
        findsWidgets,
      );
      await cross(tester);
      expect(page, findsNothing);
      expect(tester.getTopLeft(find.text('Mein Feierabend')), was);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('A conversation', () {
    const own = 'Ich habe nach Hamburg gefahren';

    testWidgets('first what it brought, then what was said, in the bubbles of '
        'the chat', (tester) async {
      await openBook(tester, talk: 'demo-hamburg', size: const Size(440, 956));
      await run(tester);
      double top(Finder what) => tester.getTopLeft(what.first).dy;
      final recap = find.textContaining('Wir haben über deine Reise');
      final words = find.text(TalkPage.words.de);
      final better = find.text(TalkPage.better.de);
      expect(top(recap), lessThan(956 / 3)); // the first line, high up
      expect(top(recap), lessThan(top(words)));
      expect(top(words), lessThan(top(better)));
      expect(top(better), lessThan(top(find.byType(TutorBubble))));
      expect(find.byType(LearnerBubble), findsWidgets);
      // Side and colour say who speaks, no name stands over a line.
      expect(find.text('Nico'), findsNothing);
      expect(find.text('Mia'), findsNothing);
      // What was wrong shows without a tap: here, and under its line.
      expect(find.text(own), findsOneWidget);
      expect(said('Ich bin nach Hamburg gefahren'), findsWidgets);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a tap on a word goes to its line; the others step back for a '
        'moment', (tester) async {
      await openBook(tester, source: _Long(), talk: 'demo-hamburg');
      await run(tester);
      final line = find.text(_Long.line(41));
      expect(line, findsNothing); // far down, and not built yet
      double seen(Finder what) => tester
          .widget<AnimatedOpacity>(
            find.ancestor(of: what, matching: find.byType(AnimatedOpacity)),
          )
          .opacity;
      await tester.tap(find.text('Kaffee'));
      await tester.pump();
      await run(tester, 800);
      expect(line, findsOneWidget);
      expect(tester.getCenter(line).dy / 844, inInclusiveRange(0.25, 0.45));
      expect(seen(line), 1);
      expect(seen(find.text(_Long.line(42))), lessThan(0.5));
      await run(tester, 1500);
      expect(seen(find.text(_Long.line(42))), 1);
      // (Not all of them stay built.)
      expect(find.byType(LearnerBubble).evaluate().length, lessThan(20));
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('it is done while it is read: the clean one comes, the line '
        'stays where it was', (tester) async {
      await openBook(
        tester,
        source: _Long(reviewPolls: 1),
        talk: 'demo-hamburg',
      );
      await run(tester, 600);
      expect(find.text(Tutors.nico.stillLooking), findsOneWidget);
      final page = scrollOf(tester);
      page.jumpTo(700);
      await tester.pump();
      // The first line under the bar.
      final (text, before) = [
        for (var i = 0; i < 80; i++)
          if (find.text(_Long.line(i)).evaluate().isNotEmpty)
            (_Long.line(i), tester.getTopLeft(find.text(_Long.line(i))).dy),
      ].firstWhere((line) => line.$2 > 47 + 64);
      await run(tester, 4500);
      expect(find.text(Tutors.nico.stillLooking), findsNothing);
      expect(tester.getTopLeft(find.text(text)).dy, closeTo(before, 40));
      expect(page.pixels, isNot(700)); // (what is above it has grown)
      page.jumpTo(0);
      await tester.pump();
      expect(find.textContaining('Wir haben über deine Reise'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('80 lines: only those that show are built', (tester) async {
      await openBook(tester, source: _Long(), talk: 'demo-hamburg');
      await run(tester);
      expect(find.byType(LearnerBubble).evaluate().length, lessThan(20));
      await reach(tester, find.text(_Long.line(79)), by: 700);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('its lines are forgotten: that, and all that was put right', (
      tester,
    ) async {
      await openBook(
        tester,
        source: _Forgotten(),
        talk: 'demo-hamburg', //
        size: const Size(440, 956),
      );
      await run(tester);
      expect(find.text(TalkPage.forgotten.de), findsOneWidget);
      expect(find.byType(TutorBubble), findsNothing);
      // There is no place to go to: a tap says why.
      await tester.tap(find.text(own));
      await run(tester, 400);
      expect(find.textContaining('Bewegung und Veränderung'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('it is gone: its page closes again', (tester) async {
      await openBook(tester, source: _Gone());
      await run(tester);
      await into(tester, 'Gespräche');
      await tester.tap(find.text('Vorgestern, 2 Minuten'));
      await run(tester);
      expect(find.byType(TalkPage), findsNothing);
      expect(find.byType(TalksPage), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('it can\'t be read: that, and a way to try again', (
      tester,
    ) async {
      final source = FixedNotebook();
      await openBook(tester, source: source);
      await run(tester);
      source.failing = const ApiException(ApiFailure.offline);
      await tester.tap(find.text('Ein Tag in Hamburg'));
      await run(tester);
      expect(find.text(NotebookErrorLine.text), findsOneWidget);
      expect(titled('Ein Tag in Hamburg'), findsOneWidget); // known already
      source.failing = null;
      await tester.tap(find.text(NotebookErrorLine.retry));
      await run(tester, 600);
      expect(find.byType(TutorBubble), findsWidgets);
      await tester.pump(const Duration(seconds: 5));
    });
  });
}

/// One conversation, and nothing noted from it yet.
class _First extends FixedNotebook {
  static final _talk = {
    'id': 'first',
    'started_at': '2026-12-09T16:00:00Z',
    'minutes': 3,
    'status': 'done',
    'recap_de': 'Wir haben uns begrüßt.',
    'tutor': 'emma',
  };

  @override
  Future<NotebookOverview> overview() async => NotebookOverview.fromJson({
    'name': 'Mia',
    'level': 'B1',
    'stats': {'conversations': 1, 'minutes': 3},
    'latest': _talk,
  });
  @override
  Future<WordPage> words({String? before}) async => const WordPage();
  @override
  Future<Practice> practice() async => const Practice();
  @override
  Future<ConversationPage> conversations({String? before}) async =>
      ConversationPage.fromJson({
        'items': [_talk],
      });
}

/// Words that came with a topic, and one without its sentence.
class _TopicWords extends FixedNotebook {
  static Map<String, dynamic> _word(
    int id,
    String lemma,
    String source, {
    String? topic,
    String? talk,
  }) => {
    'id': id,
    'lemma': lemma,
    'article': 'die',
    'gloss': 'word $id',
    'source': source,
    'topic_title': ?topic,
    'talk_id': ?talk,
    'first_seen_at': '2026-12-0${9 - id}T09:00:00',
    'last_seen_at': '2026-12-0${9 - id}T09:00:00',
  };

  @override
  Future<WordPage> words({String? before}) async => WordPage.fromJson({
    'items': [
      _word(1, 'Brezel', 'taught', talk: 'demo-kurz'),
      _word(2, 'Kasse', 'topic', topic: 'Im Supermarkt'),
    ],
  });
}

/// As many words as [words_], [perDay] on each day, 20 to a page.
class _Growing extends FixedNotebook {
  _Growing({int words = 3, this.perDay = 50}) : words_ = words;

  int words_;
  final int perDay;
  int asked = 0;

  Map<String, dynamic> _word(int id) {
    final at = today
        .subtract(Duration(days: (words_ - id) ~/ perDay))
        .toIso8601String();
    return {
      'id': id,
      'lemma': 'Wort $id',
      'gloss': 'word $id',
      'source': 'taught',
      'first_seen_at': at,
      'last_seen_at': at,
      'talk_id': 'demo-hamburg',
      'talk_title': 'Ein Tag in Hamburg',
      'sentence': 'Das ist Wort $id.',
    };
  }

  @override
  Future<NotebookOverview> overview() => ask(() async {
    final json = await demo.overview();
    return NotebookOverview(
      name: json.name,
      level: json.level,
      help: json.help,
      stats: NotebookStats(conversations: 12, minutes: 190, words: words_),
      latest: json.latest,
    );
  });

  @override
  Future<WordPage> words({String? before}) {
    asked++;
    return ask(() async {
      final from = int.tryParse(before ?? '') ?? words_;
      final to = math.max(0, from - 20);
      return WordPage.fromJson({
        'items': [for (var id = from; id > to; id--) _word(id)],
        'next': to > 0 ? '$to' : null,
      });
    });
  }
}

/// The demo with a conversation of 80 lines, and one new word in the middle.
class _Long extends FixedNotebook {
  _Long({super.reviewPolls});

  static String line(int i) => 'Satz $i, der Kaffee ist warm.';

  @override
  Future<ConversationDetail> conversation(String id) async {
    final talk = await super.conversation(id);
    return ConversationDetail(
      id: talk.id,
      startedAt: talk.startedAt,
      minutes: talk.minutes,
      status: talk.status,
      titleDe: talk.titleDe,
      recapDe: talk.recapDe,
      tutor: talk.tutor,
      words: [
        if (talk.status == ReviewStatus.done)
          ConversationWord.fromJson(const {
            'lemma': 'Kaffee',
            'article': 'der',
            'gloss': 'coffee',
            'source': 'taught',
            'turn_seq': 41,
          }),
      ],
      turns: [
        for (var i = 0; i < 80; i++)
          TranscriptTurn(
            seq: i,
            speaker: i.isEven ? Speaker.tutor : Speaker.learner,
            text: line(i),
          ),
      ],
    );
  }
}

/// The demo, with the lines of its conversations forgotten.
class _Forgotten extends FixedNotebook {
  @override
  Future<ConversationDetail> conversation(String id) async {
    final talk = await super.conversation(id);
    return ConversationDetail(
      id: talk.id,
      startedAt: talk.startedAt,
      minutes: talk.minutes,
      status: talk.status,
      titleDe: talk.titleDe,
      recapDe: talk.recapDe,
      tutor: talk.tutor,
      words: talk.words,
      marks: talk.marks,
    );
  }
}

/// The demo, except one conversation is gone by the time it is opened.
class _Gone extends FixedNotebook {
  @override
  Future<ConversationDetail> conversation(String id) => id == 'demo-kurz'
      ? Future.error(const ApiException(ApiFailure.notFound))
      : super.conversation(id);
}
