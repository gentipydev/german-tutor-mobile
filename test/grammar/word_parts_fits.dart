import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/word_parts.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart' show Recall;
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/grammar/word_parts_view.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../topics/topic_harness.dart';

/// The tile with [part] on it, in a [WordPartsView] of [seed].
Finder tileOf(WordParts ask, String part, {int seed = 0}) {
  final tiles = [...ask.tiles]..shuffle(Random(seed));
  return find.byKey(
    ValueKey('tile-${tiles.indexWhere((tile) => tile.text == part)}'),
  );
}

/// The place in front of the word, or between its halves, that shows once a
/// tile was tapped that could go to both.
Finder placeOf(PartPlace place) => find.byKey(ValueKey('place-${place.name}'));

/// The sheet doesn't reach the word that is being built, whatever is said on it.
/// (It does where all of it is in a window of its own: that ends over the word.)
void expectWordClear(WidgetTester tester, {String? reason}) {
  final paper = tester.getRect(find.byType(PagePaper));
  final PageSheet(:least, :said) = tester.widget(find.byType(PageSheet));
  final window = find.ancestor(
    of: find.byType(PagePaper),
    matching: find.byType(SingleChildScrollView),
  );
  var ends = paper.top + max(least, paper.height + said.value);
  if (tester.widget<SingleChildScrollView>(window.first).clipBehavior !=
      Clip.none) {
    ends = min(ends, tester.getRect(window.first).bottom);
  }
  final word = tester.getRect(find.byKey(const ValueKey('word')));
  expect(ends, lessThanOrEqualTo(word.top + 0.5), reason: reason);
}

/// Each of [asks] on a small phone at large text:
/// the word and every tile are in sight, and large enough for a finger; a wrong
/// part is tried in every third one; the right ones build the word; it stands in
/// its sentence then, in sight, and a moment later the rule is.
Future<void> everyWordFits(
  WidgetTester tester,
  Iterable<WordParts> asks, {
  required bool help,
}) async {
  for (final (n, ask) in asks.indexed) {
    final answers = <Recall>[], why = ask.full;
    await show(
      tester,
      page(
        WordPartsView(
          key: ValueKey(n),
          ask: ask,
          seed: n,
          help: help,
          explains: true,
          cues: StepCues.alone(),
          onAnswer: answers.add,
        ),
      ),
      textScale: 1.6,
      size: const Size(320, 568),
      reduceMotion: true,
    );
    await tester.pump();
    expect(tester.takeException(), isNull, reason: why);
    final foot = tester.getRect(find.byType(PageFoot));
    final word = tester.getRect(find.byKey(const ValueKey('word')));
    final tiles = [
      for (final tile in ask.tiles)
        tester.getRect(tileOf(ask, tile.text, seed: n)),
    ];
    expect(word.left, greaterThanOrEqualTo(0), reason: why);
    expect(word.right, lessThanOrEqualTo(320), reason: why);
    for (final (i, tile) in tiles.indexed) {
      expect(tile.left, greaterThanOrEqualTo(0), reason: why);
      expect(tile.right, lessThanOrEqualTo(320), reason: why);
      expect(tile.height, greaterThanOrEqualTo(44), reason: why);
      expect(tile.top, greaterThanOrEqualTo(word.bottom - 1), reason: why);
      expect(tile.bottom, lessThanOrEqualTo(foot.top), reason: why);
      for (final other in tiles.skip(i + 1)) {
        expect(tile.overlaps(other), isFalse, reason: why);
      }
    }
    Future<void> puts(PartTile tile, PartPlace place) async {
      await tester.tap(tileOf(ask, tile.text, seed: n));
      await tester.pump();
      if (placeOf(place).evaluate().isNotEmpty) {
        await tester.tap(placeOf(place));
        await tester.pump();
      }
      // (Sooner, the next tap would be a slip.)
      await tester.pump(const Duration(milliseconds: 300));
    }

    final wrong = n % 3 == 0
        ? ask.tiles.firstWhere((tile) => tile.trap != null)
        : null;
    if (wrong != null) {
      await puts(wrong, wrong.trap!);
      expect(answers, isEmpty, reason: why);
      await tester.pump(WordPartsView.sits);
      await tester.pump(const Duration(milliseconds: 16));
      expectWordClear(tester, reason: why);
    }
    for (final tile in ask.tiles) {
      if (tile.home case final home?) await puts(tile, home);
    }
    expect(answers, [wrong == null ? Recall.knew : Recall.notYet], reason: why);
    await tester.pump(WordPartsView.stands);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull, reason: why);
    expect(find.byKey(const ValueKey('word')), findsNothing, reason: why);
    final paper = tester.getRect(find.byType(PagePaper));
    final pill = tester.getRect(cardOf(ask.word).last);
    expect(pill.left, greaterThanOrEqualTo(paper.left), reason: why);
    expect(pill.right, lessThanOrEqualTo(paper.right), reason: why);
    expect(pill.top, greaterThanOrEqualTo(0), reason: why);
    expect(pill.bottom, lessThanOrEqualTo(foot.top), reason: why);
    expect(find.text('Weiter').hitTestable(), findsOneWidget, reason: why);
    await ruleComesInSight(tester, reason: why);
  }
  await tester.pumpWidget(const SizedBox());
  await frames(tester, 200);
}
