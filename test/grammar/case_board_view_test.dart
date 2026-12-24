// The board of the three cases as one uses it (2026-12-24): its cells are
// buttons, each plays its sentence; opened it shows its idea once; the strip
// under a wrong answer opens it on a sheet; "Wer sieht wen?" at A2.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/case_board.dart';
import 'package:german_tutor_mobile/grammar/form_row.dart';
import 'package:german_tutor_mobile/grammar/forms.dart';
import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/path.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/grammar/rule_groups.dart';
import 'package:german_tutor_mobile/grammar/scene.dart' show LineEnd;
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/screens/grammar_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/exercise/form_cells.dart';
import 'package:german_tutor_mobile/widgets/exercise/form_strip.dart';
import 'package:german_tutor_mobile/widgets/grammar/cases/case_board.dart';
import 'package:german_tutor_mobile/widgets/grammar/cases/case_board_layout.dart';
import 'package:german_tutor_mobile/widgets/grammar/cases/who_sees_whom.dart';
import 'package:german_tutor_mobile/widgets/grammar/rule_ask_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/rules/rule_tile.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_painter.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/stage_pose.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/fake_sound.dart';
import '../topics/topic_harness.dart';
import 'fake_grammar.dart';
import 'own_practice.dart' show accusativePractice;

const dog = BoardNoun.dog, cat = BoardNoun.cat, child = BoardNoun.child;
const who = CaseCell(dog, Case.nominative),
    whom = CaseCell(dog, Case.accusative);
const toWhom = CaseCell(dog, Case.dative);

Finder cellOf(CaseCell cell) =>
    find.byKey(ValueKey('case-${cell.noun.name}-${cell.kase.name}'));

Future<void> run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 10) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

Future<void> leave(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 9));
}

/// The board by itself, as wide as on a phone [size] wide.
Future<void> open(
  WidgetTester tester, {
  bool help = true,
  bool shows = false,
  bool calm = false,
  CaseCell? at,
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
  VoidCallback? onShown,
}) async {
  await show(
    tester,
    page(
      SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: CaseBoard(help: help, at: at, shows: shows, onShown: onShown),
      ),
    ),
    size: size,
    textScale: scale,
    reduceMotion: calm,
    theme: dark ? AppTheme.dark : AppTheme.light,
  );
  await tester.pump(const Duration(milliseconds: 20));
}

/// What the painter of [type] draws now.
StagePose poseIn(WidgetTester tester, Type type) =>
    (tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byType(type),
                    matching: find.byWidgetPredicate(
                      (w) => w is CustomPaint && w.painter is StagePainter,
                    ),
                  ),
                )
                .painter!
            as StagePainter)
        .pose;
StagePose pose(WidgetTester tester) => poseIn(tester, CaseBoard);

/// The letters of it that can be read, from left to right.
String read(StagePose pose) => ([
  ...pose.letters.where((l) => l.opacity > 0.98),
]..sort((a, b) => a.at.dx.compareTo(b.at.dx))).map((l) => l.text).join();

/// Where the marker is.
FormMarker markerOf(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(
              find.descendant(
                of: find.byType(CaseBoard),
                matching: find.byWidgetPredicate(
                  (w) => w is CustomPaint && w.painter is FormMarker,
                ),
              ),
            )
            .painter!
        as FormMarker;

/// The cell that is shown.
CaseCell shownCell(WidgetTester tester) {
  final board = tester.getTopLeft(find.byType(CaseBoard));
  final to = markerOf(tester).to.shift(board);
  return CaseCell.all.singleWhere(
    (c) => (tester.getRect(cellOf(c)).topLeft - to.topLeft).distance < 1,
  );
}

void main() {
  group('the board', () {
    testWidgets('nine buttons, 44 high; what each says to a screen reader; '
        'the new sentence is read after a tap', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      for (final cell in CaseCell.all) {
        expect(tester.getSize(cellOf(cell)).height, greaterThanOrEqualTo(44));
        final node = find.semantics.byLabel(cell.spoken);
        expect(node, findsOne, reason: cell.spoken);
        final data = node.evaluate().single.getSemanticsData();
        expect(data.flagsCollection.isButton, isTrue);
        expect(data.hasAction(SemanticsAction.tap), isTrue);
      }
      expect(find.semantics.byLabel('Dativ: der Katze'), findsOne);
      tester.semantics.tap(find.semantics.byLabel('Dativ: der Katze'));
      await run(tester, 1000);
      final said = find.semantics.byLabel(
        'Ich helfe der Katze. Dativ: Aus die wird der. I help the cat.',
      );
      expect(said, findsOne);
      expect(
        said.evaluate().single.getSemanticsData().flagsCollection.isLiveRegion,
        isTrue,
      );
      handle.dispose();
      await leave(tester);
    });

    testWidgets('a tap on a cell plays its own sentence, for all nine: the '
        'letters, the line and how it ends', (tester) async {
      await open(tester);
      for (final cell in CaseCell.all.reversed) {
        await tester.tap(cellOf(cell));
        await run(tester, 920);
        final now = pose(tester);
        expect(read(now), cell.sentence.replaceAll(' ', ''));
        expect(shownCell(tester), cell);
        // The article on its noun's colour.
        final mark = now.marks.singleWhere((m) => m.article != null);
        expect(mark.article, cell.noun.gender.article);
        expect(mark.strength, 1);
        if (cell.kase == Case.nominative) {
          expect(now.lines, isEmpty);
        } else {
          expect(now.lines.single.drawn, 1);
          expect(
            now.lines.single.end,
            cell.kase == Case.accusative ? LineEnd.arrow : LineEnd.point,
          );
        }
        expect(find.text(cell.reason), findsOneWidget);
        expect(find.text(cell.en), findsOneWidget);
      }
      await leave(tester);
    });

    testWidgets('it takes at most 0.9 s, and nothing under the sentence '
        'moves', (tester) async {
      await open(tester);
      final cells = [for (final c in CaseCell.all) tester.getRect(cellOf(c))];
      await tester.tap(cellOf(const CaseCell(cat, Case.accusative)));
      await tester.pump();
      await run(tester, 400);
      expect(tester.hasRunningAnimations, isTrue);
      expect([for (final c in CaseCell.all) tester.getRect(cellOf(c))], cells);
      await run(tester, 500);
      expect(pose(tester).lines.single.drawn, 1);
      await run(tester, 20);
      expect(tester.hasRunningAnimations, isFalse);
      expect([for (final c in CaseCell.all) tester.getRect(cellOf(c))], cells);
      await leave(tester);
    });

    testWidgets('the article keeps its colour on the way, and goes with its '
        'noun', (tester) async {
      await open(tester);
      await tester.tap(cellOf(whom));
      await tester.pump();
      var left = 0.0;
      for (var t = 0; t < 900; t += 60) {
        final marks = pose(tester).marks.where((m) => m.article != null);
        expect(marks, hasLength(1), reason: '$t');
        expect(marks.single.article, 'der');
        expect(marks.single.strength, 1);
        expect(marks.single.rect.left, greaterThanOrEqualTo(left - 0.01));
        left = marks.single.rect.left;
        await run(tester, 60);
      }
      expect(left, greaterThan(50));
      await leave(tester);
    });

    testWidgets('of several quick taps the last one counts', (tester) async {
      await open(tester);
      for (final cell in const [
        whom,
        CaseCell(cat, Case.dative),
        CaseCell(child, Case.nominative),
        CaseCell(child, Case.dative),
      ]) {
        await tester.tap(cellOf(cell));
        await run(tester, 70);
      }
      await run(tester, 900);
      expect(read(pose(tester)), 'IchhelfedemKind.');
      expect(shownCell(tester), const CaseCell(child, Case.dative));
      expect(tester.hasRunningAnimations, isFalse);
      await leave(tester);
    });

    testWidgets('the marker goes on from where it is', (tester) async {
      await open(tester);
      await tester.tap(cellOf(toWhom));
      await tester.pump();
      await run(tester, 80);
      final before = markerOf(tester).now;
      final from = tester.getRect(cellOf(who)),
          to = tester.getRect(cellOf(toWhom));
      final board = tester.getTopLeft(find.byType(CaseBoard));
      expect(before.shift(board).left, greaterThan(from.left + 1));
      expect(before.shift(board).left, lessThan(to.left - 1));
      await tester.tap(cellOf(who));
      await tester.pump();
      expect((markerOf(tester).now.left - before.left).abs(), lessThan(1));
      await run(tester, 900);
      await leave(tester);
    });

    testWidgets('without English above A1', (tester) async {
      await open(tester, help: false);
      expect(find.text(who.reason), findsOneWidget);
      expect(find.text(who.en), findsNothing);
      await leave(tester);
    });

    testWidgets('with reduce motion the new sentence stands at once', (
      tester,
    ) async {
      await open(tester, calm: true, shows: true);
      await run(tester, 4000);
      // (Nothing plays by itself either.)
      expect(shownCell(tester), who);
      await tester.tap(cellOf(toWhom));
      await tester.pump();
      expect(read(pose(tester)), 'IchhelfedemHund.');
      expect(pose(tester).lines.single.end, LineEnd.point);
      expect(shownCell(tester), toWhom);
      await leave(tester);
    });
  });

  group('it shows its idea', () {
    testWidgets('once, by itself, with one noun: der, den, dem; then it '
        'rests', (tester) async {
      var told = 0;
      await open(tester, shows: true, onShown: () => told++);
      expect(told, 1);
      expect(shownCell(tester), who);
      final seen = <CaseCell>[who];
      for (var t = 0; t < 6000; t += 100) {
        await run(tester, 100);
        final now = shownCell(tester);
        if (now != seen.last) seen.add(now);
      }
      expect(seen, [who, whom, toWhom]);
      expect(read(pose(tester)), 'IchhelfedemHund.');
      expect(tester.hasRunningAnimations, isFalse);
      expect(told, 1);
      await leave(tester);
    });

    testWidgets('the first touch ends it, wherever it is', (tester) async {
      await open(tester, shows: true);
      await run(tester, 700);
      expect(shownCell(tester), whom);
      await tester.tapAt(
        tester.getTopLeft(find.byType(CaseBoard)) + const Offset(20, 20),
      );
      await run(tester, 5000);
      expect(shownCell(tester), whom);
      await leave(tester);
    });
  });

  group('only what changes is marked', () {
    testWidgets('four forms are bold with a line under their changed letters; '
        'the others stand in plain weight', (tester) async {
      await open(tester);
      for (final cell in CaseCell.all) {
        final view = tester.widget<FormCellView>(
          find.descendant(
            of: cellOf(cell),
            matching: find.byType(FormCellView),
          ),
        );
        expect(view.changed, cell.changed);
        expect(view.article, cell.noun.gender.article);
        expect(
          view.style.fontWeight,
          cell.changed == null ? FontWeight.w400 : FontWeight.w700,
        );
      }
      await leave(tester);
    });

    testWidgets('in grey, without any colour, the four and the two kinds of '
        'line can still be told apart', (tester) async {
      /// [finder] as grey values, all of it as wide as [size].
      Future<List<int>> grey(Rect box) async {
        final paint = tester.renderObject<RenderRepaintBoundary>(
          find
              .ancestor(
                of: find.byType(AmbientWash),
                matching: find.byType(RepaintBoundary),
              )
              .first,
        );
        return (await tester.runAsync(() async {
          final image = await paint.toImage(pixelRatio: 1);
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List();
          final out = <int>[];
          for (var y = box.top.round(); y < box.bottom.round(); y++) {
            for (var x = box.left.round(); x < box.right.round(); x++) {
              final i = 4 * (y * image.width + x);
              out.add(
                (0.299 * bytes[i] + 0.587 * bytes[i + 1] + 0.114 * bytes[i + 2])
                    .round(),
              );
            }
          }
          image.dispose();
          return out;
        }))!;
      }

      /// How many points are clearly darker than the brightest there.
      int ink(List<int> greys) {
        final paper = greys.reduce(math.max);
        return greys.where((g) => g < paper - 60).length;
      }

      await open(tester, calm: true);
      // The strip right under a word's letters: a line there, or nothing.
      Future<int> under(CaseCell cell) async {
        final box = tester.getRect(
          find.descendant(of: cellOf(cell), matching: find.byType(Text)),
        );
        return ink(
          await grey(
            Rect.fromLTRB(box.left, box.bottom - 5, box.right, box.bottom + 1),
          ),
        );
      }

      for (final cell in CaseCell.all) {
        final line = await under(cell);
        expect(
          line,
          cell.changed == null ? 0 : greaterThan(8),
          reason: '$cell',
        );
      }

      // An arrow has more ink around its tip than a point: other shapes.
      final ends = <LineEnd, int>{};
      for (final cell in const [whom, toWhom]) {
        await tester.tap(cellOf(cell));
        await tester.pump();
        final line = pose(tester).lines.single;
        final tip = line.path
            .computeMetrics()
            .last
            .getTangentForOffset(line.path.computeMetrics().last.length)!
            .position;
        final at =
            tester.getTopLeft(
              find.descendant(
                of: find.byType(CaseBoard),
                matching: find.byWidgetPredicate(
                  (w) => w is CustomPaint && w.painter is StagePainter,
                ),
              ),
            ) +
            tip;
        // To the left of the tip, off its line: only an arrow head is there.
        ends[line.end] = ink(
          await grey(Rect.fromLTWH(at.dx - 8, at.dy - 1, 5, 9)),
        );
      }
      expect(ends.keys, [LineEnd.arrow, LineEnd.point]);
      expect(ends[LineEnd.arrow], isNot(ends[LineEnd.point]));
      await leave(tester);
    });
  });

  group('on the page of the rules', () {
    setUp(() => GrammarPath.current = fixturePath());
    tearDown(() => GrammarPath.current = GrammarPath.none);

    Future<void> cases(
      WidgetTester tester,
      CefrLevel level, {
      bool calm = false,
      Size size = const Size(390, 844),
      double scale = 1,
      bool dark = false,
    }) async {
      useSound(sound: FakeUnitSound(canSay: true, tells: true));
      await show(
        tester,
        GrammarScreen(
          // (At A0 the page lists whatever a beginner has exercises for: as in
          // the live content, more than six rules, so there are groups.)
          cards: level != CefrLevel.a0
              ? fixtureStages()
              : GrammarSet('a0', [
                  for (final card in fixtureStages().cards)
                    card.level == TopicLevel.a1
                        ? card.practising(accusativePractice(level: 'A0'))
                        : card,
                ]),
          level: level,
          learner: FakeGrammarLearner(),
          onClose: () {},
        ),
        reduceMotion: calm,
        size: size,
        textScale: scale,
        theme: dark ? AppTheme.dark : AppTheme.light,
      );
      await run(tester, 1200);
      await tester.ensureVisible(find.text(RuleGroup.cases.de));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text(RuleGroup.cases.de));
      await run(tester, 700);
    }

    Finder tile(String rule) => find.byKey(ValueKey('grammar-$rule'));

    testWidgets('A1: the board, and under it the rules by the case they ask '
        'for; nothing across, no "Wer sieht wen?"', (tester) async {
      await cases(tester, CefrLevel.a1);
      final board = tester.getRect(find.byType(CaseBoard));
      final left = tester.getRect(tile('case.accusative'));
      expect(left.top, greaterThan(board.bottom));
      expect(tester.getRect(tile('phrase.es_gibt')).left, left.left);
      final right = tester.getRect(tile('case.dative_preposition'));
      expect(right.top, left.top);
      expect(right.left, greaterThan(left.right));
      // The names of the columns stand over them.
      for (final (name, tile) in [('Akkusativ', left), ('Dativ', right)]) {
        final over = [
          for (final e in find.text(name).evaluate())
            tester.getRect(find.byWidget(e.widget)),
        ].where((r) => (r.left - tile.left).abs() < 1 && r.bottom <= tile.top);
        expect(over, hasLength(1), reason: name);
        expect(tile.top - over.single.bottom, lessThan(16), reason: name);
      }
      expect(find.text('Akkusativ oder Dativ?'), findsNothing);
      expect(find.byType(WhoSeesWhomView), findsNothing);
      await leave(tester);
    });

    testWidgets('A2: one rule under each case, three across, and "Wer sieht '
        'wen?" under them all', (tester) async {
      await cases(tester, CefrLevel.a2);
      final left = tester.getRect(tile('case.accusative_preposition'));
      final right = tester.getRect(tile('case.dative_verb'));
      expect(right.top, left.top);
      final head = tester.getRect(find.text('Akkusativ oder Dativ?'));
      expect(head.top, greaterThan(left.bottom));
      var last = 0.0;
      for (final rule in [
        'case.pronoun',
        'case.two_way_preposition',
        'preposition.verb',
      ]) {
        final box = tester.getRect(tile(rule));
        expect(box.top, greaterThan(head.top), reason: rule);
        last = math.max(last, box.bottom);
      }
      expect(
        tester.getRect(find.byType(WhoSeesWhomView)).top,
        greaterThan(last),
      );
      expect(find.byType(RuleTile), findsNWidgets(5));
      await leave(tester);
    });

    testWidgets('it shows its idea the first time in a visit, once the group '
        'stands; not again', (tester) async {
      await cases(tester, CefrLevel.a1);
      await run(tester, 5000);
      expect(shownCell(tester), toWhom);
      await tester.tap(find.text(RuleGroup.cases.de));
      await run(tester, 800);
      expect(find.byType(CaseBoard), findsNothing);
      await tester.tap(find.text(RuleGroup.cases.de));
      await run(tester, 5000);
      expect(shownCell(tester), who);
      await leave(tester);
    });

    for (final (level, size, scale, dark) in [
      (CefrLevel.a0, const Size(320, 568), 1.6, false),
      (CefrLevel.a1, const Size(320, 568), 1.0, true),
      (CefrLevel.a1, const Size(320, 568), 1.6, false),
      (CefrLevel.a2, const Size(320, 568), 1.6, true),
      (CefrLevel.a2, const Size(390, 844), 1.6, false),
    ]) {
      testWidgets('fits: ${level.name} on ${size.width.round()} at $scale', (
        tester,
      ) async {
        await cases(
          tester,
          level,
          calm: true,
          size: size,
          scale: scale,
          dark: dark,
        );
        expect(tester.takeException(), isNull);
        final board = tester.getRect(find.byType(CaseBoard));
        for (final cell in CaseCell.all) {
          final box = tester.getRect(cellOf(cell));
          expect(box.left, greaterThanOrEqualTo(board.left));
          expect(box.right, lessThanOrEqualTo(board.right));
          expect(box.height, greaterThanOrEqualTo(44));
          final word = tester.getSize(
            find.descendant(of: cellOf(cell), matching: find.byType(Text)),
          );
          expect(word.width, lessThanOrEqualTo(box.width));
        }
        await leave(tester);
      });
    }
  });

  group('"Wer sieht wen?"', () {
    Future<void> open(WidgetTester tester, {bool calm = false}) async {
      late WhoLayout layout;
      await show(
        tester,
        page(
          Align(
            alignment: Alignment.topLeft,
            child: Builder(
              builder: (context) {
                layout = WhoLayout.of(
                  width: 326,
                  text: Theme.of(context).textTheme,
                  scaler: TextScaler.noScaling,
                  help: false,
                );
                return WhoSeesWhomView(layout: layout, help: false);
              },
            ),
          ),
        ),
        reduceMotion: calm,
      );
      await tester.pump(const Duration(milliseconds: 20));
    }

    testWidgets('a tap: r and n change their places, every word stays, and '
        'the arrow turns round', (tester) async {
      await open(tester);
      StagePose now() => poseIn(tester, WhoSeesWhomView);
      double at(String word) =>
          now().letters.firstWhere((l) => l.word == word).at.dx;
      expect(read(now()), 'DerHundsiehtdenMann.');
      final places = {
        for (final w in ['first', 'dog', 'sees', 'second', 'man']) w: at(w),
      };
      double tip() {
        final metric = now().lines.single.path.computeMetrics().last;
        return metric.getTangentForOffset(metric.length)!.position.dx;
      }

      expect(tip(), greaterThan(places['sees']!));

      await tester.tap(find.byType(WhoSeesWhomView));
      await tester.pump();
      await run(tester, 600);
      // Both letters are in the air, on two sides of the line.
      final flying = now().flying;
      expect(
        {for (final f in flying) f.letters.map((l) => l.text).join()},
        {'r', 'n'},
      );
      expect(
        (flying.first.tile.top - flying.last.tile.top).abs(),
        greaterThan(20),
      );
      await run(tester, 900);
      expect(read(now()), 'DenHundsiehtderMann.');
      expect(tip(), lessThan(places['dog']!));
      for (final MapEntry(key: word, value: x) in places.entries) {
        // (r and n aren't as wide as each other: a word may close up a little.)
        expect((at(word) - x).abs(), lessThan(6), reason: word);
      }
      // Both articles in the same colour, as strong as each other.
      final marks = now().marks.where((m) => m.article == 'der').toList();
      expect(marks, hasLength(2));
      expect(marks.map((m) => m.strength), [1, 1]);
      expect(tester.hasRunningAnimations, isFalse);
      await leave(tester);
    });

    testWidgets('is a button that reads its sentence; with reduce motion it '
        'is there at once', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, calm: true);
      final before = find.semantics.byLabel(
        'Wer sieht wen? Der Hund sieht den Mann.',
      );
      expect(before, findsOne);
      expect(
        before.evaluate().single.getSemanticsData().flagsCollection.isButton,
        isTrue,
      );
      tester.semantics.tap(before);
      await tester.pump();
      expect(
        find.semantics.byLabel('Wer sieht wen? Den Hund sieht der Mann.'),
        findsOne,
      );
      expect(read(poseIn(tester, WhoSeesWhomView)), 'DenHundsiehtderMann.');
      handle.dispose();
      await leave(tester);
    });
  });

  group('the strip under a wrong answer', () {
    Future<void> ask(
      WidgetTester tester, {
      required String rule,
      String sentence = 'Ich fahre mit ___ Bus zur Arbeit.',
      List<String> options = const ['dem', 'den', 'der'],
      List<Map<String, Object>> words = const [
        {'at': 2, 'word': 'mit'},
        {'at': 3, 'word': 'd[em]'},
      ],
    }) async {
      useSound(sound: FakeUnitSound(canSay: true, tells: true));
      final step = Pieces.parse({
        'type': 'gap',
        'sentence': sentence,
        'options': options,
        'en': 'I take the bus to work.',
        'show': {
          'sign': 'link',
          'words': words,
          'de': 'mit + Dativ',
          'en': 'mit takes the dative',
        },
      });
      await show(
        tester,
        page(
          RuleAskView(
            ask: RuleAsk.plain(step),
            help: true,
            seed: 3,
            rule: rule,
            cues: StepCues.alone(),
            onRecall: (_) {},
          ),
        ),
      );
      await frames(tester, 1300);
    }

    testWidgets('on a card of a rule about cases: once it is judged the strip '
        'is a button, and opens the board at the exercise\'s cell', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await ask(tester, rule: 'case.dative_preposition');
      const says =
          'Nominativ: der; Akkusativ: den; Dativ: dem; '
          'Alle Fälle zeigen, Show all the cases';
      expect(find.semantics.byLabel(says), findsNothing);
      await tester.tap(cardOf('den'));
      await frames(tester, 2500);
      final strip = find.semantics.byLabel(says);
      expect(strip, findsOne);
      expect(
        strip.evaluate().single.getSemanticsData().flagsCollection.isButton,
        isTrue,
      );
      expect(find.byType(CaseBoard), findsNothing);
      await tester.tap(find.byType(FormStrip));
      await frames(tester, 1000);
      expect(find.byType(CaseBoard), findsOneWidget);
      expect(shownCell(tester), toWhom);
      expect(find.text('Fälle'), findsOneWidget);
      expect(find.text('Cases'), findsOneWidget);
      // It doesn't show itself there: it stands where the exercise was.
      await frames(tester, 4000);
      expect(shownCell(tester), toWhom);
      // A tap beside it closes it; the exercise is as it was.
      await tester.tapAt(const Offset(195, 60));
      await frames(tester, 1000);
      expect(find.byType(CaseBoard), findsNothing);
      expect(find.byType(FormStrip), findsOneWidget);
      handle.dispose();
      await leave(tester);
    });

    testWidgets('before the answer is judged it keeps its room, but opens '
        'nothing and says nothing', (tester) async {
      final handle = tester.ensureSemantics();
      var opened = 0;
      Future<void> strip({required bool shown}) async {
        await show(
          tester,
          page(
            FormStripDoor(
              doorOf: (_, _) =>
                  (open: () => opened++, label: AttributedString('x')),
              child: FormStrip(
                const FormRow(
                  FormKind.kase,
                  [
                    FormCell('der', label: 'Nominativ'),
                    FormCell('den', label: 'Akkusativ'),
                    FormCell('dem', label: 'Dativ'),
                  ],
                  right: 2,
                  picked: {1},
                ),
                shown: shown,
                mended: false,
              ),
            ),
          ),
        );
        await frames(tester, 800);
        await tester.tap(find.byType(FormStrip), warnIfMissed: false);
        await frames(tester, 100);
      }

      await strip(shown: false);
      expect(opened, 0);
      expect(find.semantics.byLabel(RegExp('Nominativ')), findsNothing);
      await strip(shown: true);
      expect(opened, 1);
      expect(
        find.semantics.byLabel('Nominativ: der; Akkusativ: den; Dativ: dem; x'),
        findsOne,
      );
      handle.dispose();
      await leave(tester);
    });

    testWidgets('on another rule\'s card it is only looked at', (tester) async {
      await ask(
        tester,
        rule: 'gender.noun',
        sentence: 'Wo ist ___ Buch von Anna?',
        options: const ['das', 'der', 'die'],
        words: const [
          {'at': 1, 'word': 'ist'},
          {'at': 2, 'word': 'das'},
        ],
      );
      await tester.tap(cardOf('der'));
      await frames(tester, 2500);
      expect(find.byType(FormStrip), findsOneWidget);
      await tester.tap(find.byType(FormStrip), warnIfMissed: false);
      await frames(tester, 1000);
      expect(find.byType(CaseBoard), findsNothing);
      await leave(tester);
    });
  });

  group('looks', () {
    for (final (name, cell, size, scale, dark) in [
      ('nominative_light', who, const Size(390, 844), 1.0, false),
      ('accusative_dark', whom, const Size(390, 844), 1.0, true),
      (
        'dative_light',
        const CaseCell(cat, Case.dative),
        const Size(390, 844),
        1.0,
        false,
      ),
      ('dative_dark_small_large', toWhom, const Size(320, 568), 1.6, true),
    ]) {
      testWidgets(name, (tester) async {
        await open(
          tester,
          at: cell,
          size: size,
          scale: scale,
          dark: dark,
          calm: true,
        );
        await expectLater(
          find.byType(AmbientWash),
          matchesGoldenFile('goldens/cases_$name.png'),
        );
        await leave(tester);
      });
    }
  });

  test('the sentence stands on one line where it can, else as large as two '
      'lines let it', () {
    final text = AppTheme.light.textTheme;
    CaseBoardLayout at(double width, double scale) => CaseBoardLayout.of(
      width: width,
      text: text,
      scaler: TextScaler.linear(scale),
      help: true,
    );
    int lines(CaseBoardLayout l) =>
        l.stage.frames.map((f) => f.words.last.line).reduce(math.max) + 1;
    expect(lines(at(326, 1)), 1);
    expect(at(326, 1).measure.style.fontSize, 23);
    expect(lines(at(256, 1.6)), 1);
    final tight = at(200, 1.6);
    expect(lines(tight), 2);
    expect(tight.measure.style.fontSize, greaterThan(14));
    expect(tight.above, isTrue);
    expect(at(326, 1).above, isFalse);
  });
}
