import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/score_ring.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';

import 'topic_harness.dart';

void main() {
  final detail = detailOf('baecker');
  final words = detail.steps.first as WordsStep;

  group('Wörter', () {
    Future<List<int>> open(
      WidgetTester tester, {
      bool reduceMotion = false,
      bool help = false,
      double textScale = 1,
    }) async {
      final done = <int>[];
      await show(
        tester,
        page(WordsStepView(step: words, help: help, onDone: () => done.add(1))),
        reduceMotion: reduceMotion,
        textScale: textScale,
      );
      await frames(tester, 1000);
      return done;
    }

    /// Whether [text] shows (each side of a card is always laid out).
    bool shows(WidgetTester tester, String text) => tester
        .widget<Visibility>(
          find
              .ancestor(of: find.text(text), matching: find.byType(Visibility))
              .first,
        )
        .visible;

    testWidgets('each word with its article in the notebook\'s colour', (
      tester,
    ) async {
      await open(tester);
      expect(find.byType(WordCard), findsNWidgets(8));
      expect(find.byType(ArticleChip), findsNWidgets(6)); // the six nouns
      final brezel = find.ancestor(
        of: find.text('Brezel'),
        matching: find.byType(WordCard),
      );
      expect(
        tester
            .widget<ArticleChip>(
              find.descendant(of: brezel, matching: find.byType(ArticleChip)),
            )
            .article,
        'die',
      );
    });

    testWidgets('a tap turns a card over to what it means, another back', (
      tester,
    ) async {
      await open(tester);
      expect(shows(tester, 'Brezel'), isTrue);
      expect(shows(tester, 'pretzel'), isFalse);
      await tester.tap(find.text('Brezel'));
      await tester.pump();
      await frames(tester, 600);
      expect(shows(tester, 'pretzel'), isTrue);
      expect(shows(tester, 'Plural: die Brezeln'), isTrue);
      expect(shows(tester, 'Brezel'), isFalse);
      await tester.tap(find.text('pretzel'));
      await tester.pump();
      await frames(tester, 600);
      expect(shows(tester, 'Brezel'), isTrue);
    });

    testWidgets('with reduce motion it turns at once', (tester) async {
      await open(tester, reduceMotion: true);
      await tester.tap(find.text('Kuchen'));
      await tester.pump();
      expect(shows(tester, 'cake'), isTrue);
    });

    testWidgets('"Weiter" goes on, turned or not', (tester) async {
      final done = await open(tester);
      await tester.tap(find.byType(ContinueButton));
      expect(done, [1]);
    });

    testWidgets('English hint for A0–A1; large text in one column', (
      tester,
    ) async {
      await open(tester, help: true, textScale: 2);
      expect(find.text(WordsStepView.hintEn), findsOneWidget);
      expect(tester.takeException(), isNull);
      final first = tester.getRect(find.byType(WordCard).first);
      final second = tester.getRect(find.byType(WordCard).at(1));
      expect(second.top, greaterThan(first.bottom)); // one under the other
    });
  });

  group('Fertig', () {
    Future<({List<String> kept, List<String> taps})> open(
      WidgetTester tester, {
      int correct = 11,
      TopicProgress? before,
      Set<String> kept = const {},
      bool reduceMotion = false,
      bool help = false,
    }) async {
      final keeps = <String>[];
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
            kept: kept.contains,
            onKeep: keeps.add,
            onAgain: () => taps.add('again'),
            onClose: () => taps.add('close'),
          ),
        ),
        reduceMotion: reduceMotion,
      );
      return (kept: keeps, taps: taps);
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

    testWidgets('Merken keeps a word; a kept one says so and keeps quiet', (
      tester,
    ) async {
      final run = await open(tester, kept: {'Brot'}, reduceMotion: true);
      expect(find.text('Gemerkt'), findsOneWidget); // Brot
      final merken = find.widgetWithText(TextButton, 'Merken');
      expect(merken, findsWidgets);
      await tester.tap(merken.first); // Brötchen
      expect(run.kept, ['Brötchen']);
      await tester.tap(find.widgetWithText(TextButton, 'Gemerkt'));
      expect(run.kept, ['Brötchen']);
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
