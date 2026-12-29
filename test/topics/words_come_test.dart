import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_store.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';
import 'package:german_tutor_mobile/widgets/topics/training_view.dart';
import 'package:german_tutor_mobile/widgets/topics/word_cards.dart';
import 'package:german_tutor_mobile/widgets/topics/word_sort.dart';

import '../course/course_harness.dart' show marks;
import 'fake_topics.dart';
import 'topic_harness.dart';

/// How a topic's words come (2026-12-27), on the page itself (their times and
/// their ways alone: word_sort_test.dart): scattered in the middle, without a
/// colour; then der, die and das light up one after the other, and each word
/// goes to its own.
void main() {
  const groups = [
    ('der', ['Kuchen']),
    ('die', ['Brezel', 'Tüte']),
    ('das', ['Brot', 'Brötchen', 'Stück']),
    (WordsStepView.others, ['bezahlen', 'Ich hätte gern']),
  ];
  final words = [for (final (_, words) in groups) ...words];
  final groupOf = [
    for (final (g, (_, words)) in groups.indexed)
      for (final _ in words) g,
  ];
  final times = SortTimes(groupOf);

  Future<void> open(
    WidgetTester tester, {
    String id = 'baecker',
    bool reduceMotion = false,
    StepCues? cues,
  }) async {
    final step = detailOf(id).steps
        .firstWhere((s) => s is WordsStep || s is ExpressionsStep);
    final own = cues ?? StepCues.alone();
    await show(
      tester,
      page(
        step is WordsStep
            ? WordsStepView(
                key: UniqueKey(),
                step: step,
                help: false,
                cues: own,
              )
            : WordsStepView.expressions(
                key: UniqueKey(),
                step: step as ExpressionsStep,
                cues: own,
              ),
      ),
      reduceMotion: reduceMotion,
    );
  }

  Finder cardOfWord(String word) =>
      find.ancestor(of: find.text(word), matching: find.byType(WordTile));
  WordTile tile(WidgetTester tester, String word) =>
      tester.widget<WordTile>(cardOfWord(word));
  Offset centre(WidgetTester tester, String word) =>
      tester.getCenter(cardOfWord(word));

  /// How far it is turned (radians).
  double slant(WidgetTester tester, String word) {
    final card = cardOfWord(word);
    return (tester.getTopRight(card) - tester.getTopLeft(card)).direction;
  }

  double shown(WidgetTester tester, String word) => tester
      .widget<FadeTransition>(
        find
            .ancestor(
              of: cardOfWord(word),
              matching: find.byType(FadeTransition),
            )
            .first,
      )
      .opacity
      .value;

  double headShown(WidgetTester tester, String head) => tester
      .widget<Opacity>(
        find
            .ancestor(of: find.text(head), matching: find.byType(Opacity))
            .first,
      )
      .opacity;

  /// Where everything is that never moved.
  Future<Map<String, Offset>> homes(
    WidgetTester tester,
    List<String> words, {
    String id = 'baecker',
  }) async {
    await open(tester, id: id, reduceMotion: true);
    return {for (final word in words) word: centre(tester, word)};
  }

  void lieAtHome(WidgetTester tester, Map<String, Offset> home) {
    for (final MapEntry(key: word, value: at) in home.entries) {
      expect((centre(tester, word) - at).distance, lessThan(0.01));
      expect(slant(tester, word), closeTo(0, 1e-6), reason: word);
      expect(shown(tester, word), 1, reason: word);
      expect(
        (tile(tester, word).tint, tile(tester, word).lift),
        (1, 0),
        reason: word,
      );
    }
  }

  testWidgets('first they lie about the middle, turned this way and that, '
      'without a colour; no article is there yet, no hint, no way on', (
    tester,
  ) async {
    final home = await homes(tester, words);
    await open(tester);
    expect([for (final word in words) shown(tester, word)], everyElement(0));
    await frames(tester, times.sorts ~/ 50 * 50);
    for (final word in words) {
      expect(shown(tester, word), 1, reason: word);
      expect(tile(tester, word).tint, 0, reason: word);
      expect(tile(tester, word).lift, 1, reason: word);
    }
    final slants = [for (final word in words) slant(tester, word)];
    expect(slants.where((s) => s > 0.03), hasLength(greaterThan(2)));
    expect(slants.where((s) => s < -0.03), hasLength(greaterThan(2)));
    final mean =
        words.fold(Offset.zero, (a, w) => a + centre(tester, w)) /
        words.length.toDouble();
    expect(mean.dx, closeTo(195, 30));
    expect(mean.dy, closeTo(844 / 2, 90));
    // Hardly one of them where it belongs.
    expect(
      words.where((w) => (centre(tester, w) - home[w]!).distance > 30),
      hasLength(greaterThan(words.length - 3)),
    );
    for (final (head, _) in groups) {
      expect(headShown(tester, head), 0, reason: head);
    }
    expect(
      tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.text(WordsStepView.hint),
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity,
      0,
    );
    expect(wayOn(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final MapEntry(key: phone, value: (size, insets)) in const {
    'the smallest iPhone': (Size(375, 667), EdgeInsets.only(top: 20)),
    'an iPhone': (Size(390, 844), EdgeInsets.only(top: 47, bottom: 34)),
    'the largest iPhone': (
      Size(440, 956),
      EdgeInsets.only(top: 62, bottom: 34),
    ),
  }.entries) {
    testWidgets('$phone: no word of any topic lies where an article will light '
        'up, or off the page', (tester) async {
      var topics = 0;
      for (final topic in LevelTopics.all) {
        final id = topic['id'] as String;
        final step = detailOf(id).steps.whereType<WordsStep>().firstOrNull;
        if (step == null) continue;
        topics++;
        final view = WordsStepView(
          key: ValueKey(id),
          step: step,
          help: false,
          cues: StepCues.alone(),
        );
        await show(tester, page(view), size: size, insets: insets);
        final groups = WordsStepView.groupsOf(view.items);
        final sorts = SortTimes([
          for (final (g, group) in groups.indexed)
            for (final _ in group.items) g,
        ]).sorts;
        await tester.pump();
        await tester.pump(Duration(milliseconds: sorts.floor()));
        // (All of a card, as it lies there, turned.)
        final lie = <String, Rect>{};
        for (final item in view.items) {
          final box = tester.renderObject<RenderBox>(cardOfWord(item.lemma));
          lie[item.lemma] = MatrixUtils.transformRect(
            box.getTransformTo(null),
            Offset.zero & box.size,
          );
          expect(tile(tester, item.lemma).tint, 0, reason: '$id: not yet');
        }
        await wordsLand(tester);
        for (final MapEntry(key: word, value: card) in lie.entries) {
          for (final group in groups) {
            final article = group.article;
            if (article == null) continue;
            expect(
              card.overlaps(tester.getRect(find.text(article))),
              isFalse,
              reason: '$id: $word lies on $article',
            );
          }
          expect(
            (Offset.zero & size).expandToInclude(card),
            Offset.zero & size,
            reason: '$id: $word at $card',
          );
        }
        expect(tester.takeException(), isNull, reason: id);
      }
      expect(
        topics,
        topicsPerLevel['A0']! + topicsPerLevel['A1']! + topicsPerLevel['A2']!,
      );
    });
  }

  testWidgets('then der, die and das light up one after the other: their words '
      'turn their colour where they lie, and only then go to them', (
    tester,
  ) async {
    final home = await homes(tester, words);
    await open(tester);
    const each = 10;
    final heads = <String, int>{};
    final colours = <String, int>{}, sets = <String, int>{};
    final lands = <String, int>{};
    Map<String, Offset>? lay;
    for (var t = each; t <= times.total + 100; t += each) {
      await tester.pump(const Duration(milliseconds: each));
      if (t < times.sorts - each) continue;
      lay ??= {for (final word in words) word: centre(tester, word)};
      for (final (head, _) in groups) {
        if (headShown(tester, head) > 0) heads.putIfAbsent(head, () => t);
      }
      for (final word in words) {
        final at = centre(tester, word);
        if (tile(tester, word).tint > 0) colours.putIfAbsent(word, () => t);
        // (Lying there they sway a little.)
        if ((at - lay[word]!).distance > 12) sets.putIfAbsent(word, () => t);
        if ((at - home[word]!).distance < 8) lands.putIfAbsent(word, () => t);
      }
    }
    final called = [for (final (head, _) in groups) heads[head]!];
    expect(called, orderedEquals([...called]..sort()));
    expect(called.toSet(), hasLength(groups.length));
    for (final (i, word) in words.indexed) {
      expect(colours[word], greaterThan(called[groupOf[i]]), reason: word);
      expect(sets[word], greaterThan(colours[word]! + 100), reason: word);
      expect(lands[word], greaterThan(sets[word]!), reason: word);
      // Not before the group before it has its colour.
      if (groupOf[i] > 0) {
        expect(
          colours[word],
          greaterThan(colours[words[groupOf.indexOf(groupOf[i] - 1)]]!),
          reason: word,
        );
      }
    }
    lieAtHome(tester, home);
    expect([
      for (final (head, _) in groups) headShown(tester, head),
    ], everyElement(1));
    expect(find.text(WordsStepView.hint), findsOneWidget);
    await frames(tester, 400);
    expect(wayOn(), findsOneWidget);
  });

  testWidgets('a finger on the page before that sends them all home at once; '
      'they stay there', (tester) async {
    final home = await homes(tester, words);
    await open(tester);
    await frames(tester, 900);
    final finger = await tester.startGesture(const Offset(5, 790));
    var before = {for (final word in words) word: centre(tester, word)};
    for (var t = 0; t <= SortTimes.home.inMilliseconds; t += 8) {
      await tester.pump(const Duration(milliseconds: 8));
      final now = {for (final word in words) word: centre(tester, word)};
      for (final word in words) {
        expect(
          (now[word]! - before[word]!).distance,
          lessThan(40),
          reason: '$word at $t ms',
        );
      }
      before = now;
    }
    await tester.pump(const Duration(milliseconds: 16));
    lieAtHome(tester, home);
    await finger.up();
    await frames(tester, 500);
    expect(wayOn(), findsOneWidget);
    await frames(tester, 4000);
    lieAtHome(tester, home);
  });

  testWidgets(
    'a word can be tapped where it lies in the pile: its plate opens, '
    'and it goes back to its place',
    (tester) async {
      final home = await homes(tester, words);
      await open(tester);
      await frames(tester, 1000);
      await tester.tap(cardOfWord('Brot'));
      await tester.pump();
      await frames(tester, 900);
      expect(
        tester.widget<FocusPlate>(find.byType(FocusPlate)).item.lemma,
        'Brot',
      );
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await frames(tester, 900);
      expect(find.byType(FocusPlate), findsNothing);
      lieAtHome(tester, home);
    },
  );

  testWidgets('expressions come the same way, and end in their lines', (
    tester,
  ) async {
    final step = detailOf('homeoffice').steps.whereType<ExpressionsStep>();
    final all = [for (final e in step.single.items) e.de];
    final home = await homes(tester, all, id: 'homeoffice');
    await open(tester, id: 'homeoffice');
    await frames(tester, 1000);
    expect(
      all.where((w) => (centre(tester, w) - home[w]!).distance > 20),
      hasLength(greaterThan(all.length ~/ 2)),
    );
    await wordsLand(tester);
    lieAtHome(tester, home);
    expect(wayOn(), findsOneWidget);
  });

  testWidgets('with reduce motion, or once they have come in this visit, '
      'everything is there at once', (tester) async {
    final home = await homes(tester, words);
    lieAtHome(tester, home);
    await tester.pump();
    expect(wayOn(), findsOneWidget);
    await open(
      tester,
      cues: StepCues(
        active: true,
        entered: true,
        onEntered: () {},
        onNext: () {},
      ),
    );
    lieAtHome(tester, home);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('drawn in by a finger they begin to come as soon as the edge of '
      'their page is seen, though the step before still counts', (
    tester,
  ) async {
    final detail = detailOf('homeoffice');
    final store = TopicStore(FakeTopics(), ownerId: 'mia');
    addTearDown(store.dispose);
    await show(
      tester,
      page(
        TrainingView(
          detail: detail,
          store: store,
          onClose: () {},
          random: math.Random(1),
        ),
      ),
    );
    await frames(tester, 1200);
    final first = detail.steps.whereType<ExpressionsStep>().single.items.first;
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(const Offset(-15, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await frames(tester, 1000);
    expect(shown(tester, first.de), 1);
    expect(marks(tester).first, StepMark.current);
    await finger.up();
    await tester.pump();
    await frames(tester, 900);
    expect(marks(tester)[1], StepMark.current);
  });
}
