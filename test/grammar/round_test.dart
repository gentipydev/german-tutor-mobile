// A round of a rule has a thread (2026-12-23): "Weiter" folds the finished
// sentence into its dot, the next exercise comes up from the answers, and in
// the end the dots open into the round's sentences.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/exercise/page_turn.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/round_end.dart';
import 'package:german_tutor_mobile/widgets/grammar/rule_ask_view.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart' hide marks;
import '../elsewhere.dart';
import '../exercise/exercise_kinds.dart';
import '../topics/topic_harness.dart';
import 'fake_grammar.dart';
import 'own_practice.dart' hide show;

/// One exercise of each kind a round holds.
List<PracticeItem> mixed() => [
  for (final name in ['gap', 'build', 'choice', 'change', 'sort', 'endings'])
    item(
      'test.round.$name',
      kinds.firstWhere((k) => k.name == name).step!['type']! as String,
      {
        ...kinds.firstWhere((k) => k.name == name).step!,
        if (name == 'sort')
          'why': {
            'de': 'Jedes Nomen hat ein Genus.',
            'en': 'Every noun has one.',
          },
      },
    ),
];

List<PracticeItem> gaps() => accusativePractice().take(6).toList();

/// Two tables: what was sorted stands under its sheet.
List<PracticeItem> tables() => [
  for (final item in mixed())
    if (item.kind case 'sort' || 'endings') item,
];

/// A round of [items], begun: its first exercise is in its place.
Future<(FakeGrammarLearner, List<String>)> begin(
  WidgetTester tester,
  List<PracticeItem> items, {
  ThemeData? theme,
  Size size = const Size(390, 844),
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  final who = FakeGrammarLearner(), log = <String>[];
  await show(
    tester,
    page(
      GrammarCardView(
        card: fixtureStages()['case.accusative']!.practising(items),
        help: true,
        level: TopicLevel.a1,
        seed: 1,
        learner: who,
        cues: StepCues.alone(onNext: () => log.add('next')),
        onDone: () => log.add('done'),
      ),
    ),
    theme: theme,
    size: size,
    textScale: textScale,
    reduceMotion: reduceMotion,
  );
  await until(tester, find.text(GrammarCardView.practise));
  await tester.tap(find.text(GrammarCardView.practise).hitTestable());
  await tester.pump();
  await frames(tester, 1200);
  return (who, log);
}

/// What is asked now, and how (as usual, or in one of the new ways).
RuleAsk askNow(WidgetTester tester) => tester
    .widgetList<RuleAskView>(find.byType(RuleAskView))
    .firstWhere((view) => view.cues.active)
    .ask;

/// The exercise that is asked now.
TopicStep asked(WidgetTester tester) => askNow(tester).step!;

/// Answers it, and waits until the learner can go on.
Future<void> answerNow(WidgetTester tester, {bool wrong = false}) async {
  final ask = askNow(tester);
  await (ask.way == AskWay.usual
      ? answer(tester, ask.step!, wrong: wrong)
      : answerSo(tester, ask, wrong: wrong));
  await until(tester, find.text('Weiter'));
}

/// On to the next page: it is built, and both of them set off.
Future<void> next(WidgetTester tester) async {
  await tester.tap(weiter());
  await tester.pump();
  await tester.pump();
}

/// To the last exercise of the round, that one answered too.
Future<void> toTheLast(WidgetTester tester, {int of = 6}) async {
  for (var i = 0; i < of; i++) {
    await answerNow(tester);
    if (i + 1 < of) {
      await next(tester);
      await frames(tester, 700);
    }
  }
}

List<StepMark> marks(WidgetTester tester) =>
    tester.widget<ProgressDots>(find.byType(ProgressDots)).marks;

/// What a screen reader has of each sentence in the end.
List<SemanticsProperties> cards(WidgetTester tester) => [
  for (final s in tester.widgetList<Semantics>(
    find.descendant(
      of: find.byType(SingleChildScrollView),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.container &&
            w.properties.attributedLabel != null,
      ),
    ),
  ))
    s.properties,
];

/// The papers the sentences stand on.
Finder papers() => find.byWidgetPredicate(
  (w) => w is CustomPaint && '${w.painter.runtimeType}' == '_OpeningPaper',
);

/// The page that shows, or comes: a part of it, and its sheet.
Finder coming(Type what) => find.descendant(
  of: find.byWidgetPredicate((w) => w is SingleStepView && w.cues.active),
  matching: find.byType(what),
);
Rect sheet(WidgetTester tester) => tester.getRect(
  find.byKey(PageTurn.maybeOf(tester.element(coming(PageTask)))!.leaf),
);

/// The paper of the page that goes.
Rect going(WidgetTester tester) {
  final still = find.byType(SnapshotWidget).last;
  final painter = tester.widget<SnapshotWidget>(still).painter as dynamic;
  return (painter.at as Rect).shift(tester.getTopLeft(still));
}

/// The screen as it is painted now: how wide, and its points.
Future<(int, Uint8List)> painted(WidgetTester tester) async {
  final box = tester.renderObject<RenderRepaintBoundary>(
    find
        .ancestor(
          of: find.byType(AmbientWash),
          matching: find.byType(RepaintBoundary),
        )
        .first,
  );
  final bytes = await tester.runAsync(() async {
    final image = await box.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return (image.width, data!.buffer.asUint8List());
  });
  return bytes!;
}

/// How many dark points there are between the header and the foot: words.
Future<int> words(WidgetTester tester) async {
  final (wide, all) = await painted(tester);
  var dark = 0;
  for (var i = 4 * wide * 130; i < 4 * wide * 700; i += 4) {
    if (all[i] + all[i + 1] + all[i + 2] < 200) dark++;
  }
  return dark;
}

void main() {
  group('from one exercise to the next', () {
    testWidgets('it stands after 0.6 s, and takes an answer before', (
      tester,
    ) async {
      final (who, _) = await begin(tester, gaps());
      await answerNow(tester);
      await next(tester);
      expect(find.byType(ExercisePage), findsNWidgets(2));
      await tester.pump(const Duration(milliseconds: 340));
      final step = asked(tester) as GapStep;
      Future<void> tap() async {
        // (The page that goes may have the same words.)
        final page = find.byWidgetPredicate(
          (w) => w is SingleStepView && w.cues.active,
        );
        await tester.tap(
          find.descendant(of: page, matching: cardOf(step.options.first)),
          warnIfMissed: false,
        );
        await tester.pump();
      }

      // (A second tap on "Weiter" is no answer.)
      await tap();
      expect(who.answers, hasLength(1));
      await tester.pump(const Duration(milliseconds: 20));
      await tap();
      expect(who.answers, hasLength(2));

      await until(tester, find.text('Weiter'));
      await next(tester);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byType(ExercisePage), findsOneWidget);
      List<Rect> places() => [
        for (final pill in find.byType(AnswerPill).evaluate())
          tester.getRect(find.byElementPredicate((e) => e == pill)),
        tester.getRect(find.byType(ExercisePage)),
      ];
      final then = places();
      await frames(tester, 2000);
      expect(places(), then);
    });

    testWidgets('the sentence can be read as it folds, and its dot is full '
        'once it is there', (tester) async {
      await begin(tester, gaps());
      for (var i = 0; i < 3; i++) {
        expect(marks(tester).indexOf(StepMark.current), i);
        await answerNow(tester);
        await next(tester);
        await tester.pump(const Duration(milliseconds: 60));
        // (Letters are thinner on Linux: 250 dark pixels there.)
        expect(
          await words(tester),
          greaterThan(madeHere ? 300 : 150),
          reason: 'page $i',
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(marks(tester).indexOf(StepMark.current), i);
        await tester.pump(const Duration(milliseconds: 60));
        expect(marks(tester).indexOf(StepMark.current), i + 1);
        await frames(tester, 700);
      }
    });

    testWidgets('both pages are one movement: the next one is right behind the '
        'one that goes, and never on it', (tester) async {
      for (final (name, items, size, scale) in [
        ('gaps', gaps(), const Size(390, 844), 1.0),
        ('tables', tables(), const Size(390, 844), 1.0),
        // (Here the task comes with its sheet.)
        ('small', gaps(), const Size(320, 568), 1.6),
        ('small tables', tables(), const Size(320, 568), 1.6),
      ]) {
        await begin(tester, items, size: size, textScale: scale);
        await answerNow(tester, wrong: true);
        await frames(tester, 2000);
        await next(tester);
        final task = find.descendant(
          of: coming(ComesUp),
          matching: find.byType(PageTask),
        );
        expect(task, scale > 1 ? findsOneWidget : findsNothing);
        var was = double.infinity;
        for (var t = 0; t < 400; t += 20) {
          final now = scale > 1 ? tester.getRect(task).top : sheet(tester).top;
          expect(now, lessThan(was), reason: '$name at $t ms');
          expect(
            now - going(tester).bottom,
            inExclusiveRange(0, 120),
            reason: '$name at $t ms',
          );
          was = now;
          await tester.pump(const Duration(milliseconds: 20));
        }
        await frames(tester, 1000);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('both set off once the next page is there: what it takes to '
        'build that is no part of their way', (tester) async {
      await begin(tester, gaps());
      await answerNow(tester);
      await frames(tester, 2000);
      final stood = sheet(tester);
      await tester.tap(weiter());
      await tester.pump();
      // (A long frame.)
      await tester.pump(const Duration(milliseconds: 120));
      expect(going(tester), stood);
      await tester.pump(const Duration(milliseconds: 20));
      expect(going(tester).top, lessThan(stood.top));
      await frames(tester, 1000);
    });

    testWidgets('a task that is asked again stays as it is, and another one '
        'takes its place', (tester) async {
      await begin(tester, gaps());
      await answerNow(tester);
      await frames(tester, 2000);
      final task = tester.getRect(coming(PageTask));
      // (Its first words: the paper goes past on the right.)
      Future<List<int>> head() async {
        final (wide, all) = await painted(tester);
        return [
          for (var y = task.top.toInt(); y < task.top + 24; y++)
            ...all.getRange(4 * (y * wide + 24), 4 * (y * wide + 120)),
        ];
      }

      final before = await head();
      await next(tester);
      for (var t = 0; t < 600; t += 40) {
        // (The shadow of the paper that goes past is as faint as that.)
        for (final (i, point) in (await head()).indexed) {
          if ((point - before[i]).abs() > 6) fail('$t ms: another picture');
        }
        await tester.pump(const Duration(milliseconds: 40));
      }

      await tester.pumpWidget(const SizedBox());
      await begin(tester, mixed());
      await answerNow(tester);
      await next(tester);
      expect(
        find.ancestor(
          of: coming(PageTask),
          matching: find.byType(ComesInSight),
        ),
        findsOneWidget,
      );
      await frames(tester, 1000);
    });

    testWidgets('every kind comes and goes, on every phone', (tester) async {
      for (final (size, scale) in [
        (const Size(390, 844), 1.0),
        (const Size(320, 568), 1.6),
      ]) {
        await begin(tester, mixed(), size: size, textScale: scale);
        final seen = <Type>{}, ways = <AskWay>[];
        for (var i = 0; i < 6; i++) {
          seen.add(asked(tester).runtimeType);
          ways.add(askNow(tester).way);
          await answerNow(tester, wrong: i.isOdd);
          await next(tester);
          for (var t = 0; t < 700; t += 50) {
            await tester.pump(const Duration(milliseconds: 50));
            expect(tester.takeException(), isNull);
          }
        }
        expect(seen, hasLength(6));
        // (One of them as a Warum?, and not the first.)
        expect(ways.where((w) => w == AskWay.why), hasLength(1));
        expect(ways.first, AskWay.usual);
        expect(find.byType(RoundEnd), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 500);
      }
    });

    testWidgets('with reduce motion it is there at once', (tester) async {
      final (who, _) = await begin(tester, gaps(), reduceMotion: true);
      await answerNow(tester);
      await next(tester);
      expect(find.byType(ExercisePage), findsOneWidget);
      final then = tester.getRect(find.byType(AnswerPill).first);
      await tester.pump();
      expect(marks(tester).indexOf(StepMark.current), 1);
      await frames(tester, 1000);
      expect(tester.getRect(find.byType(AnswerPill).first), then);
      expect(who.answers, hasLength(1));
    });

    testWidgets('a page outside a round comes as it did', (tester) async {
      await openKind(tester, kinds.first);
      expect(find.byType(ExercisePage), findsOneWidget);
      expect(find.byType(ComesUp), findsNothing);
      expect(find.byType(ComesInSight), findsNothing);
    });
  });

  group('the end', () {
    testWidgets('two mistakes: exactly these two are marked', (tester) async {
      await begin(tester, gaps());
      final steps = await playAsks(tester, wrong: {1, 4});
      await frames(tester, 1500);
      expect(find.text(RoundEnd.practised), findsOneWidget);
      expect(find.text(RoundEnd.yours), findsOneWidget);
      expect(find.text(RoundEnd.yoursEn), findsOneWidget);
      expect(find.text(RoundEnd.again), findsNWidgets(2));
      expect(
        [for (final card in cards(tester)) card.attributedLabel!.string],
        [
          for (final (i, step) in steps.cast<GapStep>().indexed)
            [
              StepsV1.filled(step.sentence, step.options.take(1)),
              step.en,
              if (i == 1 || i == 4) ...[RoundEnd.again, RoundEnd.againEn],
            ].join(' '),
        ],
      );
      expect(
        [
          for (final paper in tester.widgetList<CustomPaint>(papers()))
            (paper.painter! as dynamic).edge != null,
        ],
        [false, true, false, false, true, false],
      );
      expect(find.text(GrammarCardView.comesBack), findsOneWidget);
    });

    testWidgets('nothing missed: nothing is marked', (tester) async {
      await begin(tester, gaps());
      await playAsks(tester);
      await frames(tester, 1500);
      expect(papers(), findsNWidgets(6));
      expect(find.text(RoundEnd.again), findsNothing);
      expect(find.text(GrammarCardView.comesBack), findsNothing);
    });

    testWidgets('the dots open one after the other, 70 ms apart', (
      tester,
    ) async {
      await begin(tester, gaps());
      await toTheLast(tester);
      final dots = tester.getRect(find.byType(ProgressDots));
      await next(tester);
      final since = <double>[];
      // (Where a paper is on its way, by its painter's own time.)
      List<double> opens() => [
        for (final paper in tester.widgetList<CustomPaint>(papers()))
          ((paper.painter! as dynamic).opens as Animation<double>).value,
      ];
      // (Once the last paper is in its dot, 2026-12-28: some 30 ms later than when
      // it had a time of its own.)
      await tester.pump(const Duration(milliseconds: 300));
      expect(opens(), everyElement(0));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 1));
      for (final paper in tester.widgetList<CustomPaint>(papers())) {
        since.add(((paper.painter! as dynamic).from() as Rect).width);
      }
      expect(since, [7, 7, 7, 7, 7, 18]);
      await tester.pump(const Duration(milliseconds: 230));
      final now = opens();
      for (var i = 1; i < 4; i++) {
        expect(now[i - 1] - now[i], closeTo(70 / 460, 0.002));
      }
      await tester.pump(RoundEnd.openingOf(6));
      expect(opens(), everyElement(1));
      expect(dots.right, lessThan(390));
    });

    testWidgets('"Weiter" tapped twice does not leave it out', (tester) async {
      for (final apart in [80, 250, 400]) {
        final (_, log) = await begin(tester, gaps().take(2).toList());
        await toTheLast(tester, of: 2);
        final place = tester.getCenter(weiter());
        await tester.tapAt(place);
        await tester.pump(Duration(milliseconds: apart));
        await tester.tapAt(place);
        // (Where the end has its own.)
        final own = find.byType(ContinueButton).last;
        await tester.tapAt(tester.getCenter(own));
        await tester.pump();
        expect(log, ['done'], reason: '$apart ms');
        await frames(tester, 1500);
        await tester.tap(weiter());
        expect(log, ['done', 'next']);
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 500);
      }
    });

    testWidgets('a sentence opens with its sign and its reason, and closes', (
      tester,
    ) async {
      await begin(tester, gaps());
      final steps = (await playAsks(tester)).cast<GapStep>();
      await frames(tester, 1500);
      final reasons = [for (final step in steps) step.show!.de];
      SemanticsProperties card(int i) => cards(tester)[i];
      bool told(int i) => find
          .text(reasons[i])
          .evaluate()
          .any(
            (e) =>
                (e.renderObject! as RenderBox).hasSize &&
                tester
                    .getRect(papers().at(i))
                    .contains(
                      (e.renderObject! as RenderBox).localToGlobal(Offset.zero),
                    ),
          );
      final closed = tester.getSize(papers().first);
      expect(card(0).expanded, isFalse);
      await tester.tapAt(
        tester.getRect(papers().first).centerLeft + const Offset(60, 0),
      );
      await frames(tester, 1200);
      expect(card(0).expanded, isTrue);
      expect(told(0), isTrue);
      expect(tester.getSize(papers().first).height, greaterThan(closed.height));
      // Another one opens under it, and it stays as it is.
      final stays = tester.getRect(papers().first);
      await tester.tapAt(
        tester.getRect(papers().at(1)).centerLeft + const Offset(60, 0),
      );
      await frames(tester, 1200);
      expect((card(0).expanded, card(1).expanded), (true, true));
      expect(tester.getSize(papers().first), stays.size);
      expect(told(1), isTrue);
      await tester.tapAt(
        tester.getRect(papers().first).centerLeft + const Offset(60, 0),
      );
      await frames(tester, 1200);
      expect(card(0).expanded, isFalse);
      expect(tester.getSize(papers().first), closed);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a table has its columns\' names, and opens with what stands '
        'in them', (tester) async {
      await begin(tester, mixed(), size: const Size(390, 1200));
      final steps = await playAsks(tester);
      await frames(tester, 1500);
      final sort = steps.indexWhere((s) => s is SortStep);
      final endings = steps.indexWhere((s) => s is EndingsStep);
      final chips = find.descendant(
        of: papers().at(sort),
        matching: find.byType(ArticleChip),
      );
      // (Three as its name, three over what stands in them.)
      expect(chips, findsNWidgets(6));
      expect(cards(tester)[sort].attributedLabel!.string, 'der · die · das');
      expect(cards(tester)[endings].attributedLabel!.string, 'lernen to learn');
      final closed = [
        for (final i in [sort, endings]) tester.getSize(papers().at(i)).height,
      ];
      for (final i in [sort, endings]) {
        await tester.tapAt(
          tester.getTopLeft(papers().at(i)) + const Offset(200, 20),
        );
        await frames(tester, 1000);
      }
      for (final (n, (i, text)) in [
        (sort, 'Krankenhaus, Bett'),
        (endings, 'lernst'),
      ].indexed) {
        expect(
          find.descendant(of: papers().at(i), matching: find.text(text)),
          findsOneWidget,
        );
        expect(
          tester.getSize(papers().at(i)).height,
          greaterThan(closed[n] + 40),
        );
      }
      expect(find.text('Jedes Nomen hat ein Genus.'), findsOneWidget);
    });

    testWidgets('it fits a small phone, and only its sentences scroll', (
      tester,
    ) async {
      for (final scale in [1.0, 1.6]) {
        await begin(
          tester,
          mixed(),
          size: const Size(320, 568),
          textScale: scale,
        );
        await playAsks(tester, wrong: {0, 3});
        await frames(tester, 1500);
        final list = find.byType(SingleChildScrollView);
        expect(find.byType(Scrollable), findsOneWidget);
        final fixed = [
          find.text(RoundEnd.practised),
          find.widgetWithText(ContinueButton, 'Weiter'),
          find.text(GrammarCardView.anotherRound),
        ];
        final places = [for (final f in fixed) tester.getRect(f)];
        for (final at in places) {
          expect(at.top, greaterThanOrEqualTo(0));
          expect(at.bottom, lessThanOrEqualTo(568 - 34));
        }
        // There is room for the sentences.
        expect(tester.getSize(list).height, greaterThan(170));
        for (var i = 0; i < 6; i++) {
          await tester.ensureVisible(papers().at(i));
          await tester.pump();
          final at = tester.getRect(papers().at(i));
          expect(at.left, greaterThanOrEqualTo(0));
          expect(at.right, lessThanOrEqualTo(320));
          if (cards(tester)[i].button ?? false) {
            await tester.tapAt(at.topLeft + const Offset(40, 24));
            await frames(tester, 1000);
            expect(cards(tester)[i].expanded, isTrue, reason: '$i at $scale');
          }
          expect(tester.takeException(), isNull);
        }
        expect([for (final f in fixed) tester.getRect(f)], places);
        expect(
          tester.getRect(find.text(GrammarCardView.comesBack)).left,
          greaterThanOrEqualTo(0),
        );
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 500);
      }
    });

    testWidgets('with reduce motion all of it is there at once', (
      tester,
    ) async {
      await begin(tester, gaps(), reduceMotion: true);
      await toTheLast(tester);
      await next(tester);
      final places = [
        for (final e in papers().evaluate())
          tester.getRect(find.byElementPredicate((x) => x == e)),
      ];
      expect(places, hasLength(6));
      expect([
        for (final paper in tester.widgetList<CustomPaint>(papers()))
          ((paper.painter! as dynamic).opens as Animation<double>).value,
      ], everyElement(1));
      final first = papers().first;
      await tester.pump(ExerciseTiming.touch);
      await tester.tapAt(
        tester.getRect(first).centerLeft + const Offset(60, 0),
      );
      await tester.pump();
      final open = tester.getSize(first).height;
      expect(open, greaterThan(places.first.height));
      await frames(tester, 1000);
      expect(tester.getSize(first).height, open);
    });
  });

  group('looks', () {
    for (final (name, theme, size, scale) in [
      ('light', AppTheme.light, const Size(390, 844), 1.0),
      ('dark', AppTheme.dark, const Size(390, 844), 1.0),
      ('small_large', AppTheme.light, const Size(320, 568), 1.6),
    ]) {
      testWidgets('the end of a round, $name', (tester) async {
        await begin(
          tester,
          mixed(),
          theme: theme,
          size: size,
          textScale: scale,
        );
        final steps = await playAsks(tester, wrong: {1, 3});
        await frames(tester, 1500);
        // One sentence is open, and a table. (Since 2026-12-23 a round has one
        // table at most while there is anything else, so the second one of
        // these six comes last; and one of the six is asked as a Warum?. The
        // sentence that is open is that one, which stands near the table.)
        final why = steps.indexWhere((s) => s is RuleAsk);
        for (final i in [
          scale == 1 ? why : steps.indexWhere((s) => s is ChangeStep),
          if (scale == 1) steps.indexWhere((s) => s is SortStep),
        ]) {
          await tester.ensureVisible(papers().at(i));
          await tester.pump();
          await tester.tapAt(
            tester.getTopLeft(papers().at(i)) + const Offset(160, 24),
          );
          await frames(tester, 1200);
        }
        if (scale == 1) {
          await tester.ensureVisible(papers().at(why));
          await tester.pump();
        }
        await frames(tester, 1500);
        await expectLater(
          find.byType(AmbientWash),
          matchesGoldenFile('goldens/round_end_$name.png'),
        );
      });
    }

    testWidgets('a sentence on its way into its dot', (tester) async {
      await begin(tester, mixed());
      await answerNow(tester);
      await frames(tester, 400);
      await next(tester);
      await tester.pump(const Duration(milliseconds: 90));
      await expectLater(
        find.byType(AmbientWash),
        matchesGoldenFile('goldens/round_turn_light.png'),
      );
    });
  });
}
