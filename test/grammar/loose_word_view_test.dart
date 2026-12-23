// The page of "Satzbahn" (2026-12-23): a word that is carried, thrown or tapped
// to its place in a sentence, and the others that make room for it; what is
// seen, felt and heard of that; how a wrong place is put right; and the
// sentence that stood there before a new word knocked this one loose.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/loose_word.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart' show Recall;
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/grammar/loose_word_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/rail_painter.dart';
import 'package:german_tutor_mobile/widgets/grammar/word_rail.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../exercise/finger.dart';
import '../topics/topic_harness.dart';
import 'rule_line.dart';

/// "Er schläft, weil er krank ist.": „ist“ is loose, and belongs at 5.
final _weil = LooseWord.of(
  order(
    'Er schläft, weil er krank ist.',
    ['weil=0', 'ist=Ende'],
    de: 'weil: Das Verb steht am Ende.',
    means: 'He’s sleeping because he’s ill.',
  ),
  rule: 'word_order.verb_final',
)!;

/// „spielen“ belongs at 1.
final _heute = LooseWord.of(
  order('Heute spielen wir im Garten.', ['Heute=1', 'spielen=2']),
  rule: 'word_order.verb_second',
)!;

/// „gekommen“ belongs at 5; at 2 people say it, too.
final _rad = LooseWord.of(
  order('Wir sind mit dem Rad gekommen.', ['sind', 'gekommen']),
  rule: 'tense.perfekt_auxiliary',
)!;

/// „kann“ takes the place of „esse“, which has to go to the end.
final _kann = LooseWord.of(
  change(
    'Ich esse heute nichts.',
    'Ich kann heute nichts essen.',
    ['kann', 'essen'],
    same: {'esse': 'v', 'essen': 'v'},
  ),
  rule: 'word_order.second_verb_end',
)!;

class Log {
  final answers = <Recall>[];
  int nexts = 0;
}

Future<Log> open(
  WidgetTester tester, {
  LooseWord? ask,
  bool help = false,
  bool explains = true,
  bool reduceMotion = false,
  bool reader = false,
  double scale = 1,
  Size size = const Size(390, 844),
  int waits = 1300,
}) async {
  final log = Log();
  await show(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(accessibleNavigation: reader),
        child: page(
          LooseWordView(
            ask: ask ?? _weil,
            help: help,
            explains: explains,
            cues: StepCues.alone(onNext: () => log.nexts++),
            onAnswer: log.answers.add,
          ),
        ),
      ),
    ),
    reduceMotion: reduceMotion,
    textScale: scale,
    size: size,
  );
  await frames(tester, waits);
  return log;
}

final Finder tile = find.byKey(const ValueKey('loose'));
Finder dock(int place) => find.byKey(ValueKey('dock-$place')).hitTestable();
Finder get _weiter => find.text('Weiter').hitTestable();

final Finder _sentence = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is RailPainter,
);
RailPainter painter(WidgetTester tester) =>
    tester.widget<CustomPaint>(_sentence).painter! as RailPainter;
List<double> lefts(WidgetTester tester) => painter(tester).row.lefts;

/// The other words where they belong with [place] open, or closed up.
List<double> closed(WidgetTester tester) => painter(tester).rail.closed.lefts;

/// The middle of [place] on the page.
Offset middleOf(WidgetTester tester, int place) {
  final rail = painter(tester).rail;
  final s = rail.spots.indexWhere((s) => s.place == place);
  return tester.getTopLeft(_sentence) +
      Offset(rail.closed.middles[s], rail.middleOf(rail.spots[s].line));
}

/// The loose word on the page, once it is on the paper.
Offset seatedAt(WidgetTester tester) =>
    painter(tester).tile!.at +
    painter(tester).at +
    tester.getTopLeft(_sentence);

/// A finger takes the word to [place], and stays there.
Future<TestGesture> carryTo(WidgetTester tester, int place) {
  final from = tester.getCenter(tile);
  return carry(tester, from, middleOf(tester, place) - from);
}

/// What the paper says to a screen reader.
String says(WidgetTester tester) => tester
    .widget<Semantics>(
      find.ancestor(of: _sentence, matching: find.byType(Semantics)).first,
    )
    .properties
    .attributedLabel!
    .string;

bool sage(WidgetTester tester) =>
    tester.widget<PagePaper>(find.byType(PagePaper)).sage;
PageReason reason(WidgetTester tester) =>
    tester.widget<PageReason>(find.byType(PageReason));

/// [there], but for a rounding hair.
Matcher isAt(Offset there) => offsetMoreOrLessEquals(there, epsilon: 0.1);

/// It is gone, with everything that was still to come.
Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  group('carried', () {
    testWidgets('it is where the finger is, and the nearest gap opens, as wide '
        'as the tile', (tester) async {
      final log = await open(tester);
      final rail = painter(tester).rail;
      expect(lefts(tester), closed(tester));
      final from = tester.getCenter(tile);
      final finger = await carryTo(tester, 3);
      expect(tester.getCenter(tile), isAt(middleOf(tester, 3)));
      expect(painter(tester).place, 3);
      await frames(tester, 700);
      // „weil“ stays, „er“ and „krank“ make room, and a space on either side.
      final open3 = lefts(tester), rest = closed(tester);
      expect(open3[2], rest[2]);
      expect(
        open3[3] - rest[3],
        moreOrLessEquals(rail.tile.width + rail.measure.space, epsilon: 0.1),
      );
      expect(log.answers, isEmpty);
      // On to the next one: the first closes, that one opens.
      await move(tester, finger, middleOf(tester, 5) - middleOf(tester, 3));
      expect(painter(tester).place, 5);
      await frames(tester, 700);
      expect(lefts(tester).take(5), closed(tester).take(5));
      await finger.cancel();
      await frames(tester, 1300);
      expect(tester.getCenter(tile), isAt(from));
      expect(lefts(tester), closed(tester));
      expect(log.answers, isEmpty);
    });

    testWidgets('let go in its gap it is in: right, and on it goes by itself', (
      tester,
    ) async {
      final log = await open(tester);
      await letGo(tester, await carryTo(tester, 5));
      expect(log.answers, [Recall.knew]);
      await tester.pump(const Duration(milliseconds: 300));
      expect(_weiter, findsOneWidget);
      await frames(tester, 1300);
      expect(says(tester), 'Er schläft, weil er krank ist.');
      expect(tile, findsNothing);
      expect(sage(tester), isTrue);
      expect(reason(tester).shown, isTrue);
      expect(reason(tester).told, isFalse);
      expect(log.nexts, 0);
      await frames(tester, 7000);
      expect(log.nexts, 1);
    });

    testWidgets('let go anywhere else it goes home, and nothing has happened', (
      tester,
    ) async {
      final log = await open(tester);
      final from = tester.getCenter(tile);
      final finger = await carry(tester, from, const Offset(90, 40));
      expect(painter(tester).place, isNull);
      await letGo(tester, finger);
      await frames(tester, 1300);
      expect(tester.getCenter(tile), isAt(from));
      expect(log.answers, isEmpty);
      expect(find.text('Weiß nicht').hitTestable(), findsOneWidget);
    });

    testWidgets(
      'thrown at the sentence it flies to the place it was thrown at; '
      'thrown back down it goes home',
      (tester) async {
        final log = await open(tester);
        final from = tester.getCenter(tile);
        final way = middleOf(tester, 5) - from;
        // (Just off: far from every gap, but fast, and in its direction.)
        await tester.flingFrom(from, way / way.distance * 40, 1500);
        expect(log.answers, [Recall.knew]);
        await close(tester);

        final other = await open(tester);
        final finger = await tester.startGesture(from);
        final to = middleOf(tester, 3) - from;
        var ms = 0;
        Future<void> goes(Offset by, int times, int each) async {
          for (var i = 0; i < times; i++) {
            ms += each;
            await finger.moveBy(by, timeStamp: Duration(milliseconds: ms));
            await tester.pump(Duration(milliseconds: each));
          }
        }

        await goes(to / 12, 12, 16);
        expect(painter(tester).place, 3);
        await goes(const Offset(0, 14), 4, 10);
        await finger.up(timeStamp: Duration(milliseconds: ms));
        await frames(tester, 1300);
        expect(other.answers, isEmpty);
        expect(tester.getCenter(tile), isAt(from));
      },
    );

    testWidgets('the capital letter and the full stop go with the place', (
      tester,
    ) async {
      final log = await open(tester, ask: _heute);
      expect(says(tester), 'Heute wir im Garten.');
      await letGo(tester, await carryTo(tester, 0));
      expect(log.answers, [Recall.notYet]);
      await tester.pump(const Duration(milliseconds: 500));
      expect(says(tester), 'Spielen heute wir im Garten.');
      await frames(tester, 3000);
      expect(says(tester), 'Heute spielen wir im Garten.');
    });
  });

  group('tapped', () {
    testWidgets('it shows its places as docks, and a second tap takes them '
        'away', (tester) async {
      final log = await open(tester);
      for (var place = 2; place <= 5; place++) {
        expect(dock(place), findsNothing);
      }
      await tester.tap(tile);
      await frames(tester, 700);
      for (var place = 2; place <= 5; place++) {
        expect(dock(place), findsOneWidget);
        final size = tester.getSize(find.byKey(ValueKey('dock-$place')));
        expect(size.shortestSide, moreOrLessEquals(WordRail.touch));
      }
      expect(lefts(tester), [
        for (final left in painter(tester).rail.lay(docks: true).lefts)
          moreOrLessEquals(left, epsilon: 0.5),
      ]);
      await tester.tap(tile);
      await frames(tester, 700);
      expect(dock(2), findsNothing);
      await frames(tester, 700);
      expect(lefts(tester), closed(tester));
      expect(log.answers, isEmpty);
    });

    testWidgets('a tap on a dock is an answer', (tester) async {
      final log = await open(tester);
      await tester.tap(tile);
      await frames(tester, 100);
      await tester.tap(dock(5));
      expect(log.answers, [Recall.knew]);
      await tester.pump();
      expect(dock(5), findsNothing);
      await frames(tester, 1500);
      expect(says(tester), 'Er schläft, weil er krank ist.');
      await frames(tester, 7000);
      expect(log.nexts, 1);
    });

    testWidgets('and then carried after all, the docks go as a gap opens', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(tile);
      await frames(tester, 700);
      final finger = await carryTo(tester, 4);
      expect(dock(3), findsNothing);
      expect(painter(tester).place, 4);
      await finger.cancel();
      await frames(tester, 1300);
    });
  });

  group('what an answer shows', () {
    testWidgets('right: the finished sentence with its sign, 1.6 s after the '
        'finger at most', (tester) async {
      await open(tester);
      await letGo(tester, await carryTo(tester, 5));
      var ms = 0;
      while (painter(tester).sign.value < 1 || !painter(tester).ruled) {
        await tester.pump(const Duration(milliseconds: 10));
        ms += 10;
        expect(ms, lessThanOrEqualTo(1600));
      }
      expect(painter(tester).solid.value, 0);
      // It stands where the word stands in the finished sentence.
      final rail = painter(tester).rail;
      await frames(tester, 300);
      expect(
        seatedAt(tester),
        isAt(tester.getTopLeft(_sentence) + rail.bareRectAt(rail.right).center),
      );
      expect(
        [for (final word in rail.frame(lefts(tester)).words) word.rect.left],
        [
          for (final word in rail.finished(rail.right).words)
            if (word.id != WordRail.loose)
              moreOrLessEquals(word.rect.left, epsilon: 0.1),
        ],
      );
      await frames(tester, 7000);
    });

    testWidgets(
      'wrong: one line says where the word stands; then it is lifted, '
      'carried and set down, the rule comes, and the page waits',
      (tester) async {
        final log = await open(tester);
        await letGo(tester, await carryTo(tester, 3));
        expect(log.answers, [Recall.notYet]);
        await frames(tester, 400);
        expect(says(tester), 'Er schläft, weil ist er krank.');
        expect(reason(tester).told, isTrue);
        expect(reason(tester).why!.de, '„ist“ steht hier direkt nach „weil“.');
        expect(reason(tester).shown, isFalse);
        expect(sage(tester), isFalse);
        final stood = seatedAt(tester);
        // (It can be read first.)
        await frames(tester, 750);
        expect(seatedAt(tester), isAt(stood));
        var highest = stood.dy, last = stood.dx;
        for (var ms = 0; ms < 1200; ms += 50) {
          await tester.pump(const Duration(milliseconds: 50));
          final at = seatedAt(tester);
          // (Set down, its letters close up to the others.)
          if (painter(tester).solid.value < 1) continue;
          expect(at.dx, greaterThanOrEqualTo(last - 0.1));
          last = at.dx;
          if (at.dy < highest) highest = at.dy;
        }
        final rail = painter(tester).rail;
        expect(stood.dy - highest, moreOrLessEquals(rail.lift, epsilon: 1));
        expect(says(tester), 'Er schläft, weil er krank ist.');
        await frames(tester, 1200);
        expect(reason(tester).shown, isTrue);
        expect(reason(tester).told, isTrue);
        expect(painter(tester).solid.value, 0);
        // The paper stays as it is: nothing is red, nothing shakes.
        expect(sage(tester), isFalse);
        await frames(tester, 20000);
        expect(log.nexts, 0);
        await tester.tap(_weiter);
        expect(log.nexts, 1);
      },
    );

    testWidgets('without a word from B1 on', (tester) async {
      await open(tester, explains: false);
      await letGo(tester, await carryTo(tester, 3));
      await frames(tester, 500);
      expect(reason(tester).why, isNull);
      await frames(tester, 3000);
      expect(says(tester), 'Er schläft, weil er krank ist.');
      expect(reason(tester).shown, isTrue);
    });

    testWidgets(
      'nearly right: it goes on to its place, and nothing says it was '
      'wrong',
      (tester) async {
        final log = await open(tester, ask: _rad);
        await letGo(tester, await carryTo(tester, 2));
        expect(log.answers, [Recall.nearly]);
        await frames(tester, 500);
        expect(says(tester), startsWith('Wir sind gekommen'));
        expect(reason(tester).why, isNull);
        expect(sage(tester), isFalse);
        await frames(tester, 2500);
        expect(says(tester), 'Wir sind mit dem Rad gekommen.');
        expect(reason(tester).shown, isTrue);
        await frames(tester, 20000);
        expect(log.nexts, 0);
      },
    );

    testWidgets('"Weiß nicht": it goes to its place by itself', (tester) async {
      final log = await open(tester);
      await tester.tap(find.text('Weiß nicht'));
      expect(log.answers, [Recall.notYet]);
      await frames(tester, 1700);
      expect(says(tester), 'Er schläft, weil er krank ist.');
      expect(reason(tester).shown, isTrue);
      expect(reason(tester).why, isNull);
      expect(sage(tester), isFalse);
    });

    testWidgets('it counts once: nothing can be carried or tapped after that', (
      tester,
    ) async {
      final log = await open(tester);
      await tester.tap(tile);
      await frames(tester, 100);
      await tester.tap(dock(3));
      await tester.pump(const Duration(milliseconds: 60));
      final flying = tester.getCenter(tile);
      final finger = await carry(tester, flying, const Offset(0, 90));
      await letGo(tester, finger);
      await frames(tester, 4000);
      expect(log.answers, [Recall.notYet]);
      expect(says(tester), 'Er schläft, weil er krank ist.');
    });

    testWidgets('"Weiter" is there while the word is still on its way', (
      tester,
    ) async {
      final log = await open(tester);
      await letGo(tester, await carryTo(tester, 3));
      await frames(tester, 1500);
      expect(painter(tester).up.isAnimating, isTrue);
      await tester.tap(_weiter);
      expect(log.nexts, 1);
      await close(tester);
    });

    testWidgets('a finger on the paper keeps the page', (tester) async {
      final log = await open(tester);
      await letGo(tester, await carryTo(tester, 5));
      await frames(tester, 1200);
      await tester.tapAt(tester.getCenter(_sentence));
      await frames(tester, 9000);
      expect(log.nexts, 0);
    });
  });

  group('the sentence before', () {
    testWidgets(
      'stands there first; then the new word drops into it and knocks '
      'the other one loose',
      (tester) async {
        await open(tester, ask: _kann, help: true, waits: 500);
        expect(says(tester), 'Ich esse heute nichts.');
        expect(tile, findsNothing);
        expect(painter(tester).comes.value, 0);
        // What the new sentence means isn't said of the old one.
        double seen() => tester
            .widget<AnimatedOpacity>(
              find.ancestor(
                of: find.byType(Meaning),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity;
        expect(seen(), 0);
        await frames(tester, 250);
        expect(says(tester), 'Ich kann heute nichts.');
        expect(seen(), 1);
        expect(tile, findsOneWidget);
        await frames(tester, 1300);
        expect(painter(tester).comes.value, 1);
        expect(painter(tester).drops.value, 1);
        expect(
          tester.getCenter(tile).dy,
          greaterThan(tester.getRect(find.byType(PagePaper)).bottom),
        );
        await letGo(tester, await carryTo(tester, 4));
        await frames(tester, 1500);
        expect(says(tester), 'Ich kann heute nichts essen.');
        await frames(tester, 7000);
      },
    );

    testWidgets('a finger on the paper need not wait for that', (tester) async {
      await open(tester, ask: _kann, waits: 100);
      expect(says(tester), 'Ich esse heute nichts.');
      await tester.tapAt(tester.getCenter(find.byType(PagePaper)));
      await tester.pump();
      expect(says(tester), 'Ich kann heute nichts.');
      await frames(tester, 2000);
      expect(tile, findsOneWidget);
    });

    testWidgets('nor "Weiß nicht"', (tester) async {
      final log = await open(tester, ask: _kann, waits: 100);
      await tester.tap(find.text('Weiß nicht'));
      expect(log.answers, [Recall.notYet]);
      await frames(tester, 2500);
      expect(says(tester), 'Ich kann heute nichts essen.');
      expect(painter(tester).drops.value, 1);
      expect(reason(tester).shown, isTrue);
    });

    testWidgets('with reduce motion the new one is there at once, after it', (
      tester,
    ) async {
      await open(tester, ask: _kann, reduceMotion: true, waits: 600);
      expect(says(tester), 'Ich esse heute nichts.');
      await tester.pump(const Duration(milliseconds: 100));
      expect(says(tester), 'Ich kann heute nichts.');
      await tester.pump();
      expect(painter(tester).drops.value, 1);
      expect(lefts(tester), closed(tester));
      expect(tile, findsOneWidget);
    });
  });

  testWidgets('a sentence of the learner\'s own has no sign, and goes on', (
    tester,
  ) async {
    final own = LooseWord.ofOwn(
      said: 'Heute ich bleibe im Bett.',
      correct: 'Heute bleibe ich im Bett.',
    )!;
    final log = await open(tester, ask: own);
    await letGo(tester, await carryTo(tester, own.at));
    await frames(tester, 1300);
    expect(find.byType(PageReason), findsNothing);
    expect(sage(tester), isTrue);
    expect(says(tester), 'Heute bleibe ich im Bett.');
    expect(painter(tester).solid.value, 0);
    await frames(tester, 3000);
    expect(log.nexts, 1);
  });

  group('what the hand feels:', () {
    const click = 'HapticFeedbackType.selectionClick';
    const light = 'HapticFeedbackType.lightImpact';
    const well = 'HapticFeedbackType.successNotification';

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      final right = platform == TargetPlatform.iOS ? well : light;
      testWidgets('picked up, each gap that opens, docked, and right '
          '(${platform.name})', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        final felt = recordHaptics(tester);
        await open(tester);
        felt.clear();
        final finger = await carryTo(tester, 3);
        final gaps = felt.length - 1;
        expect(felt, List.filled(gaps + 1, click));
        expect(gaps, inInclusiveRange(1, 2));
        felt.clear();
        await move(tester, finger, middleOf(tester, 5) - middleOf(tester, 3));
        expect(felt, [click, click]);
        felt.clear();
        await letGo(tester, finger);
        await frames(tester, 900);
        expect(felt, [light, right]);
        await close(tester);
        debugDefaultTargetPlatformOverride = null;
      });
    }

    testWidgets('nothing for a wrong one', (tester) async {
      final felt = recordHaptics(tester);
      await open(tester);
      await tester.tap(tile);
      await frames(tester, 100);
      felt.clear();
      await tester.tap(dock(3));
      await frames(tester, 4000);
      expect(felt, [click]);
    });
  });

  group('with reduce motion', () {
    testWidgets('it can still be carried, the gap is open at once, and so is '
        'everything else there', (tester) async {
      final log = await open(tester, reduceMotion: true);
      final finger = await carryTo(tester, 5);
      expect(painter(tester).place, 5);
      expect(painter(tester).row.moving, isFalse);
      await letGo(tester, finger);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump();
      expect(log.answers, [Recall.knew]);
      expect(sage(tester), isTrue);
      expect(reason(tester).shown, isTrue);
      expect(painter(tester).sign.value, 1);
      expect(painter(tester).solid.value, 0);
      expect(says(tester), 'Er schläft, weil er krank ist.');
      await frames(tester, 7000);
      expect(log.nexts, 1);
    });

    testWidgets('a wrong one stands, is named, and then stands right', (
      tester,
    ) async {
      await open(tester, reduceMotion: true);
      await tester.tap(tile);
      await tester.pump();
      await tester.tap(dock(3));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump();
      expect(reason(tester).told, isTrue);
      expect(says(tester), 'Er schläft, weil ist er krank.');
      await tester.pump(ExerciseTiming.readsWhy);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump();
      expect(says(tester), 'Er schläft, weil er krank ist.');
      expect(painter(tester).up.isAnimating, isFalse);
      expect(reason(tester).shown, isTrue);
    });
  });

  testWidgets('for a screen reader the word is a button, each dock says the '
      'sentence it makes, and what stands there is said', (tester) async {
    final handle = tester.ensureSemantics();
    final log = await open(tester, reader: true, help: true);
    expect(find.bySemanticsLabel('Er schläft, weil er krank.'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('ist')),
      isSemantics(isButton: true, isSelected: false, hasTapAction: true),
    );
    const right = 'Er schläft, weil er krank ist.';
    expect(find.bySemanticsLabel(right), findsNothing);
    tester.semantics.tap(find.semantics.byLabel('ist'));
    await frames(tester, 700);
    expect(
      tester.getSemantics(find.bySemanticsLabel('ist')),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );
    for (final place in _weil.places) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(place.sentence)),
        isSemantics(isButton: true, hasTapAction: true),
        reason: place.sentence,
      );
    }
    tester.semantics.tap(find.semantics.byLabel(right));
    await frames(tester, 1500);
    expect(log.answers, [Recall.knew]);
    expect(
      tester.getSemantics(find.bySemanticsLabel(right)),
      isSemantics(isButton: false, isLiveRegion: true),
    );
    expect(find.bySemanticsLabel('ist'), findsNothing);
    // It doesn't go on by itself: one would lose the thread of what is said.
    await frames(tester, 9000);
    expect(log.nexts, 0);
    handle.dispose();
  });

  group('on a small phone at large text', () {
    const small = Size(320, 568);
    late final long = LooseWord.of(
      order('Meine Schwester möchte heute Abend eine Suppe kochen.', [
        'möchte',
        'kochen',
      ]),
      rule: 'word_order.second_verb_end',
    )!;

    testWidgets('all its places come into sight as it is picked up, and the '
        'word stays in the hand', (tester) async {
      for (final by in ['a finger', 'a tap']) {
        final log = await open(
          tester,
          ask: long,
          help: true,
          scale: 1.6,
          size: small,
        );
        final window = tester.getRect(find.byType(ExercisePage));
        final at = tester.getCenter(tile);
        final top = tester.getTopLeft(find.byType(PagePaper)).dy;
        double last() =>
            tester.getCenter(find.byKey(ValueKey('dock-${long.to}'))).dy;
        final reach = at.dy - tester.getSize(tile).height / 2;
        expect(last(), greaterThan(reach));
        if (by == 'a tap') {
          await tester.tap(tile);
          await frames(tester, 900);
        } else {
          final finger = await carry(tester, at, const Offset(6, -10));
          await frames(tester, 900);
          expect(tester.getCenter(tile), isAt(at + const Offset(6, -10)));
          await finger.cancel();
          await frames(tester, 900);
        }
        expect(last(), lessThan(reach), reason: by);
        final now = tester.getTopLeft(find.byType(PagePaper)).dy;
        expect(now, lessThan(top));
        expect(now, greaterThanOrEqualTo(window.top - 0.1));
        expect(log.answers, isEmpty);
        await close(tester);
      }
    });

    testWidgets('and it docks on the paper, scrolled or not', (tester) async {
      final log = await open(
        tester,
        ask: long,
        help: true,
        scale: 1.6,
        size: small,
      );
      await tester.tap(tile);
      await frames(tester, 900);
      await tester.tap(dock(long.at));
      await frames(tester, 2000);
      expect(log.answers, [Recall.knew]);
      final rail = painter(tester).rail;
      expect(
        seatedAt(tester),
        isAt(tester.getTopLeft(_sentence) + rail.bareRectAt(rail.right).center),
      );
      await close(tester);
    });
  });

  testWidgets('a page that is turned round has everything in its place, '
      'whatever was going on', (tester) async {
    for (final (what, ms) in [
      ('open', 0),
      ('on its way', 100),
      ('seated', 700),
      ('lifted', 1700),
      ('done', 4000),
    ]) {
      final log = await open(tester);
      if (ms > 0) {
        await tester.tap(tile);
        await frames(tester, 700);
        await tester.tap(dock(3));
        await frames(tester, ms);
      }
      tester.view.physicalSize = const Size(700, 390) * 3;
      await tester.pump();
      expect(tester.takeException(), isNull, reason: what);
      await frames(tester, 6000);
      expect(tester.takeException(), isNull, reason: what);
      if (ms == 0) {
        expect(tile, findsOneWidget);
        expect(lefts(tester), closed(tester));
      } else {
        expect(log.answers, [Recall.notYet]);
        expect(says(tester), 'Er schläft, weil er krank ist.', reason: what);
        final rail = painter(tester).rail;
        expect(
          seatedAt(tester),
          isAt(
            tester.getTopLeft(_sentence) + rail.bareRectAt(rail.right).center,
          ),
          reason: what,
        );
      }
      await close(tester);
    }
  });
}
