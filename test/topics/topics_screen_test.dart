import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_api.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/topics/dialogue_view.dart';
import 'package:german_tutor_mobile/widgets/topics/exercise_view.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/match_view.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';
import 'package:german_tutor_mobile/widgets/topics/training_view.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';

import 'fake_topics.dart';
import 'topic_harness.dart';

class _Page {
  _Page(this.source, this.store, this.closed);

  final FakeTopics source;
  final TopicStore store;
  final List<int> closed;
}

Future<_Page> _open(
  WidgetTester tester, {
  FakeTopics? source,
  ThemeData? theme,
  double textScale = 1,
  bool reduceMotion = false,
  int firstStep = 0,
  CefrLevel? level,
}) async {
  final fake = source ?? FakeTopics();
  final store = TopicStore(fake, ownerId: 'mia');
  addTearDown(store.dispose);
  final closed = <int>[];
  await show(
    tester,
    TopicsScreen(
      store: store,
      onClose: () => closed.add(1),
      random: math.Random(1),
      firstStep: firstStep,
      level: level,
    ),
    theme: theme,
    textScale: textScale,
    reduceMotion: reduceMotion,
  );
  await frames(tester, 2000); // the list, the drawings
  return _Page(fake, store, closed);
}

Future<void> _openTopic(WidgetTester tester, String title) async {
  // At large text the list scrolls.
  await tester.ensureVisible(find.text(title));
  await tester.pump();
  await tester.tap(find.text(title));
  await tester.pump();
  await frames(tester, 1200);
}

/// Answers [step] as the learner would, right or (at [wrong]) not.
Future<void> _answer(
  WidgetTester tester,
  TopicStep step, {
  bool wrong = false,
}) {
  Future<void> tap(Finder finder) async {
    await tester.tap(finder.hitTestable().first);
    await tester.pump();
  }

  /// [finder] scrolled into view (a long text, many points), then tapped.
  Future<void> reach(Finder finder) async {
    await tester.ensureVisible(finder.last);
    await tester.pump();
    await frames(tester, 100);
    await tap(finder);
  }

  Future<void> until(Finder finder) async {
    for (var t = 0; t < 10000; t += 50) {
      if (finder.hitTestable().evaluate().isNotEmpty) {
        await frames(tester, 400);
        return;
      }
      await tester.pump(const Duration(milliseconds: 50));
    }
    fail('never came: $finder');
  }

  return switch (step) {
    // (The way on is there once the words have found their groups.)
    WordsStep() || ExpressionsStep() => () async {
      await until(wayOn());
      await tap(wayOn());
    }(),
    DialogueStep(:final lines) => () async {
      for (final line in lines.where((l) => l.asks)) {
        final pick = line.choices![wrong ? 1 : 0].de;
        await until(replyOf(pick));
        await tap(replyOf(pick));
      }
      await until(wayOn());
      await tap(wayOn());
    }(),
    GapStep(:final options, :final note) => () async {
      await tap(cardOf(options[wrong ? 1 : 0]));
      await frames(tester, 1800);
      // A note to read: the page waits even after a right answer.
      if (wrong || note != null) await tap(wayOn());
    }(),
    ArticleStep(:final article) => () async {
      await tap(
        cardOf(
          wrong
              ? ExerciseStepView.articles.firstWhere((a) => a != article)
              : article,
        ),
      );
      await frames(tester, 1800);
      if (wrong) await tap(wayOn());
    }(),
    // (A grammar card asks these; no topic has them.)
    SortStep() ||
    EndingsStep() ||
    ChangeStep() ||
    PlaceStep() => throw StateError('no step of a topic: $step'),
    BuildStep(:final tiles, :final note) => () async {
      for (final tile in wrong ? tiles.reversed : tiles) {
        await tap(cardOf(tile));
        await frames(tester, 300);
      }
      await tap(pruefen());
      await frames(tester, 2600);
      if (wrong || note != null) await tap(wayOn());
    }(),
    MatchStep(:final pairs) => () async {
      for (final (i, p) in pairs.indexed) {
        await tap(replyOf(p.de));
        await tap(replyOf(wrong && i == 0 ? pairs[1].en : p.en));
        await frames(tester, wrong && i == 0 ? 1800 : 900);
      }
      await frames(tester, 1400);
      if (wrong) await tap(wayOn());
    }(),
    ReadingStep(:final asked) => () async {
      for (final q in asked) {
        await frames(tester, 1500);
        await reach(replyOf(q.options[wrong ? 1 : 0]));
        await frames(tester, 400);
      }
      await frames(tester, 1200);
      await reach(wayOn());
    }(),
    ChoiceStep(:final options, :final note) => () async {
      await reach(replyOf(options[wrong ? 1 : 0]));
      await frames(tester, 1800);
      if (wrong || note != null) await tap(wayOn());
    }(),
    // The listening steps (2026-12-17) need their sound: none here.
    ListenStep() ||
    HearPickStep() ||
    HearWordStep() ||
    HearBuildStep() => fail('a listening step without its sound: $step'),
    // (Nor has it the grammar cards: test/grammar, test/course.)
    GrammarStep() => fail('a Grammatik without its card: $step'),
    ArgueStep(:final sides, :final points) => () async {
      String de(String id) => points.firstWhere((p) => p.id == id).de;
      final mine = sides.first.points;
      if (wrong) await reach(replyOf(de(sides.last.points.first)));
      for (final id in mine) {
        await reach(replyOf(de(id)));
        await frames(tester, 200);
      }
      await frames(tester, 1400);
      for (final side in sides) {
        final reasons = side.points.where((id) => id != side.conclusion);
        final order = wrong
            ? [side.conclusion, ...reasons]
            : [...reasons, side.conclusion];
        for (final id in order) {
          await reach(replyOf(de(id)));
          await frames(tester, 250);
        }
        await frames(tester, 2600);
      }
      await until(wayOn());
      await tap(wayOn());
    }(),
  }.then((_) => frames(tester, 800));
}

void main() {
  // (The polish of 2026-12-17: a finished topic shows a check in its card's
  // corner, no ring and no "11/14" any more.)
  testWidgets('their own level\'s topics, each with its drawing, level and '
      'minutes; a finished one with its check, no score', (tester) async {
    final source = FakeTopics()
      ..progress['wochenende'] = progressJson(11, 9, times: 2);
    await _open(tester, source: source);
    final own = topicsAt('A1');
    final label = tester.getRect(
      find.text(TopicsScreen.ownLevel(TopicLevel.a1)),
    );
    for (final t in own) {
      expect(find.text(t['title_de'] as String), findsOneWidget);
      expect(
        tester.getRect(find.text(t['title_de'] as String)).top,
        greaterThan(label.bottom),
      );
    }
    expect(find.text('A1 · 4 Min.'), findsNWidgets(own.length));
    expect(find.text('11/14'), findsNothing);
    expect(find.textContaining(RegExp(r'\d+\s*/\s*\d+')), findsNothing);
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('Dein Wochenende'),
          matching: find.byType(TopicCard),
        ),
        matching: find.byType(TopicCheck),
      ),
      findsOneWidget,
    );
    expect(find.byType(TopicCheck), findsOneWidget);
    // Loose, not a grid: the right column sits lower.
    Rect card(String title) => tester.getRect(
      find.ancestor(of: find.text(title), matching: find.byType(TopicCard)),
    );
    final left = card(own[0]['title_de'] as String);
    final right = card(own[1]['title_de'] as String);
    expect(right.left, greaterThan(left.right));
    expect(right.top, greaterThan(left.top + 20));
  });

  testWidgets('a card opens into its training, the drawing carried to its '
      'head; "×" shrinks it back', (tester) async {
    await _open(tester);
    final card = tester.getRect(find.byType(TopicCard).first);
    await tester.tap(find.text('Beim Bäcker'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    // On its way: a card bigger than the card, smaller than the page.
    final growing = find.byWidgetPredicate(
      (w) => w is Positioned && w.child is IgnorePointer,
    );
    expect(growing, findsWidgets);
    await frames(tester, 1000);
    expect(find.byType(TrainingView), findsOneWidget);
    expect(find.byType(WordsStepView), findsOneWidget);
    expect(
      tester.widget<TrainingView>(find.byType(TrainingView)).showDrawing,
      isTrue,
    );
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    await frames(tester, 800);
    expect(find.byType(TrainingView), findsNothing);
    expect(tester.getRect(find.byType(TopicCard).first), card);
  });

  // (Am Bahnhof and Beim Arzt are A2 topics: the page shows the learner's
  // own level alone since 2026-12-17, so these learners are at A2.)
  testWidgets('with reduce motion it opens and closes at once', (tester) async {
    await _open(tester, reduceMotion: true, level: CefrLevel.a2);
    await tester.ensureVisible(find.text('Am Bahnhof'));
    await tester.pump();
    await tester.tap(find.text('Am Bahnhof'));
    await tester.pump();
    expect(find.byType(TrainingView), findsOneWidget);
    expect(find.byType(WordsStepView), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    await tester.pump();
    expect(find.byType(TrainingView), findsNothing);
  });

  testWidgets('back closes an open training first, then leaves the page', (
    tester,
  ) async {
    final page = await _open(tester, level: CefrLevel.a2);
    await _openTopic(tester, 'Beim Arzt');
    await tester.binding.handlePopRoute();
    await frames(tester, 800);
    expect(find.byType(TrainingView), findsNothing);
    expect(page.closed, isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(page.closed, [1]);
  });

  testWidgets('back with a word\'s plate open: the plate closes first, then '
      'the training, then the page', (tester) async {
    final page = await _open(tester);
    await _openTopic(tester, 'Beim Bäcker');
    // (The first topic this learner opens: the next step peeks in once
    // about now, 2026-12-17. The tap comes after it has settled back.)
    await frames(tester, 2000);
    await tester.tap(find.text('Brezel'));
    await tester.pump();
    await frames(tester, 900);
    expect(find.byType(FocusPlate), findsOneWidget);
    await tester.binding.handlePopRoute();
    await frames(tester, 800);
    expect(find.byType(FocusPlate), findsNothing);
    expect(find.byType(WordsStepView), findsOneWidget);
    await tester.binding.handlePopRoute();
    await frames(tester, 800);
    expect(find.byType(TrainingView), findsNothing);
    expect(page.closed, isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(page.closed, [1]);
  });

  testWidgets('the arrow leaves the page', (tester) async {
    final page = await _open(tester);
    await tester.tap(find.byTooltip('Zurück'));
    expect(page.closed, [1]);
  });

  // (2026-12-17: back on the list the card shows its check, not "14/14".)
  testWidgets('a whole training, all right: 14 of 14, sent once; the card '
      'gets its check', (tester) async {
    final page = await _open(tester);
    final detail = page.store.detailOf('baecker')!;
    await _openTopic(tester, 'Beim Bäcker');
    for (final step in detail.steps) {
      await _answer(tester, step);
    }
    expect(find.byType(FinishView), findsOneWidget);
    await frames(tester, 3000);
    expect(find.text('14'), findsOneWidget);
    expect(page.source.finished, [('baecker', 14, 14)]);
    await tester.tap(find.byType(ContinueButton));
    await tester.pump();
    await frames(tester, 900);
    expect(find.byType(TrainingView), findsNothing);
    expect(find.text('14/14'), findsNothing);
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('Beim Bäcker'),
          matching: find.byType(TopicCard),
        ),
        matching: find.byType(TopicCheck),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a whole preparation for a conversation (B1), all right: read, '
      'the expressions, the exercises, both sides argued; sent once', (
    tester,
  ) async {
    final page = await _open(tester, level: CefrLevel.b1);
    final detail = page.store.detailOf('homeoffice')!;
    await _openTopic(tester, detail.topic.titleDe);
    for (final step in detail.steps) {
      await _answer(tester, step);
    }
    expect(find.byType(FinishView), findsOneWidget);
    await frames(tester, 3000);
    expect(page.source.finished, [
      ('homeoffice', detail.questions, detail.questions),
    ]);
    expect(find.text('Ausdrücke aus diesem Thema'), findsOneWidget);
  });

  // SKIPPED, see the report of 2026-12-17: nothing in lib/ says a
  // preparation's stations are done (TopicStore.stationDone has no caller),
  // so a preparation done in the app, every step of it, is never
  // `Topic.finished` and its card gets no check.
  testWidgets('a whole preparation, every step done: its card gets its check', (
    tester,
  ) async {
    final page = await _open(tester, level: CefrLevel.b1);
    final detail = page.store.detailOf('homeoffice')!;
    await _openTopic(tester, detail.topic.titleDe);
    for (final step in detail.steps) {
      await _answer(tester, step);
    }
    await frames(tester, 3000);
    expect(page.source.finished, [
      ('homeoffice', detail.questions, detail.questions),
    ]);
    await tester.tap(find.byType(ContinueButton).hitTestable().last);
    await tester.pump();
    await frames(tester, 2400);
    expect(find.byType(TrainingView), findsNothing);
    expect(page.store.topicOf('homeoffice')!.finished, isTrue);
    expect(find.byType(TopicCheck), findsOneWidget);
  });

  testWidgets('a whole A0 training: English everywhere, the pairs matched '
      'to their drawings', (tester) async {
    final page = await _open(tester, level: CefrLevel.a0);
    final detail = page.store.detailOf('hallo')!;
    await _openTopic(tester, 'Hallo!');
    expect(find.text('Hello!'), findsWidgets); // its English title
    for (final step in detail.steps) {
      if (step is MatchStep) {
        expect(step.pictures, isTrue);
      }
      await _answer(tester, step);
    }
    await frames(tester, 3000);
    expect(page.source.finished, [
      ('hallo', detail.questions, detail.questions),
    ]);
  });

  testWidgets('mistakes count: a wrong pick in the dialogue, a wrong gap, a '
      'missed pair', (tester) async {
    final page = await _open(tester);
    final detail = page.store.detailOf('wochenende')!;
    await _openTopic(tester, 'Dein Wochenende');
    for (final step in detail.steps) {
      await _answer(
        tester,
        step,
        wrong: step is DialogueStep || step is GapStep || step is MatchStep,
      );
    }
    await frames(tester, 3000);
    // Dialogue 4 wrong, gaps 2 wrong, one pair missed: 14 − 7 = 7.
    expect(page.source.finished, [('wochenende', 7, 14)]);
    expect(find.text('7'), findsOneWidget);
  });

  testWidgets('"Nochmal" starts over at the words; the next go is sent too', (
    tester,
  ) async {
    final bahnhof = detailOf('bahnhof');
    final page = await _open(
      tester,
      firstStep: bahnhof.steps.length - 1,
      level: CefrLevel.a2, // (its level: the page shows no other)
    );
    final detail = page.store.detailOf('bahnhof')!;
    final last = detail.steps.last;
    await _openTopic(tester, 'Am Bahnhof');
    await _answer(tester, last);
    await frames(tester, 3000);
    // Steps skipped: the go waits to be sent until it ends.
    expect(page.source.finished, isEmpty);
    expect(
      find.text(FinishView.skippedLine(detail.steps.length - 1)),
      findsOneWidget,
    );
    await tester.tap(find.text('Nochmal'));
    await tester.pump();
    await frames(tester, 800);
    expect(find.byType(WordsStepView), findsOneWidget);
    expect(page.source.finished, [
      ('bahnhof', last.questions, detail.questions),
    ]);
  });

  // (No "Merken" since 2026-12-17: a finished topic's words go into the
  // notebook by themselves. This was "Merken from Fertig keeps the word in
  // the notebook".)
  testWidgets('Fertig lists the topic\'s words, with nothing to keep', (
    tester,
  ) async {
    final supermarkt = detailOf('supermarkt');
    final page = await _open(tester, firstStep: supermarkt.steps.length - 1);
    final detail = page.store.detailOf('supermarkt')!;
    await _openTopic(tester, detail.topic.titleDe);
    await _answer(tester, detail.steps.last);
    await frames(tester, 3000);
    expect(find.byType(FinishView), findsOneWidget);
    expect(find.text('Wörter aus diesem Thema'), findsOneWidget);
    final fertig = find.byType(FinishView);
    expect(
      find.descendant(of: fertig, matching: find.text(detail.words.first.de)),
      findsOneWidget,
    );
    expect(find.text('Merken'), findsNothing);
    expect(find.text('Gemerkt'), findsNothing);
    expect(find.byIcon(Icons.bookmark_border_rounded), findsNothing);
    expect(find.byIcon(Icons.bookmark_rounded), findsNothing);
    expect(page.source.finished, isEmpty); // steps skipped: sent as it ends
  });

  testWidgets('the list can\'t be read: a quiet line, and a way to try again', (
    tester,
  ) async {
    final source = FakeTopics()
      ..failing = const ApiException(ApiFailure.offline);
    await _open(tester, source: source);
    expect(
      find.text('Die Themen lassen sich gerade nicht laden.'),
      findsOneWidget,
    );
    source.failing = null;
    await tester.tap(find.text('Nochmal versuchen'));
    await tester.pump();
    await frames(tester, 600);
    // Their level's, and no others (no "Andere Stufen" since 2026-12-17).
    expect(find.byType(TopicCard), findsNWidgets(topicsAt('A1').length));
  });

  testWidgets('a topic that can\'t be read opens to a quiet line', (
    tester,
  ) async {
    final source = FakeTopics()
      ..failingTopic = const ApiException(ApiFailure.server);
    await _open(tester, source: source);
    await _openTopic(tester, 'Beim Bäcker');
    expect(
      find.text('Dieses Thema lässt sich gerade nicht laden.'),
      findsOneWidget,
    );
    source.failingTopic = null;
    await tester.tap(find.text('Nochmal versuchen'));
    await tester.pump();
    await frames(tester, 600);
    expect(find.byType(TrainingView), findsOneWidget);
  });

  testWidgets('English help lines for A0–A1', (tester) async {
    await _open(tester, source: FakeTopics(help: true));
    expect(find.text('Topics'), findsOneWidget);
    expect(find.text('At the bakery'), findsOneWidget);
  });

  // Back from Probe (2026-12-18): the list, the unit's card in view,
  // nothing opened.
  group('a card to show', () {
    Future<void> showing(
      WidgetTester tester, {
      String? showTopic,
      bool reduceMotion = false,
    }) async {
      final store = TopicStore(FakeTopics(), ownerId: 'mia');
      addTearDown(store.dispose);
      await show(
        tester,
        TopicsScreen(
          store: store,
          onClose: () {},
          level: CefrLevel.a1,
          showTopic: showTopic,
          random: math.Random(1),
        ),
        textScale: 2,
        reduceMotion: reduceMotion,
      );
    }

    Rect cardOf(WidgetTester tester, String title) => tester.getRect(
      find.ancestor(of: find.text(title), matching: find.byType(TopicCard)),
    );

    Rect list(WidgetTester tester) =>
        tester.getRect(find.byType(SingleChildScrollView).first);

    testWidgets('without one the list starts at its top: the last card is '
        'out of view at large text', (tester) async {
      await showing(tester);
      await frames(tester, 2400);
      expect(
        cardOf(tester, 'Meine Familie').top,
        greaterThan(list(tester).bottom),
      );
    });

    testWidgets('with one, its card comes into view once the cards are in; '
        'nothing opens', (tester) async {
      await showing(tester, showTopic: 'familie');
      await frames(tester, 2400);
      final card = cardOf(tester, 'Meine Familie');
      expect(card.bottom, lessThanOrEqualTo(list(tester).bottom + 0.5));
      expect(card.top, greaterThanOrEqualTo(list(tester).top));
      expect(find.byType(TrainingView), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with reduce motion, at once', (tester) async {
      await showing(tester, showTopic: 'familie', reduceMotion: true);
      await tester.pump();
      await tester.pump();
      final card = cardOf(tester, 'Meine Familie');
      expect(card.bottom, lessThanOrEqualTo(list(tester).bottom + 0.5));
      expect(find.byType(TrainingView), findsNothing);
    });
  });

  group('large text', () {
    testWidgets('the list in one column', (tester) async {
      await _open(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      final first = tester.getRect(find.byType(TopicCard).first);
      final second = tester.getRect(find.byType(TopicCard).at(1));
      expect(second.top, greaterThan(first.bottom));
    });

    final steps = detailOf('bahnhof').steps.length;
    for (var step = 0; step <= steps; step++) {
      testWidgets('step $step fits', (tester) async {
        // (An A2 learner: the page shows the own level alone.)
        await _open(tester, textScale: 2, firstStep: step, level: CefrLevel.a2);
        await _openTopic(tester, 'Am Bahnhof');
        await frames(tester, 2500);
        expect(tester.takeException(), isNull);
        expect(find.byType(TrainingView), findsOneWidget);
        if (step == steps) expect(find.byType(FinishView), findsOneWidget);
      });
    }
  });

  group('goldens', () {
    for (final (name, theme) in [
      ('light', AppTheme.light),
      ('dark', AppTheme.dark),
    ]) {
      testWidgets('list, $name', (tester) async {
        await _open(
          tester,
          theme: theme,
          source: FakeTopics(help: name == 'dark')
            ..progress['wochenende'] = progressJson(11, 9, times: 2),
        );
        await expectLater(
          find.byType(AmbientWash),
          matchesGoldenFile('goldens/topics_list_$name.png'),
        );
      });

      // (New with the polish of 2026-12-17.) An A2 learner's page, their
      // level alone, the first topic finished: its check in the card's
      // corner, drawn and at rest.
      testWidgets('list, one finished, $name', (tester) async {
        await _open(
          tester,
          theme: theme,
          level: CefrLevel.a2,
          source: FakeTopics(help: name == 'dark')
            ..progress['arzt'] = progressJson(12, 12, total: 15),
        );
        final card = tester.widget<TopicCard>(
          find.ancestor(
            of: find.text('Beim Arzt'),
            matching: find.byType(TopicCard),
          ),
        );
        expect(card.check.value, 1);
        expect(find.byType(TopicCheck), findsOneWidget);
        await expectLater(
          find.byType(AmbientWash),
          matchesGoldenFile('goldens/topics_list_check_$name.png'),
        );
      });

      for (final (step, part) in [
        (0, 'words'),
        (1, 'dialogue'),
        (2, 'gap'),
        (5, 'match'),
      ]) {
        testWidgets('$part, $name', (tester) async {
          await _open(
            tester,
            theme: theme,
            firstStep: step,
            source: FakeTopics(help: name == 'light' && step == 1),
          );
          await _openTopic(tester, 'Beim Bäcker');
          if (step == 0) {
            // In their groups, and the sign of a swipe at rest.
            await wordsLand(tester);
            await frames(tester, 6000);
            expect(tester.hasRunningAnimations, isFalse);
          }
          if (step == 1) {
            await frames(tester, 2500); // its first question
            expect(find.byType(DialogueStepView), findsOneWidget);
          }
          if (step == 5) expect(find.byType(MatchStepView), findsOneWidget);
          await expectLater(
            find.byType(AmbientWash),
            matchesGoldenFile('goldens/topics_${part}_$name.png'),
          );
        });
      }

      testWidgets('finish, $name', (tester) async {
        final page = await _open(tester, theme: theme, firstStep: 8);
        await _openTopic(tester, 'Beim Bäcker');
        await _answer(tester, page.store.detailOf('baecker')!.steps.last);
        await frames(tester, 3000);
        await expectLater(
          find.byType(AmbientWash),
          matchesGoldenFile('goldens/topics_finish_$name.png'),
        );
      });
    }

    // (New with the course polish of 2026-12-18: the dialogue's replies on
    // the learner's side, at large text, with English.)
    testWidgets('dialogue, large text', (tester) async {
      await _open(
        tester,
        firstStep: 1,
        textScale: 1.6,
        source: FakeTopics(help: true),
      );
      await _openTopic(tester, 'Beim Bäcker');
      await frames(tester, 2500); // its first question
      expect(find.byType(DialogueStepView), findsOneWidget);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/topics_dialogue_large.png'),
      );
    });

    // SKIPPED, see the report of 2026-12-17: at large text the cards no
    // longer fill their column, each is only as wide as its words (see
    // polish_test.dart, "every card fills its column"). The picture kept is
    // the one from before the polish, with every card as wide as the
    // column: nothing else on this screen changed (no topic done, the other
    // levels were below it).
    testWidgets('list, large text', (tester) async {
      await _open(tester, textScale: 1.6);
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/topics_list_large.png'),
      );
    });
  });
}
