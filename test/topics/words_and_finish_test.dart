import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/score_ring.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';
import 'package:german_tutor_mobile/widgets/light.dart';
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
      await frames(tester, 1000);
      return (nexts: nexts, cues: cues);
    }

    /// The tiles' words, as the page reads: row by row, left to right.
    List<String> reading(WidgetTester tester) {
      final tiles = tester.widgetList<WordTile>(find.byType(WordTile)).toList()
        ..sort((a, b) {
          final ra = tester.getRect(find.byWidget(a));
          final rb = tester.getRect(find.byWidget(b));
          final row = (ra.top - rb.top).abs() < 4
              ? 0
              : ra.top.compareTo(rb.top);
          return row != 0 ? row : ra.left.compareTo(rb.left);
        });
      return [for (final t in tiles) t.item.lemma];
    }

    testWidgets('nouns grouped by their article (der, die, das), each under '
        'its chip, then Verben & Sätze; read row by row', (tester) async {
      await open(tester);
      expect(reading(tester), [
        'Kuchen', // der
        'Brezel', 'Tüte', // die
        'Brot', 'Brötchen', 'Stück', // das
        'bezahlen', 'Ich hätte gern', // Verben & Sätze
      ]);
      // The group chips: one per article, each above its own.
      for (final (article, first) in [
        ('der', 'Kuchen'),
        ('die', 'Brezel'),
        ('das', 'Brot'),
      ]) {
        final chip = find.byWidgetPredicate(
          (w) =>
              w is ArticleChip &&
              w.article == article &&
              find
                  .ancestor(
                    of: find.byWidget(w),
                    matching: find.byType(WordTile),
                  )
                  .evaluate()
                  .isEmpty,
        );
        expect(chip, findsOneWidget);
        expect(
          tester.getRect(chip).bottom,
          lessThan(tester.getRect(find.text(first)).top),
        );
      }
      expect(find.text(WordsStepView.others), findsOneWidget);
      expect(
        tester.getRect(find.text(WordsStepView.others)).bottom,
        lessThan(tester.getRect(find.text('bezahlen')).top),
      );
    });

    testWidgets('a tile is the word and its article chip, text first', (
      tester,
    ) async {
      await open(tester);
      final brezel = find.ancestor(
        of: find.text('Brezel'),
        matching: find.byType(WordTile),
      );
      expect(
        tester
            .widget<ArticleChip>(
              find.descendant(of: brezel, matching: find.byType(ArticleChip)),
            )
            .article,
        'die',
      );
      // Nothing of its meaning until it's opened.
      expect(find.text('pretzel'), findsNothing);
    });

    test('the groups, in their order', () {
      final items = [for (final w in words.words) PlateItem.ofWord(w)];
      final groups = WordsStepView.groupsOf(items);
      expect([for (final g in groups) g.article], ['der', 'die', 'das', null]);
      expect([for (final g in groups) g.items.length], [1, 2, 3, 2]);
    });

    testWidgets('two columns, read row by row; one column at large text', (
      tester,
    ) async {
      await open(tester);
      final a = tester.getRect(find.text('Brot'));
      final b = tester.getRect(find.text('Brötchen'));
      expect((a.top - b.top).abs(), lessThan(4)); // one row
      expect(b.left, greaterThan(a.right));
      await open(tester, help: true, textScale: 2);
      expect(find.text(WordsStepView.hintEn), findsOneWidget);
      expect(tester.takeException(), isNull);
      final c = tester.getRect(find.text('Brot'));
      final d = tester.getRect(find.text('Brötchen'));
      expect(d.top, greaterThan(c.bottom)); // one under the other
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

    testWidgets('an opened word keeps its finished drawing in its tile\'s '
        'corner', (tester) async {
      await open(tester);
      WordTile tile(String word) => tester.widget<WordTile>(
        find
            .ancestor(of: find.text(word), matching: find.byType(WordTile))
            .first,
      );
      expect(tile('Brezel').opened, isFalse);
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Brezel'),
            matching: find.byType(WordTile),
          ),
          matching: find.byType(WordDrawingView),
        ),
        findsNothing,
      );
      await tester.tap(find.text('Brezel'));
      await tester.pump();
      await frames(tester, 900);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await frames(tester, 800);
      expect(tile('Brezel').opened, isTrue);
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Brezel'),
            matching: find.byType(WordTile),
          ),
          matching: find.byType(WordDrawingView),
        ),
        findsOneWidget,
      );
    });

    testWidgets('every word opened: one ring of light passes over the grid, '
        'once', (tester) async {
      await open(tester);
      double light() =>
          (tester
                      .widget<CustomPaint>(
                        find.byWidgetPredicate(
                          (w) =>
                              w is CustomPaint && w.painter is LightWavePainter,
                        ),
                      )
                      .painter!
                  as LightWavePainter)
              .progress
              .value;
      // The first word, then on through all of them on the plate.
      await tester.tap(find.text('Kuchen'));
      await tester.pump();
      await frames(tester, 900);
      for (var i = 1; i < words.words.length; i++) {
        await tester.tap(find.byIcon(Icons.chevron_right_rounded));
        await tester.pump();
        await frames(tester, 300);
      }
      expect(light(), 0); // not under the plate
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await frames(tester, 900);
      expect(light(), greaterThan(0));
      await frames(tester, 2000);
      expect(light(), 1); // passed
      // Again on the plate and back: no second one.
      await tester.tap(find.text('Kuchen'));
      await tester.pump();
      await frames(tester, 900);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await frames(tester, 900);
      expect(light(), 1);
    });

    // ("Weiter" is back since 2026-12-18, when the steps stopped following
    // a finger; from 2026-12-17 the learner swiped on. This was 'no
    // "Weiter": the step itself never goes on'.)
    testWidgets('"Weiter" goes on at any time, there from the start; the '
        'step never goes on by itself, and not while a plate is open', (
      tester,
    ) async {
      final run = await open(tester);
      expect(find.byType(ContinueButton).hitTestable(), findsOneWidget);
      // Opening every word and closing the plate doesn't go on by itself.
      await tester.tap(find.text('Kuchen'));
      await tester.pump();
      await frames(tester, 900);
      // Under the open plate: no way to it.
      expect(find.byType(ContinueButton).hitTestable(), findsNothing);
      for (var i = 1; i < words.words.length; i++) {
        await tester.tap(find.byIcon(Icons.chevron_right_rounded));
        await tester.pump();
        await frames(tester, 300);
      }
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await frames(tester, 2400);
      expect(run.nexts, isEmpty);
      await tester.tap(find.byType(ContinueButton));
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
