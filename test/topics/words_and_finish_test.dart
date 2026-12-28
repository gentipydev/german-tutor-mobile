import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/score_ring.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';
import 'package:german_tutor_mobile/widgets/topics/word_drawings.dart';

import 'topic_harness.dart';

void main() {
  final detail = detailOf('baecker');
  final words = detail.steps.first as WordsStep;

  group('Wörter', () {
    // (No `kept:` / `onKeep:` since 2026-12-17: there is no "Merken".)
    Future<({List<int> nexts, StepCues cues})> open(
      WidgetTester tester, {
      bool reduceMotion = false,
      bool help = false,
      double textScale = 1,
      InnerBack? back,
    }) async {
      final nexts = <int>[];
      final cues = StepCues.alone(onNext: () => nexts.add(1), back: back);
      await show(
        tester,
        page(WordsStepView(step: words, help: help, cues: cues)),
        reduceMotion: reduceMotion,
        textScale: textScale,
      );
      await wordsLand(tester);
      return (nexts: nexts, cues: cues);
    }

    Finder cardOfWord(String word) =>
        find.ancestor(of: find.text(word), matching: find.byType(WordTile));
    Rect cardRect(WidgetTester tester, String word) =>
        tester.getRect(cardOfWord(word));
    const groups = [
      ('der', ['Kuchen']),
      ('die', ['Brezel', 'Tüte']),
      ('das', ['Brot', 'Brötchen', 'Stück']),
      (WordsStepView.others, ['bezahlen', 'Ich hätte gern']),
    ];

    testWidgets('the nouns stand under their article, der, die and das side by '
        'side; Verben & Sätze under them', (tester) async {
      await open(tester);
      expect(find.byType(WordTile), findsNWidgets(8));
      final heads = {
        for (final (head, _) in groups) head: tester.getRect(find.text(head)),
      };
      // From left to right.
      expect(heads['der']!.right, lessThan(heads['die']!.left));
      expect(heads['die']!.right, lessThan(heads['das']!.left));
      for (final (head, words) in groups.take(3)) {
        var over = heads[head]!;
        for (final word in words) {
          // One under the other, and its article is the nearest.
          final card = cardRect(tester, word);
          expect(card.top, greaterThanOrEqualTo(over.bottom), reason: word);
          final near = heads.entries
              .take(3)
              .reduce(
                (a, b) =>
                    (a.value.center.dx - card.center.dx).abs() <=
                        (b.value.center.dx - card.center.dx).abs()
                    ? a
                    : b,
              );
          expect(near.key, head, reason: word);
          over = card;
        }
      }
      // The rest under all of them.
      final others = heads[WordsStepView.others]!;
      for (final (_, words) in groups.take(3)) {
        for (final word in words) {
          expect(cardRect(tester, word).bottom, lessThan(others.top));
        }
      }
      for (final word in groups.last.$2) {
        expect(cardRect(tester, word).top, greaterThanOrEqualTo(others.bottom));
      }
    });

    testWidgets('a card is its word alone: the article stands over the group, '
        'not on each of them again', (tester) async {
      await open(tester);
      expect(find.byType(ArticleChip), findsNothing);
      for (final article in ['der', 'die', 'das']) {
        expect(find.text(article), findsOneWidget);
      }
      for (final (_, words) in groups) {
        for (final word in words) {
          expect(
            find.descendant(of: cardOfWord(word), matching: find.byType(Text)),
            findsOneWidget,
            reason: word,
          );
        }
      }
      // Nothing of its meaning until it's opened.
      expect(find.text('pretzel'), findsNothing);
      // Opened, the word has its article beside it: that is how it is learned.
      await tester.tap(find.text('Brezel'));
      await tester.pump();
      await frames(tester, 900);
      expect(
        tester.widget<ArticleChip>(find.byType(ArticleChip)).article,
        'die',
      );
    });

    testWidgets('a screen reader hears each word with its article, group by '
        'group', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      final heard = [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          node.label,
      ];
      expect(heard, [
        'Wörter',
        WordsStepView.hint,
        'der',
        'der Kuchen',
        'die',
        'die Brezel',
        'die Tüte',
        'das',
        'das Brot',
        'das Brötchen',
        'das Stück',
        WordsStepView.others,
        'bezahlen',
        'Ich hätte gern',
        'Weiter',
      ]);
      handle.dispose();
    });

    test('the groups, in their order', () {
      final items = [for (final w in words.words) PlateItem.ofWord(w)];
      final groups = WordsStepView.groupsOf(items);
      expect([for (final g in groups) g.article], ['der', 'die', 'das', null]);
      expect([for (final g in groups) g.items.length], [1, 2, 3, 2]);
    });

    testWidgets('at large text the groups stand one under the other, and the '
        'page scrolls', (tester) async {
      await open(tester, help: true, textScale: 2);
      expect(find.text(WordsStepView.hintEn), findsOneWidget);
      expect(tester.takeException(), isNull);
      var bottom = 0.0;
      for (final (head, words) in groups) {
        final over = tester.getRect(find.text(head));
        expect(over.top, greaterThanOrEqualTo(bottom), reason: head);
        for (final word in words) {
          expect(
            cardRect(tester, word).top,
            greaterThanOrEqualTo(over.bottom),
            reason: word,
          );
          bottom = math.max(bottom, cardRect(tester, word).bottom);
        }
      }
      // The last one is beyond the window, and can be reached.
      final last = cardOfWord('Ich hätte gern');
      expect(last.hitTestable(), findsNothing);
      await tester.ensureVisible(last);
      await tester.pump();
      expect(last.hitTestable(), findsOneWidget);
      // It grows from where it is now, and goes back there.
      final before = tester.getRect(last);
      await tester.tap(last);
      await tester.pump();
      await frames(tester, 900);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await frames(tester, 900);
      expect(tester.getRect(last), before);
    });

    testWidgets('a tap grows the tile into its plate; the meaning comes after '
        'a beat, with the plural', (tester) async {
      await open(tester);
      final tile = tester.getRect(find.text('Brezel'));
      await tester.tap(find.text('Brezel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      // On its way: bigger than the tile, smaller than the plate.
      final plate = find.byType(FocusPlate);
      await frames(tester, FocusPlate.grow.inMilliseconds);
      expect(plate, findsOneWidget);
      expect(tester.getRect(plate).width, greaterThan(tile.width * 1.5));
      // Not yet what it means: the learner guesses first.
      final meaning = find.text('pretzel');
      double shown() => tester
          .widget<FadeTransition>(
            find
                .ancestor(of: meaning, matching: find.byType(FadeTransition))
                .first,
          )
          .opacity
          .value;
      expect(shown(), 0);
      await frames(tester, 2400);
      expect(shown(), 1);
      expect(find.text('Plural: die Brezeln'), findsOneWidget);
    });

    testWidgets('‹ › step to the neighbouring word without closing', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Brezel'));
      await tester.pump();
      await frames(tester, 900);
      expect(find.text('2 von 8'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pump();
      await frames(tester, 600);
      expect(find.text('3 von 8'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(FocusPlate),
          matching: find.text('Tüte'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pump();
      await frames(tester, 600);
      expect(find.text('2 von 8'), findsOneWidget);
      // At the ends: no further.
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pump();
      await frames(tester, 600);
      expect(find.text('1 von 8'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.chevron_left_rounded),
            )
            .onPressed,
        isNull,
      );
    });

    for (final (how, close)
        in <(String, Future<void> Function(WidgetTester, StepCues))>[
          ('×', (t, _) => t.tap(find.byIcon(Icons.close_rounded))),
          ('a tap outside', (t, _) => t.tapAt(const Offset(8, 400))),
          (
            'a swipe down',
            (t, _) =>
                t.fling(find.byType(FocusPlate), const Offset(0, 300), 1200),
          ),
          ('back', (t, cues) async => expect(cues.back!.pop(), isTrue)),
        ]) {
      testWidgets('$how shrinks it back into its tile', (tester) async {
        final run = await open(tester, back: InnerBack());
        await tester.tap(find.text('Brezel'));
        await tester.pump();
        await frames(tester, 900);
        expect(find.byType(FocusPlate), findsOneWidget);
        await close(tester, run.cues);
        await tester.pump();
        await frames(tester, 700);
        expect(find.byType(FocusPlate), findsNothing);
        expect(run.cues.back!.pop(), isFalse); // nothing open now
      });
    }

    // (No "Merken" since 2026-12-17. This was "its bookmark is Merken: kept
    // as on Fertig" and "a kept word shows as kept on its plate".)
    testWidgets('a plate has "×" and ‹ ›, and nothing to keep', (tester) async {
      await open(tester);
      await tester.tap(find.text('Brezel'));
      await tester.pump();
      await frames(tester, 900);
      final plate = find.byType(FocusPlate);
      expect(plate, findsOneWidget);
      expect(find.byIcon(Icons.bookmark_border_rounded), findsNothing);
      expect(find.byIcon(Icons.bookmark_rounded), findsNothing);
      expect(
        tester
            .widgetList<IconButton>(
              find.descendant(of: plate, matching: find.byType(IconButton)),
            )
            .map((b) => (b.icon as Icon).icon),
        [
          Icons.close_rounded,
          Icons.chevron_left_rounded,
          Icons.chevron_right_rounded,
        ],
      );
    });

    testWidgets('a verb shows the dialogue\'s line that uses it', (
      tester,
    ) async {
      await open(tester);
      final item = PlateItem.ofWord(
        words.words.firstWhere((w) => w.de == 'bezahlen'),
      );
      await tester.tap(find.text('bezahlen'));
      await tester.pump();
      await frames(tester, 2600);
      expect(find.text('to pay'), findsOneWidget);
      if (item.example case final example?) {
        expect(find.text('„$example“'), findsOneWidget);
      }
    });

    testWidgets('with reduce motion: no growth, nothing drawn in, all there at '
        'once', (tester) async {
      await open(tester, reduceMotion: true);
      await tester.tap(find.text('Kuchen'));
      await tester.pump();
      expect(find.byType(FocusPlate), findsOneWidget);
      expect(
        tester
            .widget<FadeTransition>(
              find
                  .ancestor(
                    of: find.text('cake'),
                    matching: find.byType(FadeTransition),
                  )
                  .first,
            )
            .opacity
            .value,
        1,
      );
    });

    testWidgets('picture before translation: the drawing draws itself, then '
        'the meaning fades in', (tester) async {
      await open(tester);
      await tester.tap(find.text('Brezel'));
      await tester.pump();
      await frames(tester, FocusPlate.grow.inMilliseconds + 50);
      final drawing = find.descendant(
        of: find.byType(FocusPlate),
        matching: find.byType(WordDrawingView),
      );
      expect(drawing, findsOneWidget);
      double drawn() => tester.widget<WordDrawingView>(drawing).progress.value;
      double meaning() => tester
          .widget<FadeTransition>(
            find
                .ancestor(
                  of: find.text('pretzel'),
                  matching: find.byType(FadeTransition),
                )
                .first,
          )
          .opacity
          .value;
      final time = WordDrawings.drawTime('pretzel').inMilliseconds;
      await frames(tester, time ~/ 2);
      expect(drawn(), inExclusiveRange(0, 1));
      expect(meaning(), 0);
      await frames(tester, time ~/ 2 + 50);
      expect(drawn(), 1);
      await frames(tester, FocusPlate.beat.inMilliseconds + 600);
      expect(meaning(), 1);
    });

    testWidgets('an opened word keeps its finished drawing on its card, over '
        'the word; nothing else moves', (tester) async {
      await open(tester);
      WordTile tile(String word) =>
          tester.widget<WordTile>(cardOfWord(word).first);
      Finder drawing(String word) => find.descendant(
        of: cardOfWord(word),
        matching: find.byType(WordDrawingView),
      );
      final before = {
        for (final (_, words) in groups)
          for (final word in words) word: cardRect(tester, word),
      };
      expect(tile('Brezel').opened, isFalse);
      expect(drawing('Brezel'), findsNothing);
      await tester.tap(find.text('Brezel'));
      await tester.pump();
      await frames(tester, 900);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await frames(tester, 800);
      expect(tile('Brezel').opened, isTrue);
      expect(drawing('Brezel'), findsOneWidget);
      expect(
        tester.getRect(drawing('Brezel')).bottom,
        lessThanOrEqualTo(tester.getRect(find.text('Brezel')).top),
      );
      expect(tester.getRect(drawing('Brezel')).height, greaterThan(20));
      expect({
        for (final word in before.keys) word: cardRect(tester, word),
      }, before);
    });

    testWidgets('every word opened: the groups\' lights answer, one after the '
        'other, once', (tester) async {
      await open(tester);
      final lights =
          tester
                  .widget<CustomPaint>(
                    find.byWidgetPredicate(
                      (w) => w is CustomPaint && w.painter is GroupLights,
                    ),
                  )
                  .painter!
              as GroupLights;
      List<double> bright() => [
        for (var g = 0; g < 4; g++) lights.brightness(g),
      ];
      // At rest: der, die and das have theirs, the verbs none.
      final rest = [1, 1, 1, 0].map((b) => closeTo(b, 1e-6)).toList();
      expect(bright(), rest);
      // The first word, then on through all of them on the plate.
      await tester.tap(find.text('Kuchen'));
      await tester.pump();
      await frames(tester, 900);
      for (var i = 1; i < words.words.length; i++) {
        await tester.tap(find.byIcon(Icons.chevron_right_rounded));
        await tester.pump();
        await frames(tester, 300);
      }
      expect(bright(), rest); // not under the plate
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      final most = [1.0, 1.0, 1.0, 0.0], when = [0, 0, 0, 0];
      for (var t = 0; t < 2600; t += 20) {
        await tester.pump(const Duration(milliseconds: 20));
        for (final (g, b) in bright().indexed) {
          if (b <= most[g]) continue;
          most[g] = b;
          when[g] = t;
        }
      }
      expect(most, [
        greaterThan(1.9),
        greaterThan(1.9),
        greaterThan(1.9),
        greaterThan(0.9),
      ]);
      expect(when, orderedEquals([...when]..sort()));
      expect(when.toSet(), hasLength(4));
      expect(bright(), rest);
      // Again on the plate and back: no second one.
      await tester.tap(find.text('Kuchen'));
      await tester.pump();
      await frames(tester, 900);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      for (var t = 0; t < 1200; t += 50) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(bright(), rest);
      }
    });

    testWidgets('the way on comes once the words lie in their groups; the step '
        'never goes on by itself, and not while a plate is open', (
      tester,
    ) async {
      final run = await open(tester);
      expect(wayOn(), findsOneWidget);
      // Opening every word and closing the plate doesn't go on by itself.
      await tester.tap(find.text('Kuchen'));
      await tester.pump();
      await frames(tester, 900);
      // Under the open plate: no way to it.
      expect(wayOn(), findsNothing);
      for (var i = 1; i < words.words.length; i++) {
        await tester.tap(find.byIcon(Icons.chevron_right_rounded));
        await tester.pump();
        await frames(tester, 300);
      }
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await frames(tester, 2400);
      expect(run.nexts, isEmpty);
      await tester.tap(weiter());
      await tester.pump();
      expect(run.nexts, hasLength(1));
    });
  });

  group('Fertig', () {
    // (No `kept:` / `onKeep:` since 2026-12-17: there is no "Merken".)
    Future<({List<String> taps})> open(
      WidgetTester tester, {
      int correct = 11,
      TopicProgress? before,
      bool reduceMotion = false,
      bool help = false,
    }) async {
      final taps = <String>[];
      await show(
        tester,
        page(
          FinishView(
            detail: detail,
            correct: correct,
            total: 14,
            help: help,
            before: before,
            onAgain: () => taps.add('again'),
            onClose: () => taps.add('close'),
          ),
        ),
        reduceMotion: reduceMotion,
      );
      return (taps: taps);
    }

    ScoreRing ring(WidgetTester tester) =>
        tester.widget<ScoreRing>(find.byType(ScoreRing));

    testWidgets('the ring fills to the score, then lands with a light tap', (
      tester,
    ) async {
      final haptics = recordHaptics(tester);
      await open(tester, correct: 11);
      await frames(tester, 400);
      expect(ring(tester).landed, isFalse);
      await frames(tester, 600);
      final filling = ring(tester).filled!.value;
      expect(filling, greaterThan(0));
      expect(filling, lessThan(11));
      await frames(tester, FinishView.fillTime(11).inMilliseconds);
      expect(ring(tester).landed, isTrue);
      expect(ring(tester).filled!.value, 11);
      expect(
        haptics.where((h) => h == 'HapticFeedbackType.lightImpact'),
        hasLength(1),
      );
      expect(find.text('11'), findsOneWidget);
      expect(find.text('von 14'), findsOneWidget);
      await frames(tester, 1000);
    });

    testWidgets('with reduce motion it is all there at once, no tap', (
      tester,
    ) async {
      final haptics = recordHaptics(tester);
      await open(tester, correct: 9, reduceMotion: true);
      expect(ring(tester).landed, isTrue);
      expect(ring(tester).filled!.value, 9);
      await frames(tester, 2000);
      expect(haptics, isEmpty);
    });

    testWidgets('against the best: nothing the first time, a new best, or the '
        'best so far', (tester) async {
      const best = TopicProgress(
        bestCorrect: 12,
        bestTotal: 14,
        lastCorrect: 12,
        lastTotal: 14,
        timesDone: 1,
      );
      await open(tester, correct: 13, before: best, reduceMotion: true);
      expect(find.text('Neues bestes Ergebnis'), findsOneWidget);
      await open(tester, correct: 9, before: best, reduceMotion: true);
      expect(find.text('Bestes Ergebnis: 12 von 14'), findsOneWidget);
      await open(tester, correct: 9, reduceMotion: true);
      expect(find.textContaining('Bestes Ergebnis'), findsNothing);
      expect(find.text('Neues bestes Ergebnis'), findsNothing);
    });

    // (No "Merken" since 2026-12-17: a finished topic's words go into the
    // notebook by themselves. This was "Merken keeps a word; a kept one says
    // so and keeps quiet".)
    testWidgets('the topic\'s words: article, word and meaning, nothing to '
        'keep', (tester) async {
      await open(tester, reduceMotion: true, help: true);
      expect(find.text('Wörter aus diesem Thema'), findsOneWidget);
      expect(find.text('Words from this topic'), findsOneWidget);
      final list = find.byType(ListView);
      for (final word in words.words) {
        await tester.dragUntilVisible(
          find.text(word.de),
          list,
          const Offset(0, -120),
        );
        final row = find.ancestor(
          of: find.text(word.de),
          matching: find.byType(NotebookCard),
        );
        expect(row, findsOneWidget);
        expect(
          find.descendant(of: row, matching: find.text(word.en)),
          findsOneWidget,
        );
        final chip = find.descendant(
          of: row,
          matching: find.byType(ArticleChip),
        );
        if (word.article case final article?) {
          expect(tester.widget<ArticleChip>(chip).article, article);
        } else {
          expect(chip, findsNothing);
        }
        // A row is no button: nothing in it to tap.
        for (final button in [TextButton, IconButton]) {
          expect(
            find.descendant(of: row, matching: find.byType(button)),
            findsNothing,
          );
        }
        expect(tester.widget<NotebookCard>(row).onTap, isNull);
      }
      expect(find.text('Merken'), findsNothing);
      expect(find.text('Gemerkt'), findsNothing);
      expect(find.byIcon(Icons.bookmark_border_rounded), findsNothing);
      expect(find.byIcon(Icons.bookmark_rounded), findsNothing);
    });

    testWidgets('"Nochmal" and "Fertig"', (tester) async {
      final run = await open(tester, reduceMotion: true, help: true);
      expect(find.text('11 of 14 right'), findsOneWidget);
      await tester.tap(find.text('Nochmal'));
      await tester.tap(find.byType(ContinueButton));
      expect(run.taps, ['again', 'close']);
    });
  });
}
