import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/rule_flight.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/book_title.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/home_page.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/practice_page.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/talk_page.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/talks_page.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/words_page.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_placement.dart';

import 'harness.dart';

/// From page to page in the notebook, and the one tutor who is on all of them.
void main() {
  final tutor = find.byType(TutorCharacter);
  final flying = find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is TitleFlight,
  );
  TutorCharacter face(WidgetTester tester) => tester.widget(tutor);

  /// [ms] in frames of a phone; each is looked at.
  Future<void> frames(
    WidgetTester tester,
    int ms, [
    void Function(int t)? look,
  ]) async {
    for (var t = 16; t <= ms; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      look?.call(t);
    }
  }

  List<TutorGesture> gestures(WidgetTester tester) {
    final made = <TutorGesture>[];
    final sub = face(tester).gestures!.listen(made.add);
    addTearDown(sub.cancel);
    return made;
  }

  group('one page back', () {
    testWidgets('with the ×, from the first page out of the notebook', (
      tester,
    ) async {
      final book = await openBook(tester);
      await run(tester);
      await into(tester, 'Üben');
      await tester.tap(find.text('Trennbare Verben'));
      await run(tester);
      expect(find.byType(PatternPage), findsOneWidget);
      await cross(tester);
      expect(find.byType(PatternPage), findsNothing);
      expect(find.byType(PracticePage), findsOneWidget);
      await cross(tester);
      expect(find.byType(PracticePage), findsNothing);
      expect(book.closed, isEmpty);
      await cross(tester);
      expect(book.closed, [1]);
      expect(book.presence.handedOverPlace, TutorPlace.portrait);
      expect(book.presence.handedOverMood, isNotNull);
    });

    testWidgets('with Android\'s back', (tester) async {
      final book = await openBook(tester);
      await run(tester);
      await into(tester, 'Gespräche');
      await tester.binding.handlePopRoute();
      await run(tester);
      expect(find.byType(TalksPage), findsNothing);
      expect(book.closed, isEmpty);
      await tester.binding.handlePopRoute();
      await run(tester);
      expect(book.closed, [1]);
    });

    testWidgets('with a swipe from the left edge on iOS', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final book = await openBook(tester);
        await run(tester);
        await into(tester, 'Wortschatz');
        await run(tester, 900);
        // In the middle of the page it is no way back.
        await tester.dragFrom(const Offset(120, 500), const Offset(200, 0));
        await run(tester);
        expect(find.byType(WordsPage), findsOneWidget);
        await tester.dragFrom(const Offset(8, 500), const Offset(200, 0));
        await run(tester);
        expect(find.byType(WordsPage), findsNothing);
        expect(book.closed, isEmpty);
        await tester.dragFrom(const Offset(8, 500), const Offset(200, 0));
        await run(tester);
        expect(book.closed, [1]);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('in the middle of the way in: it turns round', (tester) async {
      final book = await openBook(tester);
      await run(tester);
      await into(tester, 'Wortschatz', ms: 150);
      final grown = tester.widget<GrownPage>(find.byType(GrownPage)).flight;
      expect(grown.value, inExclusiveRange(0, 1));
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await run(tester);
      expect(find.byType(WordsPage), findsNothing);
      expect(book.closed, isEmpty);
      // And the page under it takes taps again.
      await into(tester, 'Wortschatz');
      expect(find.byType(WordsPage), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('while a page comes, the one under it takes no tap', (
      tester,
    ) async {
      await openBook(tester);
      await run(tester);
      final talks = find.text('Gespräche');
      await into(tester, 'Wortschatz', ms: 50);
      await tester.tap(talks, warnIfMissed: false);
      await run(tester);
      expect(find.byType(WordsPage), findsOneWidget);
      expect(find.byType(TalksPage), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('a row becomes its page', () {
    testWidgets('its title flies to the top, and is nowhere twice', (
      tester,
    ) async {
      await openBook(tester);
      await run(tester);
      final row = tester.getTopLeft(find.text('Üben'));
      await into(tester, 'Üben', ms: 0);
      expect(flying, findsOneWidget);
      // Neither the row nor the page shows it while it is on its way.
      for (final title in tester.widgetList<BookTitle>(
        find.byWidgetPredicate((w) => w is BookTitle && w.text == 'Üben'),
      )) {
        expect(title.away, isTrue);
      }
      await run(tester);
      expect(flying, findsNothing);
      final page = tester.getTopLeft(find.text('Üben').hitTestable());
      expect(page.dy, lessThan(row.dy));
      expect(page.dx, greaterThan(row.dx)); // beside the portrait
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('one whose row has no title (from before the titles) opens '
        'and closes without that flight', (tester) async {
      await openBook(tester);
      await run(tester);
      await into(tester, 'Gespräche');
      final old = await reach(
        tester,
        find.textContaining('Du hast mir von deiner Arbeit erzählt'),
      );
      await tester.tap(old);
      await tester.pump();
      expect(flying, findsNothing);
      await run(tester);
      expect(find.text('Gespräch mit Nico').hitTestable(), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump(const Duration(milliseconds: 50));
      expect(flying, findsNothing);
      await run(tester);
      expect(find.byType(TalkPage), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('with reduce motion it fades in and out', (tester) async {
      await openBook(tester, reduceMotion: true);
      await run(tester);
      await into(tester, 'Wortschatz', ms: 0);
      expect(find.byType(GrownPage), findsNothing);
      await run(tester, 400);
      expect(find.byType(WordsPage), findsOneWidget);
      expect(find.text('Fischbrötchen').hitTestable(), findsOneWidget);
      await cross(tester);
      expect(find.byType(WordsPage), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('opened with a conversation (its card on the tutor page)', () {
    testWidgets('its page is there; the × goes back into its row', (
      tester,
    ) async {
      final book = await openBook(tester, talk: 'demo-hamburg');
      await run(tester);
      expect(find.byType(TalkPage), findsOneWidget);
      expect(find.textContaining('Wie war dein Wochenende?'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await frames(tester, 96);
      expect(flying, findsOneWidget); // on its way
      await run(tester);
      expect(find.byType(TalkPage), findsNothing);
      expect(find.byType(HomePage), findsOneWidget);
      expect(book.closed, isEmpty);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('one the first page has no row of fades away', (tester) async {
      await openBook(tester, talk: 'demo-feierabend');
      await run(tester);
      final page = find.byType(TalkPage);
      final state = tester.state(page);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await frames(tester, 96);
      expect(tester.state(page), same(state)); // the same page, going
      await run(tester);
      expect(page, findsNothing);
      expect(find.byType(HomePage), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('the tutor', () {
    testWidgets('is the same one on every page, in one place or on one way', (
      tester,
    ) async {
      await openBook(tester);
      await run(tester);
      final state = tester.state(tutor);
      final portrait = tester.getRect(tutor);
      void same_(int t) {
        expect(tester.state(tutor), same(state));
        expect(tester.getRect(tutor), portrait);
      }

      await into(tester, 'Gespräche', ms: 0);
      await frames(tester, 800, same_);
      // Up into the bar as the page is scrolled, and down again.
      scrollOf(tester).jumpTo(400);
      await tester.pump();
      final inBar = tester.getRect(tutor);
      expect(inBar.width, lessThan(portrait.width));
      expect(inBar.top, lessThan(portrait.top));
      expect(inBar.left, closeTo(portrait.left, 4)); // first in the bar

      // Back to a page that isn't scrolled: one way down, no jump.
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      var was = tester.getRect(tutor);
      await frames(tester, 800, (_) {
        final now = tester.getRect(tutor);
        expect(tester.state(tutor), same(state));
        expect((now.center - was.center).distance, lessThan(12));
        expect(now.width, greaterThanOrEqualTo(was.width - 0.01));
        was = now;
      });
      expect(was, portrait);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('from the stage they glide up into the portrait', (
      tester,
    ) async {
      await openBook(tester, handedOverPlace: TutorPlace.stage);
      await tester.pump();
      final stage = tester.getRect(tutor);
      await run(tester);
      expect(tester.getRect(tutor).width, lessThan(stage.width / 2));
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('keep the mood they came with for a second, eyes on the '
        'learner, then rest', (tester) async {
      final book = await openBook(tester);
      await tester.pump();
      expect(face(tester).mood, TutorMood.attentive);
      expect(face(tester).calm, isTrue);
      expect(face(tester).handingOver, isTrue);
      expect(book.presence.look.natural, isTrue);
      expect(book.presence.look.autoGlances, isFalse);
      await tester.pump(const Duration(milliseconds: 1100));
      expect(face(tester).mood, TutorMood.neutral);
      expect(face(tester).handingOver, isFalse);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('are proud of what was just mastered, once, and only on the '
        'first page', (tester) async {
      final book = await openBook(tester);
      await run(tester, 1000);
      await into(tester, 'Üben');
      final elsewhere = <TutorMood>[];
      await frames(tester, 3000, (_) => elsewhere.add(face(tester).mood));
      expect(elsewhere, isNot(contains(TutorMood.proud)));
      expect(book.store.celebrated, isFalse);
      await cross(tester);
      final home = <TutorMood>[];
      await frames(tester, 2000, (_) => home.add(face(tester).mood));
      expect(home, contains(TutorMood.proud));
      expect(book.store.celebrated, isTrue);
      await run(tester, 4000);
      await into(tester, 'Üben');
      await cross(tester);
      home.clear();
      await frames(tester, 3000, (_) => home.add(face(tester).mood));
      expect(home, isNot(contains(TutorMood.proud)));
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('flash their brows at new words, once a visit', (tester) async {
      await openBook(tester);
      await run(tester);
      await run(tester, 4500); // past the proud moment
      final made = gestures(tester);
      await into(tester, 'Wortschatz');
      expect(made, [TutorGesture.browFlash]);
      await cross(tester);
      await run(tester, 2000);
      await into(tester, 'Wortschatz');
      expect(made, [TutorGesture.browFlash]);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('look at what is opened: attentive, encouraging, and a nod '
        'for something mastered', (tester) async {
      await openBook(tester);
      await run(tester);
      await into(tester, 'Üben');
      final made = gestures(tester);
      for (final (name, mood) in const [
        ('Perfekt: sein oder haben?', TutorMood.attentive),
        ('Trennbare Verben', TutorMood.encouraging),
        ('Verb an Position 2', TutorMood.encouraging),
      ]) {
        await tester.tap(find.text(name));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(face(tester).mood, mood, reason: name);
        await run(tester, 3500);
        expect(face(tester).mood, TutorMood.neutral);
        await cross(tester);
      }
      expect(made, [TutorGesture.nod]);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('nod as a recap arrives while the notebook shows', (
      tester,
    ) async {
      await openBook(tester, source: FixedNotebook(reviewPolls: 1));
      await tester.pump();
      final made = gestures(tester);
      await run(tester, 4500);
      expect(made, contains(TutorGesture.nod));
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('with reduce motion: no gesture, and not proud', (
      tester,
    ) async {
      final book = await openBook(tester, reduceMotion: true);
      await tester.pump();
      final made = gestures(tester);
      await run(tester, 4500);
      expect(book.store.celebrated, isFalse);
      await into(tester, 'Wortschatz');
      await run(tester, 2000);
      expect(made, isEmpty);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('a screen reader', () {
    testWidgets('has the page on top alone, and hears who says a line', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openBook(tester, talk: 'demo-hamburg');
      await run(tester);
      expect(find.semantics.byLabel('Notizbuch'), findsNothing);
      expect(find.semantics.byLabel('Mia'), findsWidgets);
      expect(find.semantics.byLabel('Nico'), findsWidgets);
      expect(find.semantics.byLabel('Schließen'), findsOne);
      await cross(tester);
      expect(find.semantics.byLabel('Notizbuch'), findsOne);
      expect(find.semantics.byLabel('Mia'), findsNothing);
      semantics.dispose();
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('fits', () {
    for (final size in const [Size(375, 667), Size(390, 844), Size(440, 956)]) {
      for (final textScale in const [1.0, 1.3, 2.0]) {
        testWidgets(
          'every page at ${size.width.round()}×${size.height.round()}, '
          'text ×$textScale',
          (tester) async {
            await openBook(
              tester,
              source: FixedNotebook(level: 'A1'),
              course: aCourse([]),
              size: size,
              textScale: textScale,
            );
            await run(tester);
            expect(tester.takeException(), isNull);
            for (final title in ['Wortschatz', 'Üben', 'Gespräche']) {
              await into(tester, title);
              await run(tester, 600);
              expect(tester.takeException(), isNull, reason: title);
              _tappable(tester, title);
              final inside = switch (title) {
                'Wortschatz' => find.text('Hafen'),
                'Üben' => find.text('Perfekt: sein oder haben?'),
                _ => find.text('Ein Tag in Hamburg'),
              };
              await tester.tap(await reach(tester, inside));
              await run(tester);
              expect(tester.takeException(), isNull, reason: 'in $title');
              _tappable(tester, 'in $title');
              final page = scrollOf(tester);
              page.jumpTo(page.maxScrollExtent);
              await run(tester, 200);
              expect(tester.takeException(), isNull, reason: 'end of $title');
              if (title != 'Wortschatz') await cross(tester);
              await cross(tester);
              expect(find.byType(HomePage).hitTestable(), findsOneWidget);
            }
            await tester.pump(const Duration(seconds: 5));
          },
        );
      }
    }
  });

  test('nothing in it is red, and no page has a row of chips', () {
    final files = [
      File('lib/screens/notebook_screen.dart'),
      ...Directory('lib/widgets/notebook/pages').listSync().whereType<File>(),
    ];
    expect(files.length, greaterThan(8));
    for (final file in files) {
      final text = file.readAsStringSync();
      for (final never in const [
        'colors.error',
        'colorScheme.error',
        'errorContainer',
        'Colors.red',
        'AnswerChip(',
        'elevation:',
        'BoxShadow',
      ]) {
        expect(text.contains(never), isFalse, reason: '${file.path}: $never');
      }
    }
  });
}

/// All that takes a tap on the page on top is at least 48 points high.
void _tappable(WidgetTester tester, String where) {
  for (final element in find.byType(InkWell).hitTestable().evaluate()) {
    final box = element.renderObject! as RenderBox;
    if ((element.widget as InkWell).onTap == null) continue;
    // (The × is 40, with as much room around it as 48 need.)
    if (element.findAncestorWidgetOfExactType<IconButton>() != null) continue;
    expect(box.size.height, greaterThanOrEqualTo(47.99), reason: where);
  }
}
