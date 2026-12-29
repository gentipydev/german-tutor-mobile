// A sort into two columns is a deck of cards (2026-12-23): swiped, thrown,
// carried into a column, or a column tapped. No card is lost however fast they
// go, a wrong one shows where it belongs, and the end shows which ones those
// were.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/theme/theme_context.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/in_hand.dart';
import 'package:german_tutor_mobile/widgets/exercise/verdict.dart';
import 'package:german_tutor_mobile/widgets/grammar/answer_parts.dart';
import 'package:german_tutor_mobile/widgets/grammar/deck_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/sort_base.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';

import '../course/course_harness.dart';
import '../exercise/finger.dart';
import '../topics/topic_harness.dart';
import 'deck_fits.dart';

const _perfekt = {
  'type': 'grammar.sort',
  'prompt': 'Welches Wort hilft im Perfekt?',
  'en': 'Which word helps to make the perfect?',
  'columns': [
    {'de': 'haben'},
    {'de': 'sein'},
  ],
  'items': [
    {'de': 'tanzen', 'en': 'to dance', 'then': 'hat getanzt', 'column': 0},
    {'de': 'lachen', 'en': 'to laugh', 'then': 'hat gelacht', 'column': 0},
    {'de': 'malen', 'en': 'to paint', 'then': 'hat gemalt', 'column': 0},
    {'de': 'putzen', 'en': 'to clean', 'then': 'hat geputzt', 'column': 0},
    {'de': 'wandern', 'en': 'to hike', 'then': 'ist gewandert', 'column': 1},
    {'de': 'reisen', 'en': 'to travel', 'then': 'ist gereist', 'column': 1},
    {'de': 'klettern', 'en': 'to climb', 'then': 'ist geklettert', 'column': 1},
    {'de': 'rennen', 'en': 'to run', 'then': 'ist gerannt', 'column': 1},
  ],
  'why': {
    'de': 'Von hier nach dort: mit sein',
    'en': 'From here to there: with sein',
  },
};

/// The same, but nothing says what decides.
final _bare = {..._perfekt}..remove('why');

final _step = Pieces.parse(_perfekt) as SortStep;

Future<StepRecorder> open(
  WidgetTester tester, {
  Map<String, Object?> data = _perfekt,
  bool reduceMotion = false,
  bool help = true,
  double scale = 1,
  Size size = const Size(390, 844),
}) async {
  final log = StepRecorder();
  await show(
    tester,
    page(
      SingleStepView(
        step: Pieces.parse(data),
        help: help,
        seed: 3,
        rule: null,
        cues: log.cues,
        onAnswer: (right) => log.answer(0, right),
      ),
    ),
    reduceMotion: reduceMotion,
    textScale: scale,
    size: size,
  );
  await frames(tester, 1300);
  return log;
}

Finder column(int c) => find.byKey(ValueKey('column-$c'));

/// What a finger finds of the first card, where it is seen.
final _card = find.descendant(
  of: find.byKey(const ValueKey('word')),
  matching: find.byType(Grip),
);
Finder get _weiter => find.text('Weiter').hitTestable();

List<SortWordPainter> _painters(WidgetTester tester) =>
    sortPainters(tester).toList();

/// Where the room begins that all places are measured from.
Offset _room(WidgetTester tester) => tester.getTopLeft(sortWords.first);

/// The cards that are still to be sorted, the first one last.
List<SortWord> _deck(WidgetTester tester) => [
  for (final p in _painters(tester))
    if (!p.sorted) p.word,
];
SortWord _wordOf(WidgetTester tester, String de) =>
    _painters(tester).map((p) => p.word).firstWhere((w) => w.item.de == de);
SortSheet _sheet(WidgetTester tester) => _painters(tester).first.sheet;

int _rightOf(String de) => _step.items.firstWhere((i) => i.de == de).column;

/// What a screen reader is given anywhere on the page.
List<String> _said(WidgetTester tester) => [
  for (final s in tester.widgetList<Semantics>(find.byType(Semantics)))
    ?s.properties.attributedLabel?.string,
];

/// The first card is thrown to its side, or to the [wrong] one; which it was.
Future<String> swipe(WidgetTester tester, {bool wrong = false}) async {
  final de = sortedNow(tester);
  final to = (_rightOf(de) == 0) == wrong ? 1.0 : -1.0;
  await tester.flingFrom(tester.getCenter(_card), Offset(60 * to, -5), 1200);
  await tester.pump();
  return de;
}

/// How much of the accent column [c] has taken.
double _tint(WidgetTester tester, int c) {
  final box = tester.widget<AnimatedContainer>(
    find.descendant(of: column(c), matching: find.byType(AnimatedContainer)),
  );
  final context = tester.element(column(c));
  final look = exerciseLook(
    CardLook.offered,
    scheme: context.colors,
    tutor: context.tutorColors,
  );
  final fill = (box.decoration! as BoxDecoration).color!;
  for (var a = 0; a <= 100; a++) {
    final mixed = Color.alphaBlend(
      context.colors.primary.withValues(alpha: a / 100),
      look.fill,
    );
    if ((mixed.r - fill.r).abs() < 0.004 && (mixed.b - fill.b).abs() < 0.004) {
      return a / 100;
    }
  }
  fail('no tint of the accent: $fill');
}

void main() {
  testWidgets('two columns are a deck, three are not', (tester) async {
    await open(tester);
    expect(find.byType(SortDeck), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await open(
      tester,
      data: {
        ..._perfekt,
        'columns': const [
          {'de': 'haben'},
          {'de': 'sein'},
          {'de': 'beides'},
        ],
      },
    );
    expect(find.byType(SortDeck), findsNothing);
    expect(find.byType(PagePaper), findsOneWidget);
  });

  group('eight cards in under four seconds, none lost:', () {
    for (final (name, taps) in [('swiped', false), ('tapped', true)]) {
      testWidgets(name, (tester) async {
        final log = await open(tester);
        final began = tester.binding.clock.now();
        final came = <String>[];
        for (var n = 0; n < 8; n++) {
          expect(log.answers, isEmpty);
          if (taps) {
            came.add(sortedNow(tester));
            await tester.tap(column(_rightOf(came.last)));
          } else {
            came.add(await swipe(tester));
          }
          await frames(tester, 270);
        }
        final took = tester.binding.clock.now().difference(began);
        expect(took, lessThan(const Duration(seconds: 4)));
        expect(came.toSet(), hasLength(8));
        expect(log.answers, {0: true});
        // (The way on is there at once, whatever still flies.)
        expect(_weiter, findsOneWidget);
        await frames(tester, 1500);
        final holds = [
          for (var c = 0; c < 2; c++)
            _said(tester)
                .firstWhere((s) => s.startsWith('${_step.columns[c].de}: '))
                .split(': ')
                .last
                .split(', ')
                .toSet(),
        ];
        expect(holds, [
          for (var c = 0; c < 2; c++)
            {
              for (final i in _step.items)
                if (i.column == c) i.then,
            },
        ]);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a card let go sooner than 250 ms after the last answer waits '
        'for that, and flies then', (tester) async {
      final log = await open(tester);
      await tester.tap(column(_rightOf(sortedNow(tester))));
      await tester.pump();
      await frames(tester, 90);
      final second = await swipe(tester);
      expect(sortedNow(tester), second);
      expect(_deck(tester).last.row, isNull);
      await frames(tester, 150);
      expect(sortedNow(tester), isNot(second));
      await frames(tester, 1200);
      expect(_wordOf(tester, second).right, isTrue);
      expect(log.answers, isEmpty);
    });
  });

  group('one wrong', () {
    testWidgets('goes to the column that was picked, stops at its edge for '
        '0.26 s, and glides over to its own', (tester) async {
      await open(tester);
      final de = await swipe(tester, wrong: true);
      final word = _wordOf(tester, de), sheet = _sheet(tester);
      final own = _rightOf(de);
      final door = sheet.doorOf(1 - own).center;
      var stops = 0, came = 0;
      for (var t = 0; t < 1600; t += 10) {
        await tester.pump(const Duration(milliseconds: 10));
        if ((word.body.at - door).distance < 12) stops += 10;
        // (It doesn't become the finished form before it leaves.)
        if (stops > 0 && stops < 240) expect(word.turning, isFalse);
        if (word.there && came == 0) came = t;
      }
      expect(stops, inInclusiveRange(250, 360));
      expect(came, inInclusiveRange(700, 1300));
      expect(word.body.at, sheet.rowOf(own, word.row!).center);
      expect(word.turn.value, 1);
    });

    testWidgets('and the end shows which ones those were: they stand there as '
        'everything that was put right, not in sage', (tester) async {
      final log = await open(tester);
      final wrong = <String>{};
      for (var n = 0; n < 8; n++) {
        final de = await swipe(tester, wrong: n == 1 || n == 6);
        if (n == 1 || n == 6) wrong.add(de);
        await frames(tester, 270);
      }
      expect(log.answers, {0: false});
      await frames(tester, 2500);
      expect({
        for (final p in _painters(tester))
          if (p.look.broken) p.word.item.de,
      }, wrong);
      final context = tester.element(_weiter);
      for (final SortWordPainter(:look) in _painters(tester)) {
        final its = exerciseLook(
          look.broken ? CardLook.reveal : CardLook.right,
          scheme: context.colors,
          tutor: context.tutorColors,
        );
        expect((look.fill, look.edge, look.ink), (its.fill, its.edge, its.ink));
      }
      expect(verdictOf(tester), Verdict.some);
    });

    testWidgets('"Weiß nicht" sends a card straight to its own', (
      tester,
    ) async {
      final log = await open(tester);
      final de = sortedNow(tester);
      await tester.tap(find.text('Weiß nicht').hitTestable());
      await tester.pump();
      final word = _wordOf(tester, de);
      await frames(tester, 900);
      expect((word.there, word.right), (true, false));
      expect(word.item.column, _rightOf(de));
      expect(log.answers, isEmpty);
    });
  });

  group('the deck', () {
    testWidgets('the first card has its word in 36 pt, on a small phone in 30; '
        'two more lie under it, each 9 pt lower and 5 % smaller', (
      tester,
    ) async {
      for (final (phone, letters, size) in const [
        (Size(390, 844), 36, Size(264, 168)),
        (Size(320, 568), 30, Size(212, 112)),
      ]) {
        await open(tester, size: phone);
        final [third, second, first] = _deck(tester);
        expect(_sheet(tester).big.style.fontSize, letters);
        expect(first.item.de, sortedNow(tester));
        final card = first.body.rect;
        expect(card.size, size);
        for (final (d, under) in [second, third].indexed) {
          final off = under.body.rect.center - card.center;
          expect(off, Offset(0, 9.0 * (d + 1)));
          expect(
            under.body.rect.width,
            moreOrLessEquals(card.width * (1 - 0.05 * (d + 1))),
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('as one leaves, the others come up', (tester) async {
      await open(tester);
      final [third, second, first] = _deck(tester);
      final places = [for (final w in _deck(tester)) w.body.rect];
      await swipe(tester);
      await frames(tester, 900);
      final now = _deck(tester);
      expect(now, hasLength(3));
      expect(now.skip(1), [third, second]);
      expect(now, isNot(contains(first)));
      for (final (i, word) in now.indexed) {
        expect(word.body.rect, rectMoreOrLessEquals(places[i], epsilon: 0.1));
        expect(word.rise.value, 1);
      }
    });

    testWidgets('it comes in from below, one card after the other, and the '
        'one that is asked last', (tester) async {
      final log = StepRecorder();
      await show(
        tester,
        page(
          SingleStepView(
            step: _step,
            help: true,
            seed: 3,
            rule: null,
            cues: log.cues,
            onAnswer: (right) => log.answer(0, right),
          ),
        ),
      );
      await frames(tester, 200);
      final [third, second, first] = _deck(tester);
      expect(third.rise.value, greaterThan(second.rise.value));
      expect(second.rise.value, greaterThan(first.rise.value));
      expect(first.rise.value, greaterThan(0));
      // (A tap that comes before one can read it is for nothing; a swipe is
      // not.)
      await tester.tap(column(0), warnIfMissed: false);
      await tester.pump();
      expect(_deck(tester).last, first);
      await tester.flingFrom(tester.getCenter(_card), const Offset(60, 0), 900);
      await frames(tester, 400);
      expect(first.row, isNotNull);
      expect(_deck(tester).last, second);
    });

    testWidgets('as it comes in no word shines through the card over it; it is '
        'there as soon as that card is', (tester) async {
      await show(
        tester,
        page(
          SingleStepView(
            step: _step,
            help: true,
            seed: 3,
            rule: null,
            cues: StepRecorder().cues,
            onAnswer: (_) {},
          ),
        ),
      );
      // The cards, the first one last, and whether each has its word.
      List<bool> worded() => [
        for (final e in sortWords.evaluate())
          ((paints..paragraph()) as Matcher).matches(e.renderObject, {}),
      ];
      bool all(SortWord card) => card.rise.value == 1;
      var alone = 0, before = 0;
      for (var ms = 0; ms < 700; ms += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        final [third, second, first] = _deck(tester);
        final words = worded();
        if (words.last && !words[1]) alone++;
        if (!words.last && first.rise.value == 0) before++;
        if (words[1]) expect(first.rise.value, greaterThan(0.5));
        if (words[0]) expect(second.rise.value, greaterThan(0.5));
        if (all(first) && all(second) && all(third)) {
          expect(words, [true, true, true]);
        }
      }
      // (It wasn't there at once: the first card's word came by itself.)
      expect(alone, greaterThan(5));
      expect(before, greaterThan(3));
      expect(worded(), [true, true, true]);
    });
  });

  group('in the hand', () {
    testWidgets('a card follows the finger and leans, up to 6°; the column on '
        'its side takes up to 16 % of the accent', (tester) async {
      await open(tester);
      final word = _deck(tester).last, home = word.body.at;
      final finger = await tester.startGesture(tester.getCenter(_card));
      double lean() =>
          _painters(tester)
              .firstWhere((p) => identical(p.word, word))
              .sheet
              .leanOf(word) *
          180 /
          math.pi;
      expect(_tint(tester, 0), 0);
      await finger.moveBy(const Offset(-42, 7));
      await frames(tester, 200);
      expect(word.body.at, home + const Offset(-42, 7));
      expect(lean(), moreOrLessEquals(-42 * 0.035));
      expect(_tint(tester, 0), 0.08);
      expect(_tint(tester, 1), 0);
      await finger.moveBy(const Offset(-42, 0));
      await frames(tester, 200);
      expect(_tint(tester, 0), 0.16);
      await finger.moveBy(const Offset(-200, 0));
      await frames(tester, 200);
      expect(lean(), -6);
      expect(_tint(tester, 0), 0.16);
      await finger.moveBy(const Offset(284 + 63, 0));
      await frames(tester, 200);
      expect(lean(), moreOrLessEquals(63 * 0.035));
      expect(_tint(tester, 0), 0);
      expect(_tint(tester, 1), 0.12);
      await finger.cancel();
      await frames(tester, 1200);
      expect(word.body.at, home);
      expect(_tint(tester, 1), 0);
      expect(word.row, isNull);
    });

    testWidgets('let go before 84 pt it goes back, past them it goes to that '
        'side', (tester) async {
      for (final (dx, column) in [(80, null), (-80, null), (88, 1), (-88, 0)]) {
        await open(tester);
        final word = _deck(tester).last, home = word.body.at;
        final finger = await carry(
          tester,
          tester.getCenter(_card),
          Offset(dx.toDouble(), 5),
        );
        await letGo(tester, finger);
        expect(word.row == null, column == null, reason: '$dx');
        if (column == null) {
          await frames(tester, 1200);
          expect(word.body.at, home);
        } else {
          expect(word.right, column == word.item.column, reason: '$dx');
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('carried down into a column it is for that one', (
      tester,
    ) async {
      for (final c in [0, 1]) {
        await open(tester);
        final word = _deck(tester).last;
        final box = tester.getRect(column(c));
        // (Not as far aside as a swipe.)
        final to = Offset(195 + (c == 0 ? -40 : 40), box.top + 60);
        final from = tester.getCenter(_card);
        final finger = await carry(tester, from, to - from);
        await frames(tester, 200);
        expect(_tint(tester, c), 0.16);
        await letGo(tester, finger);
        expect(word.row, isNotNull);
        expect(word.right, c == word.item.column);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('thrown up, or back to where it was, it stays; thrown aside it '
        'flies on as fast as the finger', (tester) async {
      await open(tester);
      final word = _deck(tester).last, home = word.body.at;
      Future<void> stays() async {
        await frames(tester, 1200);
        expect(word.row, isNull);
        expect(word.body.at, home);
      }

      await tester.flingFrom(
        tester.getCenter(_card),
        const Offset(12, -60),
        900,
      );
      await stays();
      await tester.flingFrom(tester.getCenter(_card), const Offset(0, 60), 900);
      await stays();
      // (Carried to the left, and thrown back.)
      final at = tester.getCenter(_card);
      final finger = await tester.startGesture(at);
      var now = Duration.zero;
      for (var i = 0; i < 30; i++) {
        now += const Duration(milliseconds: 8);
        await finger.moveBy(Offset(i < 20 ? -6 : 5, 0), timeStamp: now);
      }
      await finger.up(timeStamp: now + const Duration(milliseconds: 4));
      await tester.pump();
      await stays();

      await tester.flingFrom(tester.getCenter(_card), const Offset(60, 0), 900);
      final from = word.body.at.dx;
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(word.body.at.dx - from, greaterThan(8));
      expect(word.row, isNotNull);
    });

    testWidgets('a pick is felt, and each time a side would count; a right '
        'word as it docks, a wrong one never', (tester) async {
      final felt = recordHaptics(tester);
      const click = 'HapticFeedbackType.selectionClick';
      const light = 'HapticFeedbackType.lightImpact';
      await open(tester);
      felt.clear();
      final finger = await tester.startGesture(tester.getCenter(_card));
      await tester.pump();
      expect(felt, [click]);
      await finger.moveBy(const Offset(-60, 0));
      expect(felt, [click]);
      await finger.moveBy(const Offset(-30, 0));
      expect(felt, [click, click]);
      await finger.moveBy(const Offset(-30, 0));
      expect(felt, [click, click]);
      await finger.moveBy(const Offset(210, 0));
      expect(felt, [click, click, click]);
      await finger.cancel();
      await frames(tester, 1200);
      felt.clear();
      await swipe(tester);
      await frames(tester, 1200);
      expect(felt.where((f) => f != click), [light]);
      felt.clear();
      await swipe(tester, wrong: true);
      await frames(tester, 2000);
      expect(felt.where((f) => f != click), isEmpty);
    });
  });

  testWidgets('on its way a word turns into its finished form', (tester) async {
    await open(tester);
    final word = _wordOf(tester, await swipe(tester));
    final frame = _sheet(tester).inRow[word]!.frames.last;
    expect(frame.words.map((w) => w.text).join(' '), word.item.then);
    var there = -1.0;
    for (var t = 0; t < 900; t += 10) {
      await tester.pump(const Duration(milliseconds: 10));
      if (word.there && there < 0) there = word.turn.value;
    }
    // (More than half of it is done as it docks.)
    expect(there, greaterThan(0.5));
    expect(word.turn.value, 1);
  });

  testWidgets('no word runs into another one on its way, also where it has '
      'another line in the row than on the card', (tester) async {
    SortStep sort(List<String> columns, List<(String, String?)> items) =>
        Pieces.parse({
          'type': 'grammar.sort',
          'prompt': 'Was passt?',
          'columns': [
            for (final c in columns) {'de': c},
          ],
          'items': [
            for (final (i, (de, then)) in items.indexed)
              {'de': de, 'then': ?then, 'column': i % columns.length},
          ],
        }) as SortStep;
    final sorts = [
      // On two lines, then on one, and the other way round.
      sort(
        ['Frage', 'Antwort'],
        [
          ('Wo ist mein Mantel?', null),
          ('Er hängt da.', null),
          ('Malst du mir ein Schaf?', null),
          ('Ja, sofort.', null),
        ],
      ),
      // And it turns into something else.
      sort(
        ['sein', 'ihr'],
        [
          ('Onkel Peter und … Hut', 'Onkel Peter und sein Hut'),
          ('Tante Rosa und … Schal', 'Tante Rosa und ihr Schal'),
          ('Paul und … Koffer', 'Paul und sein Koffer'),
          ('Oma und … Fahrrad', 'Oma und ihr Fahrrad'),
        ],
      ),
      // As long, but on the paper, over three columns.
      sort(
        ['der', 'die', 'das'],
        [
          ('Mantel mit Knopf', 'der Mantel mit Knopf'),
          ('Tasche aus Leder', 'die Tasche aus Leder'),
          ('Hemd ohne Kragen', 'das Hemd ohne Kragen'),
          ('Schal aus Wolle', 'der Schal aus Wolle'),
        ],
      ),
    ];
    expect(await everyWordKeepsApart(tester, sorts), sorts.length);
  });

  group('at the end', () {
    testWidgets('the rule stands where the deck was, over the full columns', (
      tester,
    ) async {
      await open(tester);
      final card = _deck(tester).last.body.rect;
      final columns = [for (var c = 0; c < 2; c++) tester.getRect(column(c))];
      final room = _room(tester);
      expect(find.byType(PagePaper), findsNothing);
      for (var n = 0; n < 8; n++) {
        await swipe(tester);
        await frames(tester, 270);
      }
      await frames(tester, 2000);
      final paper = tester.getRect(find.byType(PagePaper));
      expect(paper.top, moreOrLessEquals(room.dy + card.top, epsilon: 0.1));
      expect(paper.center.dx, room.dx + card.center.dx);
      final rule = find.text('Von hier nach dort: mit sein');
      expect(paper.contains(tester.getCenter(rule)), isTrue);
      expect([for (var c = 0; c < 2; c++) tester.getRect(column(c))], columns);
    });

    testWidgets('where nothing says what decides, it says how it went all the '
        'same', (tester) async {
      for (final wrong in [false, true]) {
        await open(tester, data: _bare);
        for (var n = 0; n < 8; n++) {
          await swipe(tester, wrong: wrong && n == 3);
          await frames(tester, 270);
        }
        await frames(tester, 2000);
        expect(verdictOf(tester), wrong ? Verdict.some : Verdict.right);
        expect(find.byType(VerdictLine), findsOneWidget);
        expect(find.byType(PagePaper), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  testWidgets('with reduce motion each state is there at once; a card is '
      'carried upright', (tester) async {
    final log = await open(tester, reduceMotion: true);
    final first = _deck(tester).last;
    final finger = await carry(
      tester,
      tester.getCenter(_card),
      const Offset(-100, 0),
    );
    expect(_sheet(tester).leanOf(first), 0);
    await letGo(tester, finger);
    expect(first.there, isTrue);
    expect(first.body.at, _sheet(tester).rowOf(first.item.column, 0).center);
    expect(first.turn.value, 1);
    expect(first.fill.value, 1);
    // The next one stands where that was.
    expect(_deck(tester).last.body.at, _sheet(tester).homeOf(first).center);
    for (var n = 1; n < 8; n++) {
      await tester.pump(const Duration(milliseconds: 260));
      await tester.tap(column(_rightOf(sortedNow(tester))));
      await tester.pump();
    }
    expect(log.answers, hasLength(1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('Von hier nach dort: mit sein'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('a screen reader is told each word as it comes, and finds two '
      'buttons', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    final de = sortedNow(tester);
    final en = _step.items.firstWhere((i) => i.de == de).en;
    final word = find.semantics.byLabel('$de, $en');
    expect(word, findsOne);
    expect(
      word.evaluate().single.getSemanticsData().flagsCollection.isLiveRegion,
      isTrue,
    );
    for (final name in ['haben', 'sein']) {
      final button = find.semantics.byLabel(name).evaluate().single;
      expect(button.getSemanticsData().flagsCollection.isButton, isTrue);
    }
    tester.semantics.tap(find.semantics.byLabel(_step.columns[0].de));
    await tester.pump();
    expect(sortedNow(tester), isNot(de));
    semantics.dispose();
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a phone that is turned: each card is where it belongs, whether '
      'it flies, is in the hand, or waits to be counted', (tester) async {
    Future<void> turn(Size size) async {
      tester.view.physicalSize = size * 3;
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    final log = await open(tester);
    // One on its way to the wrong column, one in the hand.
    final wrong = await swipe(tester, wrong: true);
    await frames(tester, 280);
    final held = _deck(tester).last;
    final finger = await carry(
      tester,
      tester.getCenter(_card),
      const Offset(60, 0),
    );
    await turn(const Size(320, 568));
    await finger.moveBy(const Offset(60, 0));
    await finger.up();
    await frames(tester, 2000);
    expect(_wordOf(tester, wrong).there, isTrue);
    expect(held.row, isNull);
    expect(held.body.at, _sheet(tester).homeOf(held).center);
    expect([_tint(tester, 0), _tint(tester, 1)], [0, 0]);

    // One that was let go too soon after the last answer.
    await tester.tap(column(_rightOf(sortedNow(tester))));
    await tester.pump(const Duration(milliseconds: 60));
    final early = await swipe(tester);
    await turn(const Size(390, 844));
    await frames(tester, 2000);
    expect(sortedNow(tester), early);
    for (var n = 2; n < 8; n++) {
      await swipe(tester);
      await frames(tester, 300);
    }
    expect(log.answers, {0: false});
    await frames(tester, 2000);
    expect(_painters(tester).map((p) => p.word.there), everyElement(isTrue));
  });

  testWidgets('where text is large and the phone small, a long task makes way '
      'for the card', (tester) async {
    await open(
      tester,
      data: {
        ..._perfekt,
        'prompt':
            'Welches Wort hilft diesen Verben, wenn sie im Perfekt stehen, '
            'haben oder sein?',
      },
      size: const Size(320, 568),
      scale: 1.6,
    );
    expect(tester.takeException(), isNull);
    final p = _painters(tester).lastWhere((p) => !p.sorted);
    final up = p.scroll.offset;
    expect(up, greaterThan(0));
    final card = p.word.body.rect.shift(Offset(0, -up));
    expect(card.top, greaterThanOrEqualTo(0));
    expect(card.bottom, lessThanOrEqualTo(p.sheet.zones.openEnd + 0.5));
    // (And it can be swiped there.)
    final de = await swipe(tester);
    await frames(tester, 900);
    expect(_wordOf(tester, de).right, isTrue);
  });

  test('a flick counts from 500 pt/s', () => expect(InHand.flick, 500));

  testWidgets('the columns are what is tapped, and only while something is '
      'asked', (tester) async {
    await open(tester);
    expect(find.byType(Pressable), findsNWidgets(2));
    for (var n = 0; n < 8; n++) {
      await swipe(tester);
      await frames(tester, 270);
    }
    expect(
      tester.widgetList<Pressable>(find.byType(Pressable)).map((p) => p.onTap),
      everyElement(isNull),
    );
    await frames(tester, 2000);
  });
}
