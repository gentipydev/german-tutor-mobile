// Everything that can be picked up (2026-12-23): a word for a gap, der, die or
// das, the tiles of a sentence, a word to sort, an ending. It follows the
// finger, its place opens for it, let go there or thrown at it it docks, let go
// anywhere else it goes home; and all of it can be tapped as well. No tap is
// lost, nothing of a built sentence is judged before "Prüfen", and a page only
// goes on by itself if the learner lets it.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart' show Recall;
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/in_hand.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart';
import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';
import 'finger.dart';

const _gap = {
  'type': 'gap',
  'sentence': 'Ich fahre mit ___ Bus zur Arbeit.',
  'options': ['dem', 'den', 'der'],
  'en': 'I take the bus to work.',
};
const _article = {
  'type': 'article',
  'noun': 'Schwester',
  'article': 'die',
  'en': 'the sister',
};
const _build = {
  'type': 'build',
  'sentence': 'Meine Schwester ___ ___ ___ ___.',
  'tiles': ['kann', 'schon', 'gut', 'schwimmen'],
  'en': 'My sister can already swim well.',
};

/// (A sort into two columns is a deck of cards: `deck_view_test.dart`.)
const _eight = {
  'type': 'grammar.sort',
  'prompt': 'Wie endet der Plural?',
  'en': 'How does the plural end?',
  'columns': [
    {'de': 'mit -e'},
    {'de': 'mit -n'},
    {'de': 'mit -s'},
  ],
  'items': [
    {'de': 'Hund', 'en': 'dog', 'then': 'Hunde', 'column': 0},
    {'de': 'Tisch', 'en': 'table', 'then': 'Tische', 'column': 0},
    {'de': 'Brief', 'en': 'letter', 'then': 'Briefe', 'column': 0},
    {'de': 'Blume', 'en': 'flower', 'then': 'Blumen', 'column': 1},
    {'de': 'Lampe', 'en': 'lamp', 'then': 'Lampen', 'column': 1},
    {'de': 'Tasse', 'en': 'cup', 'then': 'Tassen', 'column': 1},
    {'de': 'Auto', 'en': 'car', 'then': 'Autos', 'column': 2},
    {'de': 'Foto', 'en': 'photo', 'then': 'Fotos', 'column': 2},
  ],
};
const _endings = {
  'type': 'grammar.endings',
  'word': 'lernen',
  'en': 'to learn',
  'rows': [
    {'who': 'ich', 'form': 'lern[e]'},
    {'who': 'du', 'form': 'lern[st]'},
    {'who': 'er, sie, es', 'form': 'lern[t]'},
    {'who': 'wir', 'form': 'lern[en]'},
  ],
  'offer': ['e', 'st', 't', 'en'],
};
const _heute = {
  'type': 'grammar.change',
  'prompt': 'Beginne mit „Heute“: Was kommt dann?',
  'prompt_en': 'Start with Heute: what comes next?',
  'from': [
    {'id': 's', 't': 'Ich'},
    {'id': 'v', 't': 'trinke'},
    {'id': 't', 't': 'heute'},
    {'id': 'n', 't': 'Tee.'},
  ],
  'to': [
    {'id': 't', 't': 'Heute'},
    {'id': 'v', 't': 'trinke'},
    {'id': 's', 't': 'ich'},
    {'id': 'n', 't': 'Tee.'},
  ],
  'tap': 'v',
  'en': 'Today I’m having tea.',
};
const _choice = {
  'type': 'choice',
  'prompt': 'Was ist richtig?',
  'options': ['Ich trinke Tee.', 'Ich Tee trinke.', 'Trinke ich Tee.'],
};

/// [data]'s exercise on its page, everything in its place.
Future<StepRecorder> open(
  WidgetTester tester,
  Map<String, Object?> data, {
  bool reduceMotion = false,
  bool reader = false,
  double scale = 1,
  Size size = const Size(390, 844),
}) async {
  final log = StepRecorder();
  await show(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(accessibleNavigation: reader),
        child: page(
          SingleStepView(
            step: Pieces.parse(data),
            help: true,
            seed: 3,
            rule: null,
            cues: log.cues,
            onAnswer: (right) => log.answer(0, right),
          ),
        ),
      ),
    ),
    reduceMotion: reduceMotion,
    textScale: scale,
    size: size,
  );
  await frames(tester, 1300);
  return log;
}

Rect rectOf(WidgetTester tester, String text) => tester.getRect(cardOf(text));
Offset at(WidgetTester tester, String text) => rectOf(tester, text).center;

/// [there], but for a rounding hair.
Matcher isAt(Rect there) => rectMoreOrLessEquals(there, epsilon: 0.01);

/// Place [i] of the sentence as it stands now.
Rect placeOf(WidgetTester tester, int i) =>
    tester.getRect(find.byKey(ValueKey('slot-$i')));

Finder column(int i) => find.byKey(ValueKey('column-$i'));
Finder ending(int i) => find.byKey(ValueKey('ending-$i'));
Finder get _weiter => find.text('Weiter').hitTestable();

/// The painters of the tiles that a sort or a table draws itself.
Iterable<dynamic> tilesOf(WidgetTester tester, String painter) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .where((p) => '${p.runtimeType}' == painter);

/// What a screen reader is given anywhere on the page.
List<String> said(WidgetTester tester) => [
  for (final s in tester.widgetList<Semantics>(find.byType(Semantics)))
    ?s.properties.attributedLabel?.string,
];

/// The answers as they stand in the sentence, from left to right and down.
List<String> built(WidgetTester tester, List<String> tiles) {
  final paper = tester.getRect(find.byType(SentencePaper));
  final inside = [
    for (final t in tiles)
      if (paper.contains(at(tester, t))) t,
  ];
  double way(String t) => at(tester, t).dx + 1000 * at(tester, t).dy;
  return inside..sort((a, b) => way(a).compareTo(way(b)));
}

void main() {
  group('no tap is lost', () {
    testWidgets('a sort of eight, a tap every 300 ms: each one counts', (
      tester,
    ) async {
      final log = await open(tester, _eight);
      final step = Pieces.parse(_eight) as SortStep;
      final came = <String>[];
      for (var n = 0; n < 8; n++) {
        final now = sortedNow(tester);
        came.add(now);
        final c = step.items.firstWhere((i) => i.de == now).column;
        await tester.tap(column(c));
        for (var t = 0; t < 300; t += 20) {
          await tester.pump(const Duration(milliseconds: 20));
        }
      }
      expect(came.toSet(), hasLength(8));
      // (The way on is there at once, the last words still in the air.)
      expect(log.answers, {0: true});
      expect(_weiter, findsOneWidget);
      await frames(tester, 1500);
      final columns = said(tester).where((s) => s.contains(': ')).toList();
      expect(columns, hasLength(3));
      for (final item in step.items) {
        expect(columns[item.column], contains(item.then!));
      }
      expect(tester.takeException(), isNull);
    });

    for (final reduce in [false, true]) {
      testWidgets('a second tap within 250 ms changes nothing, one after '
          '300 ms counts${reduce ? ', with reduce motion too' : ''}', (
        tester,
      ) async {
        await open(tester, _eight, reduceMotion: reduce);
        final step = Pieces.parse(_eight) as SortStep;
        int right() =>
            step.items.firstWhere((i) => i.de == sortedNow(tester)).column;
        final first = sortedNow(tester);
        await tester.tap(column(right()));
        await tester.pump();
        // (The next one is there for a screen reader, too.)
        final second = sortedNow(tester);
        expect(second, isNot(first));
        for (var t = 0; t < 240; t += 40) {
          await tester.tap(column(t ~/ 40 % 3));
          await tester.pump(const Duration(milliseconds: 40));
          expect(sortedNow(tester), second);
        }
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tap(column(right()));
        await tester.pump();
        expect(sortedNow(tester), isNot(second));
        await tester.pump(const Duration(seconds: 2));
      });
    }

    testWidgets('a table of endings as fast; one that turns into the right '
        'one holds nobody up', (tester) async {
      final log = await open(tester, _endings);
      for (final i in [0, 2, 2, 3]) {
        await tester.tap(ending(i));
        await tester.pump(const Duration(milliseconds: 100));
        // A slip.
        await tester.tap(ending(0));
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(log.answers, {0: false});
      expect(_weiter, findsOneWidget);
      // (The second row's is still on its way to be the right one.)
      expect(said(tester), contains('du: lern … '));
      await frames(tester, 1600);
      expect(
        said(tester),
        containsAll([
          'ich: lerne',
          'du: lernst, noch nicht',
          'er, sie, es: lernt',
          'wir: lernen',
        ]),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('"Weiter" a moment after "Prüfen" was a slip', (tester) async {
      final log = await open(tester, _build);
      for (final tile in ['schwimmen', 'gut', 'schon', 'kann']) {
        await tester.tap(cardOf(tile));
        await frames(tester, 300);
      }
      await tester.tap(pruefen());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Weiter'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(log.nexts, isEmpty);
      await tester.tap(find.text('Weiter'));
      expect(log.firsts, [false]);
    });

    for (final kind in kinds.where((kind) => !kind.say)) {
      testWidgets('"Weiß nicht" tapped twice doesn\'t leave out what it shows: '
          '${kind.name}', (tester) async {
        var left = 0;
        final answers = <Recall>[];
        await openKind(
          tester,
          kind,
          cues: StepCues.alone(onNext: () => left++),
          onAnswer: answers.add,
        );
        final place = tester.getCenter(find.text(PageFoot.unsure));
        // (In a table one word, or one ending, is given up at a time.)
        final many = kind.write
            ? 1
            : switch (kind.exercise) {
                SortStep(:final items) => items.length,
                EndingsStep(:final rows) => rows.length,
                _ => 1,
              };
        for (var given = 0; given < many; given++) {
          expect(answers, isEmpty);
          for (var i = 0; i < 2; i++) {
            await tester.tapAt(place);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 130));
          }
        }
        expect(answers, [Recall.notYet]);
        expect(left, 0);
        // But whoever has seen it goes on when they like.
        keyboard(tester, 0);
        await frames(tester, 300);
        await tester.tap(find.text('Weiter'));
        expect(left, 1);
        await frames(tester, 3000);
      });
    }
  });

  group('thrown at 800 pt/s it docks', () {
    testWidgets('a gap and an article', (tester) async {
      for (final (data, word) in [(_gap, 'dem'), (_article, 'die')]) {
        final log = await open(tester, data);
        await tester.flingFrom(at(tester, word), const Offset(0, -60), 800);
        await tester.pump();
        expect(log.answers, {0: true});
        await frames(tester, 900);
        expect(
          (at(tester, word) - placeOf(tester, 0).center).distance,
          lessThan(0.5),
        );
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a tile of a sentence, into the next empty place', (
      tester,
    ) async {
      final log = await open(tester, _build);
      for (final tile in ['schon', 'gut']) {
        await tester.flingFrom(at(tester, tile), const Offset(0, -60), 800);
        await frames(tester, 900);
      }
      expect(built(tester, ['kann', 'schon', 'gut', 'schwimmen']), [
        'schon',
        'gut',
      ]);
      expect(log.answers, isEmpty);
    });

    testWidgets('a word to sort, into the column it was thrown at', (
      tester,
    ) async {
      await open(tester, _eight);
      for (final c in [0, 1, 2]) {
        final now = sortedNow(tester);
        final word = tester.getCenter(find.byKey(const ValueKey('word')));
        final way = tester.getCenter(column(c)) - word;
        await tester.flingFrom(word, way * (60 / way.distance), 800);
        await tester.pump();
        expect(sortedNow(tester), isNot(now), reason: 'It is in a column.');
        await frames(tester, 1800);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('thrown right between two columns it isn\'t clear for which: '
        'it stays', (tester) async {
      await open(tester, _eight);
      final now = sortedNow(tester);
      final word = tester.getCenter(find.byKey(const ValueKey('word')));
      final between = Offset(
        tester.getRect(column(1)).left - 4,
        tester.getCenter(column(1)).dy,
      );
      final way = between - word;
      await tester.flingFrom(word, way * (40 / way.distance), 800);
      await frames(tester, 900);
      expect(sortedNow(tester), now);
    });

    testWidgets('an ending, onto the open stem', (tester) async {
      await open(tester, _endings);
      await tester.flingFrom(
        tester.getCenter(ending(0)),
        const Offset(0, -60),
        800,
      );
      await frames(tester, 900);
      expect(said(tester), contains('ich: lerne'));
    });
  });

  group('let go early it goes home', () {
    testWidgets('and nothing is answered', (tester) async {
      for (final (data, word) in [
        (_gap, 'dem'),
        (_article, 'die'),
        (_build, 'gut'),
      ]) {
        final log = await open(tester, data);
        final home = rectOf(tester, word);
        final finger = await carry(tester, home.center, const Offset(10, -40));
        expect(rectOf(tester, word), isAt(home.shift(const Offset(10, -40))));
        await letGo(tester, finger);
        // (On its way, not at once.)
        await tester.pump(const Duration(milliseconds: 16));
        expect(rectOf(tester, word), isNot(home));
        await frames(tester, 1500);
        expect(rectOf(tester, word), home);
        expect(lookOf(tester, word), CardLook.offered);
        expect(log.answers, isEmpty);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a word to sort and an ending, too', (tester) async {
      var log = await open(tester, _eight);
      final now = sortedNow(tester);
      final word = tester.getCenter(find.byKey(const ValueKey('word')));
      var finger = await carry(tester, word, const Offset(-30, 40));
      dynamic tile() => tilesOf(
        tester,
        'SortWordPainter',
      ).firstWhere((p) => p.word.row == null);
      final Offset held = tile().word.body.at as Offset;
      await letGo(tester, finger);
      await frames(tester, 1200);
      expect(sortedNow(tester), now);
      expect(
        (tile().word.body.at as Offset) - held,
        offsetMoreOrLessEquals(const Offset(30, -40), epsilon: 0.5),
      );
      await tester.pumpWidget(const SizedBox());

      log = await open(tester, _endings);
      finger = await carry(
        tester,
        tester.getCenter(ending(0)),
        const Offset(0, -40),
      );
      expect(tilesOf(tester, '_TilePainter'), hasLength(1));
      await letGo(tester, finger);
      await frames(tester, 1200);
      expect(tilesOf(tester, '_TilePainter'), isEmpty);
      expect(said(tester), contains('ich: lern … '));
      expect(log.answers, isEmpty);
    });

    testWidgets('thrown back down, it isn\'t to stay', (tester) async {
      final log = await open(tester, _gap);
      final home = rectOf(tester, 'den');
      final gap = placeOf(tester, 0).center;
      final finger = await tester.startGesture(home.center);
      final way = gap - home.center;
      for (var i = 1; i <= 10; i++) {
        await finger.moveBy(
          way / 10,
          timeStamp: Duration(milliseconds: 16 * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      for (var i = 1; i <= 4; i++) {
        await finger.moveBy(
          const Offset(0, 12),
          timeStamp: Duration(milliseconds: 160 + 12 * i),
        );
      }
      await finger.up(timeStamp: const Duration(milliseconds: 210));
      await frames(tester, 1500);
      expect(log.answers, isEmpty);
      expect(rectOf(tester, 'den'), home);
    });

    testWidgets('a finger that is taken away answers nothing', (tester) async {
      for (final data in [_gap, _eight, _endings]) {
        final log = await open(tester, data);
        final (from, to) = switch (data) {
          _gap => (at(tester, 'dem'), placeOf(tester, 0).center),
          _eight => (
            tester.getCenter(find.byKey(const ValueKey('word'))),
            tester.getCenter(column(0)),
          ),
          _ => (
            tester.getCenter(ending(0)),
            tester.getCenter(ending(0)) - const Offset(0, 300),
          ),
        };
        final finger = await carry(tester, from, to - from);
        await finger.cancel();
        await frames(tester, 1500);
        expect(log.answers, isEmpty);
        expect(said(tester).where((s) => s.contains(': ')), switch (data) {
          _endings => everyElement(contains(' … ')),
          _ => isEmpty,
        });
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('in the hand', () {
    testWidgets('it follows one to one, a little larger, over a deeper '
        'shadow, above everything', (tester) async {
      await open(tester, _gap);
      final home = rectOf(tester, 'dem');
      final finger = await carry(tester, home.center, const Offset(30, 90));
      await frames(tester, 200);
      expect(rectOf(tester, 'dem'), isAt(home.shift(const Offset(30, 90))));
      final inside = find.descendant(
        of: cardOf('dem'),
        matching: find.byType(ScaleTransition),
      );
      expect(
        tester.widget<ScaleTransition>(inside.first).scale.value,
        InHand.lift,
      );
      final shadows = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: cardOf('dem'),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map(
            (d) => switch (d.decoration) {
              BoxDecoration(:final boxShadow) => boxShadow,
              ShapeDecoration(:final shadows) => shadows,
              _ => null,
            },
          )
          .nonNulls;
      expect(shadows.single, hasLength(2));
      // (Over the foot, too: the page's last child is drawn first.)
      final foot = tester.getRect(find.byType(PageFoot));
      expect(foot.overlaps(rectOf(tester, 'dem')), isTrue);
      final page = tester.widget<Column>(
        find
            .ancestor(of: find.byType(PageFoot), matching: find.byType(Column))
            .first,
      );
      expect(page.verticalDirection, VerticalDirection.up);
      expect(page.children.first, isA<PageFoot>());
      await letGo(tester, finger);
      await frames(tester, 1500);
      expect(rectOf(tester, 'dem'), home);
    });

    testWidgets('within 72 pt the gap opens to the width of the word, and '
        'what stands beside it makes room', (tester) async {
      await open(tester, const {
        'type': 'gap',
        'sentence': 'Ich ___ gern.',
        'options': ['schwimme', 'schwimmt', 'schwimmst'],
      });
      final home = rectOf(tester, 'schwimme');
      final place = placeOf(tester, 0);
      Rect gern() => tester.getRect(find.byKey(const ValueKey('word-1')));
      final beside = gern();
      // Not yet.
      final far = place.center + const Offset(0, 76);
      final finger = await carry(tester, home.center, far - home.center);
      await frames(tester, 700);
      expect(placeOf(tester, 0), isAt(place));
      // Now.
      await move(tester, finger, const Offset(0, -8));
      await frames(tester, 700);
      final wide = placeOf(tester, 0);
      expect(wide.width, greaterThan(place.width + 30));
      expect(wide.left, closeTo(place.left, 0.5));
      expect(gern().left - beside.left, closeTo(wide.width - place.width, 0.5));
      // It isn't let go of for a hair, but further off it closes again.
      await move(tester, finger, const Offset(0, 8));
      await frames(tester, 700);
      expect(placeOf(tester, 0), isAt(wide));
      await move(tester, finger, const Offset(0, 8));
      await frames(tester, 700);
      expect(placeOf(tester, 0), isAt(place));
      expect(gern(), isAt(beside));
      // Let go in it, it is exactly as wide as that.
      await move(tester, finger, place.center - at(tester, 'schwimme'));
      await letGo(tester, finger);
      await frames(tester, 900);
      expect(rectOf(tester, 'schwimme').width, closeTo(wide.width, 0.5));
      await frames(tester, 2000);
    });

    testWidgets(
      'of a sentence\'s places the nearest one opens, and only that',
      (tester) async {
        await open(tester, _build);
        Future<List<double>> wide(TestGesture finger, Offset to) async {
          await move(tester, finger, to - at(tester, 'schwimmen'));
          await frames(tester, 700);
          return [for (var i = 0; i < 4; i++) placeOf(tester, i).width];
        }

        final narrow = placeOf(tester, 0).width;
        final finger = await carry(
          tester,
          at(tester, 'schwimmen'),
          const Offset(0, -20),
        );
        for (var i = 0; i < 4; i++) {
          final now = await wide(finger, placeOf(tester, i).center);
          for (final (n, w) in now.indexed) {
            expect(w, n == i ? greaterThan(narrow + 30) : closeTo(narrow, 0.5));
          }
        }
        expect(
          await wide(finger, const Offset(195, 720)),
          everyElement(closeTo(narrow, 0.5)),
        );
        await letGo(tester, finger);
        await tester.pump(const Duration(seconds: 2));
      },
    );

    testWidgets('it goes on with the speed the finger had', (tester) async {
      await open(tester, _gap);
      final home = rectOf(tester, 'dem');
      await tester.flingFrom(home.center, const Offset(0, 80), 1200);
      await tester.pump();
      final let = rectOf(tester, 'dem').center.dy;
      // (Down, away from where it goes: the spring takes that up.)
      await tester.pump(const Duration(milliseconds: 16));
      final first = rectOf(tester, 'dem').center.dy - let;
      expect(first, inInclusiveRange(1200 * 0.016 * 0.7, 1200 * 0.016 * 1.05));
      await frames(tester, 1500);
      expect(rectOf(tester, 'dem'), home);
    });

    testWidgets('another finger can tap meanwhile, and picks up nothing', (
      tester,
    ) async {
      await open(tester, _build);
      const tiles = ['kann', 'schon', 'gut', 'schwimmen'];
      final finger = await carry(
        tester,
        at(tester, 'kann'),
        const Offset(20, 60),
      );
      final held = rectOf(tester, 'kann');
      await tester.tap(cardOf('gut'));
      await frames(tester, 900);
      expect(built(tester, tiles), ['gut']);
      expect(rectOf(tester, 'kann'), held);
      // It goes before that now.
      final to = placeOf(tester, 0).center;
      await move(tester, finger, to - held.center);
      await letGo(tester, finger);
      await frames(tester, 900);
      expect(built(tester, tiles), ['kann', 'gut']);
    });

    testWidgets('a page that is measured anew puts everything where it '
        'belongs', (tester) async {
      for (final data in [_gap, _build, _eight, _endings]) {
        final log = await open(tester, data);
        // One in the air, one in the hand.
        switch (data) {
          case _gap:
            break;
          case _build:
            await tester.tap(cardOf('kann'));
          case _eight:
            final step = Pieces.parse(_eight) as SortStep;
            final now = sortedNow(tester);
            final c = step.items.firstWhere((i) => i.de == now).column;
            await tester.tap(column((c + 1) % 3));
          case _:
            await tester.tap(ending(1));
        }
        await tester.pump(const Duration(milliseconds: 260));
        final from = switch (data) {
          _gap => at(tester, 'dem'),
          _build => at(tester, 'gut'),
          _eight => tester.getCenter(find.byKey(const ValueKey('word'))),
          _ => tester.getCenter(ending(0)),
        };
        final finger = await carry(tester, from, const Offset(20, -30));
        tester.view.physicalSize = const Size(375, 667) * 3;
        await tester.pump();
        expect(tester.takeException(), isNull);
        await finger.moveBy(const Offset(0, -5));
        await finger.up();
        await frames(tester, 2500);
        expect(tester.takeException(), isNull);
        expect(log.answers, isEmpty);
        switch (data) {
          case _build:
            expect(built(tester, ['kann', 'schon', 'gut', 'schwimmen']), [
              'kann',
            ]);
          case _eight:
            // (One column has a word; what is asked now says how that went.)
            expect(
              said(
                tester,
              ).where((s) => s.contains(': ') && !s.startsWith('Noch nicht: ')),
              hasLength(1),
            );
          case _endings:
            expect(said(tester), contains('ich: lerne, noch nicht'));
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('a sentence to build', () {
    const tiles = ['kann', 'schon', 'gut', 'schwimmen'];

    Future<void> drag(WidgetTester tester, String tile, Offset to) async {
      final from = at(tester, tile);
      final finger = await carry(tester, from, to - from);
      await letGo(tester, finger);
      await frames(tester, 900);
    }

    testWidgets('can be built and put in order by hand; nothing is judged '
        'before "Prüfen"', (tester) async {
      final log = await open(tester, _build);
      await drag(tester, 'gut', placeOf(tester, 0).center);
      expect(built(tester, tiles), ['gut']);
      // Before that one: it makes room.
      await drag(tester, 'kann', placeOf(tester, 0).center);
      expect(built(tester, tiles), ['kann', 'gut']);
      // Between the two.
      await drag(tester, 'schon', placeOf(tester, 1).center);
      expect(built(tester, tiles), ['kann', 'schon', 'gut']);
      expect(pruefen(), findsNothing);
      await drag(tester, 'schwimmen', placeOf(tester, 3).center);
      expect(built(tester, tiles), tiles);
      // All of it stands, and nothing happens.
      await frames(tester, 6000);
      expect(log.answers, isEmpty);
      expect(pruefen(), findsOneWidget);
      // Moved in the sentence, and back.
      await drag(tester, 'gut', placeOf(tester, 0).center);
      expect(built(tester, tiles), ['gut', 'kann', 'schon', 'schwimmen']);
      expect(pruefen(), findsOneWidget);
      await drag(tester, 'gut', placeOf(tester, 2).center);
      expect(built(tester, tiles), tiles);
      await tester.tap(pruefen());
      await tester.pump();
      expect(log.answers, {0: true});
      await frames(tester, 400);
      for (final tile in tiles) {
        expect(lookOf(tester, tile), CardLook.right, reason: tile);
      }
    });

    testWidgets('all of it by tapping alone', (tester) async {
      final log = await open(tester, _build);
      Future<void> tap(String tile) async {
        await tester.tap(cardOf(tile));
        await frames(tester, 300);
      }

      for (final tile in ['schon', 'kann', 'gut', 'schwimmen']) {
        await tap(tile);
      }
      await frames(tester, 600);
      expect(built(tester, tiles), ['schon', 'kann', 'gut', 'schwimmen']);
      expect(pruefen(), findsOneWidget);
      // The first two back out (the others close up), then in again.
      await tap('schon');
      expect(pruefen(), findsNothing);
      await tap('kann');
      await frames(tester, 600);
      expect(built(tester, tiles), ['gut', 'schwimmen']);
      for (final tile in ['gut', 'schwimmen', ...tiles]) {
        await tap(tile);
      }
      await frames(tester, 600);
      expect(built(tester, tiles), tiles);
      expect(log.answers, isEmpty);
      await tester.tap(pruefen());
      await tester.pump();
      expect(log.answers, {0: true});
      await frames(tester, 3000);
    });

    testWidgets('taken out of a full one and carried away, it goes home and '
        '"Prüfen" with it; carried within it, "Prüfen" stays', (tester) async {
      await open(tester, _build);
      for (final tile in tiles) {
        await tester.tap(cardOf(tile));
        await frames(tester, 300);
      }
      await frames(tester, 700);
      final from = at(tester, 'schon');
      final finger = await carry(tester, from, const Offset(0, 20));
      expect(pruefen(), findsOneWidget);
      await move(tester, finger, const Offset(0, 330));
      expect(pruefen(), findsOneWidget);
      await letGo(tester, finger);
      await frames(tester, 900);
      expect(built(tester, tiles), ['kann', 'gut', 'schwimmen']);
      expect(pruefen(), findsNothing);
    });

    testWidgets('two tiles with the same word: each may stand in the other\'s '
        'place', (tester) async {
      final log = await open(tester, const {
        'type': 'build',
        'sentence': '___ ___ ___ ___.',
        'tiles': ['Die Frau', 'sieht', 'die', 'die'],
      });
      final same = find.byKey(const ValueKey('card-3'));
      for (final card in [
        cardOf('Die Frau'),
        cardOf('sieht'),
        same,
        find.byKey(const ValueKey('card-2')),
      ]) {
        await tester.tap(card);
        await frames(tester, 300);
      }
      await tester.tap(pruefen());
      await tester.pump();
      expect(log.answers, {0: true});
      await tester.pump(const Duration(seconds: 3));
    });
  });

  group('on every phone', () {
    for (final (size, scale) in [
      (const Size(390, 844), 1.0),
      (const Size(320, 568), 1.0),
      (const Size(320, 568), 1.6),
      (const Size(375, 667), 1.3),
    ]) {
      final on = '${size.width.round()} × ${size.height.round()} at $scale';
      testWidgets('$on: a finger that slips a little answers nothing', (
        tester,
      ) async {
        for (final data in [_gap, _article, _endings, _eight]) {
          final log = await open(tester, data, size: size, scale: scale);
          final froms = switch (data) {
            _gap => ['dem', 'den', 'der'].map((w) => at(tester, w)),
            _article => ['der', 'die', 'das'].map((w) => at(tester, w)),
            _endings => [
              for (var i = 0; i < 4; i++) tester.getCenter(ending(i)),
            ],
            _ => [tester.getCenter(find.byKey(const ValueKey('word')))],
          }.toList();
          for (final from in froms) {
            for (var a = 0; a < 8; a++) {
              final way = Offset.fromDirection(a * math.pi / 4, 22);
              final finger = await carry(tester, from, way);
              await letGo(tester, finger);
              await frames(tester, 1000);
            }
          }
          expect(log.answers, isEmpty);
          expect(
            said(tester).where((s) => s.contains(': ')),
            data == _endings ? everyElement(contains(' … ')) : isEmpty,
          );
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('$on: a sentence is built and judged where it stands, '
          'scrolled or not', (tester) async {
        final log = await open(tester, _build, size: size, scale: scale);
        const tiles = ['kann', 'schon', 'gut', 'schwimmen'];
        for (final tile in tiles.reversed) {
          await tester.tap(cardOf(tile));
          await frames(tester, 700);
        }
        // Wherever it is seen it can be picked up: the last one goes home.
        await tester.tap(cardOf('kann'));
        await frames(tester, 900);
        expect(pruefen(), findsNothing);
        await tester.tap(cardOf('kann'));
        await frames(tester, 900);
        await tester.tap(pruefen());
        await frames(tester, 2500);
        expect(log.answers, {0: false});
        for (final (i, tile) in tiles.indexed) {
          expect(
            (at(tester, tile) - placeOf(tester, i).center).distance,
            lessThan(0.5),
            reason: tile,
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('going on by itself', () {
    for (final (name, data, answer) in [
      ('a gap', _gap, 'dem'),
      ('a choice', _choice, 'Ich trinke Tee.'),
      ('a sentence to change', _heute, 'v'),
    ]) {
      Future<void> pick(WidgetTester tester) => tester.tap(switch (data) {
        _heute => find.byKey(ValueKey('change-$answer')),
        _choice => replyOf(answer),
        _ => cardOf(answer),
      });

      testWidgets('$name: as before', (tester) async {
        final log = await open(tester, data);
        await pick(tester);
        await frames(tester, 6000);
        expect(log.firsts, [true]);
      });

      testWidgets('$name: a finger on the paper stops it, the page waits for '
          '"Weiter"', (tester) async {
        final log = await open(tester, data);
        await pick(tester);
        // (A choice's card is the paper once it has opened.)
        await frames(tester, switch (data) {
          _heute => 1100,
          _choice => 700,
          _ => 500,
        });
        expect(log.nexts, isEmpty);
        await tester.tapAt(
          tester.getRect(find.byType(PagePaper)).topRight +
              const Offset(-12, 12),
        );
        await frames(tester, 12000);
        expect(log.nexts, isEmpty);
        await tester.tap(_weiter);
        expect(log.firsts, [true]);
      });

      testWidgets('$name: with a screen reader it never does', (tester) async {
        final log = await open(tester, data, reader: true);
        await pick(tester);
        await frames(tester, 12000);
        expect(log.answers, {0: true});
        expect(log.nexts, isEmpty);
      });
    }

    testWidgets('a finger on the task or on "Weiter" isn\'t on the paper', (
      tester,
    ) async {
      final log = await open(tester, _gap);
      await tester.tap(cardOf('dem'));
      await frames(tester, 500);
      await tester.tapAt(tester.getCenter(find.byType(PageTask)));
      await frames(tester, 6000);
      expect(log.firsts, [true]);
    });
  });

  group('what the hand feels', () {
    const click = 'HapticFeedbackType.selectionClick';
    const light = 'HapticFeedbackType.lightImpact';
    const well = 'HapticFeedbackType.successNotification';

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      final right = platform == TargetPlatform.iOS ? well : light;
      testWidgets('picked up, the gap opens, it docks, and it is right '
          '(${platform.name})', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        final felt = recordHaptics(tester);
        await open(tester, _gap);
        felt.clear();
        final from = at(tester, 'dem');
        final finger = await carry(
          tester,
          from,
          placeOf(tester, 0).center + const Offset(0, 40) - from,
        );
        expect(felt, [click, click]);
        await letGo(tester, finger);
        await frames(tester, 900);
        expect(felt, [click, click, light, right]);
        await frames(tester, 6000);
        debugDefaultTargetPlatformOverride = null;
      });
    }

    testWidgets('nothing for a wrong one', (tester) async {
      final felt = recordHaptics(tester);
      await open(tester, _gap);
      felt.clear();
      await tester.tap(cardOf('den'));
      await frames(tester, 2000);
      expect(felt, [click]);
    });

    testWidgets('each tile of a sentence as it docks, tapped or carried; '
        'nothing as it goes back out', (tester) async {
      final felt = recordHaptics(tester);
      final log = await open(tester, _build);
      felt.clear();
      for (final word in ['kann', 'schon']) {
        await tester.tap(cardOf(word));
        await frames(tester, 900);
      }
      expect(felt, [click, light, click, light]);
      felt.clear();
      await tester.tap(cardOf('schon'));
      await frames(tester, 900);
      expect(felt, [click]);
      felt.clear();
      final from = at(tester, 'gut');
      final finger = await carry(
        tester,
        from,
        placeOf(tester, 1).center + const Offset(0, 6) - from,
      );
      await letGo(tester, finger);
      await frames(tester, 900);
      expect(felt.first, click);
      expect(felt.last, light);
      expect(felt.where((f) => f == light), hasLength(1));
      expect(log.answers, isEmpty);
    });

    testWidgets('each word that is right as it docks in its column, the last '
        'one for all of them', (tester) async {
      final felt = recordHaptics(tester);
      await open(tester, _eight);
      final step = Pieces.parse(_eight) as SortStep;
      felt.clear();
      for (var n = 0; n < 8; n++) {
        final now = sortedNow(tester);
        final c = step.items.firstWhere((i) => i.de == now).column;
        await tester.tap(column(c));
        await frames(tester, 900);
      }
      expect(felt.where((f) => f != click), [
        for (var n = 0; n < 8; n++) light,
      ]);
    });
  });

  group('with reduce motion', () {
    testWidgets('it can still be carried, and stands at once', (tester) async {
      final log = await open(tester, _gap, reduceMotion: true);
      final home = rectOf(tester, 'dem');
      final to = placeOf(tester, 0).center;
      var finger = await carry(tester, home.center, const Offset(0, -30));
      expect(rectOf(tester, 'dem'), home.shift(const Offset(0, -30)));
      await letGo(tester, finger);
      expect(rectOf(tester, 'dem'), home);
      finger = await carry(tester, home.center, to - home.center);
      await letGo(tester, finger);
      expect(log.answers, {0: true});
      await tester.pump();
      expect(
        (at(tester, 'dem') - placeOf(tester, 0).center).distance,
        lessThan(0.5),
      );
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a sort and a table, too', (tester) async {
      await open(tester, _eight, reduceMotion: true);
      final word = tester.getCenter(find.byKey(const ValueKey('word')));
      var finger = await carry(
        tester,
        word,
        tester.getCenter(column(0)) - word,
      );
      await letGo(tester, finger);
      expect(said(tester).where((s) => s.contains(': ')), hasLength(1));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(const SizedBox());

      await open(tester, _endings, reduceMotion: true);
      final from = tester.getCenter(ending(0));
      finger = await tester.startGesture(from);
      final row = tester.getCenter(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.attributedLabel?.string == 'ich: lern … ',
        ),
      );
      await move(tester, finger, Offset(230 - from.dx, row.dy - from.dy));
      await letGo(tester, finger);
      expect(said(tester), contains('ich: lerne'));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.transientCallbackCount, 0);
    });
  });
}
