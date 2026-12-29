// A round of a rule has a thread (2026-12-23): "Weiter" folds the finished
// sentence into its dot, the next exercise comes up from the answers, and in
// the end the dots open into the round's sentences.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_ask.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/theme_context.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/course/course_page.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/exercise/page_turn.dart';
import 'package:german_tutor_mobile/widgets/exercise/same_paper.dart';
import 'package:german_tutor_mobile/widgets/exercise/verdict.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/round_end.dart';
import 'package:german_tutor_mobile/widgets/grammar/rule_ask_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/showcase_foot.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/rule_scene_view.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/speech_bubble.dart';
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

/// The rule that is practised here.
const rule = 'case.accusative';

/// A round of [items], begun: its first exercise is in its place. [framed]: with
/// the row over it that the app's page has, and its ×. [stage]: how the rule is
/// asked by now.
Future<(FakeGrammarLearner, List<String>)> begin(
  WidgetTester tester,
  List<PracticeItem> items, {
  ThemeData? theme,
  Size size = const Size(390, 844),
  double textScale = 1,
  bool reduceMotion = false,
  bool framed = false,
  RuleStage stage = RuleStage.choose,
}) async {
  final who = FakeGrammarLearner(), log = <String>[];
  who.practice[rule] = RulePractice(stage: stage);
  final card = GrammarCardView(
    card: fixtureStages()[rule]!.practising(items),
    help: true,
    level: TopicLevel.a1,
    seed: 1,
    learner: who,
    cues: StepCues.alone(onNext: () => log.add('next')),
    onDone: () => log.add('done'),
  );
  await show(
    tester,
    framed ? CoursePageFrame(onClose: () {}, child: card) : page(card),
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
Future<void> toTheLast(
  WidgetTester tester, {
  int of = 6,
  Set<int> wrong = const {},
}) async {
  for (var i = 0; i < of; i++) {
    await answerNow(tester, wrong: wrong.contains(i));
    if (i + 1 < of) {
      await next(tester);
      await frames(tester, 700);
    }
  }
}

List<StepMark> marks(WidgetTester tester) =>
    tester.widget<ProgressDots>(find.byType(ProgressDots)).marks;

/// What [parent] finds, from the top of the screen down. (The sentences of a
/// round's end are built from below, as those over them are painted over them.)
class Downwards extends FinderBase<Element> with ChainedFinderMixin<Element> {
  Downwards(this.parent);

  @override
  final Finder parent;

  @override
  String describeMatch(Plurality plurality) =>
      '${parent.describeMatch(plurality)}, from the top down';

  @override
  Iterable<Element> filter(Iterable<Element> parentCandidates) {
    double top(Element e) =>
        (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy;
    return parentCandidates.toList()..sort((a, b) => top(a).compareTo(top(b)));
  }
}

/// What a screen reader has of each sentence in the end.
List<SemanticsProperties> cards(WidgetTester tester) => [
  for (final s in tester.widgetList<Semantics>(
    Downwards(
      find.descendant(
        of: find.byType(SingleChildScrollView),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.container &&
              w.properties.attributedLabel != null,
        ),
      ),
    ),
  ))
    s.properties,
];

/// The papers the sentences stand on.
FinderBase<Element> papers() => Downwards(
  find.byWidgetPredicate(
    (w) => w is CustomPaint && '${w.painter.runtimeType}' == '_OpeningPaper',
  ),
);

/// How far each of them is open.
List<double> opens(WidgetTester tester) => [
  for (final paper in tester.widgetList<CustomPaint>(papers()))
    ((paper.painter! as dynamic).opens as Animation<double>).value,
];

/// The way on, at the foot.
Finder onwards() => find.widgetWithText(ContinueButton, 'Weiter');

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
  group('from the rule to its exercises', () {
    /// The rule's card at rest, with its "back".
    Future<InnerBack> open(
      WidgetTester tester, {
      ThemeData? theme,
      bool reduceMotion = false,
    }) async {
      final back = InnerBack();
      await show(
        tester,
        page(
          GrammarCardView(
            card: fixtureStages()[rule]!.practising(gaps()),
            help: true,
            level: TopicLevel.a1,
            learner: FakeGrammarLearner(),
            cues: StepCues.alone(back: back),
            onDone: () {},
          ),
        ),
        theme: theme,
        reduceMotion: reduceMotion,
      );
      await frames(tester, 6000);
      return back;
    }

    /// Where the paper of [page] shows its fill and nothing else: near its lower
    /// corner on the right.
    Offset onPaper(WidgetTester tester, Type page) =>
        tester
            .getRect(
              find.descendant(
                of: find.byType(page),
                matching: find.byType(PaperHere),
              ),
            )
            .bottomRight -
        const Offset(16, 28);

    for (final (name, theme) in [
      ('light', AppTheme.light),
      ('dark', AppTheme.dark),
    ]) {
      testWidgets('the paper and the title stay, and only their words change: '
          'there and back, $name', (tester) async {
        final back = await open(tester, theme: theme);
        final title = tester.getRect(find.text('Akkusativ')).deflate(1);
        final fill = SpeechBubble.fillFor(
          tester.element(find.byType(GrammarCardView)).colors,
        );

        /// How far the paper is from its own colour there, and how much of the
        /// title shows.
        Future<(double, int)> look(Offset at) async {
          final (wide, all) = await painted(tester);
          final i = 4 * (at.dy.round() * wide + at.dx.round());
          final off = [
            for (final (k, want) in [fill.r, fill.g, fill.b].indexed)
              (all[i + k] - 255 * want).abs(),
          ].reduce(math.max);
          final ground = all[4 * (title.top.ceil() * wide + 4) + 1];
          var ink = 0;
          for (var y = title.top.ceil(); y < title.bottom; y++) {
            for (var x = title.left.ceil(); x < title.right; x++) {
              ink += (all[4 * (y * wide + x) + 1] - ground).abs();
            }
          }
          return (off, ink);
        }

        Future<void> change(
          Type from,
          Type to,
          Future<void> Function() go,
        ) async {
          final at = onPaper(tester, from);
          final (_, before) = await look(at);
          await go();
          await tester.pump();
          final then = onPaper(tester, to);
          final seen = <int>[];
          for (var t = 0; t < 500; t += 20) {
            await tester.pump(const Duration(milliseconds: 20));
            // (On both papers.)
            final (off, ink) = await look(at.dy < then.dy ? at : then);
            expect(off, lessThan(4), reason: '$to after $t ms');
            seen.add(ink);
          }
          expect(find.byType(from), findsNothing);
          final least = math.min(before, seen.last);
          expect(seen.reduce(math.min), greaterThan(0.9 * least));
        }

        await change(
          RuleSceneView,
          ExercisePage,
          () => tester.tap(find.text(GrammarCardView.practise)),
        );
        await change(ExercisePage, RuleSceneView, () async => back.pop());
      });
    }

    testWidgets('the second tap of a double tap on "Üben" is no answer', (
      tester,
    ) async {
      for (var after = 40; after < 350; after += 60) {
        await open(tester);
        final at = tester.getCenter(find.text(GrammarCardView.practise));
        await tester.tapAt(at);
        await tester.pump();
        await tester.pump(Duration(milliseconds: after));
        await tester.tapAt(at);
        await frames(tester, 1500);
        // ("Weiß nicht" stands there now.)
        expect(verdictOf(tester), isNull, reason: 'after $after ms');
        expect(marks(tester).first, StepMark.current);
        await tester.tapAt(at);
        await frames(tester, 1500);
        expect(verdictOf(tester), Verdict.missed);
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 500);
      }
    });

    testWidgets('back on the way there: the rule is there again, whole', (
      tester,
    ) async {
      final back = await open(tester);

      /// How much of a page shows.
      double shows(Type page) {
        final whole = find.ancestor(
          of: find.byType(page),
          matching: find.descendant(
            of: find.byType(SamePaper),
            matching: find.byType(FadeTransition),
          ),
        );
        // (The outermost one there.)
        return tester.widgetList<FadeTransition>(whole).last.opacity.value;
      }

      for (final after in [20, 140, 200, 300]) {
        await tester.tap(find.text(GrammarCardView.practise));
        await tester.pump();
        await tester.pump(Duration(milliseconds: after));
        final was = shows(ExercisePage);
        expect(back.pop(), isTrue);
        await tester.pump();
        // (What is there of the exercise goes from where it was: no flash.)
        expect(shows(ExercisePage), closeTo(was, 0.001));
        expect(shows(RuleSceneView), 0);
        await frames(tester, 1000);
        expect(find.byType(ExercisePage), findsNothing);
        expect(
          find.text(GrammarCardView.practise).hitTestable(),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('with reduce motion it is there at once', (tester) async {
      final back = await open(tester, reduceMotion: true);
      await tester.tap(find.text(GrammarCardView.practise));
      await tester.pump();
      expect(find.byType(RuleSceneView), findsNothing);
      expect(find.byType(ExercisePage), findsOneWidget);
      back.pop();
      await tester.pump();
      expect(find.byType(ExercisePage), findsNothing);
      expect(find.byType(RuleSceneView), findsOneWidget);
      await tester.pump(ExerciseTiming.touch);
    });
  });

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

    testWidgets(
      'a paper is in its dot after the time a round\'s end counts on',
      (tester) async {
        await begin(tester, gaps());
        await answerNow(tester);
        await next(tester);
        var ms = 0;
        while (marks(tester).first != StepMark.done) {
          await tester.pump(const Duration(milliseconds: 10));
          ms += 10;
        }
        expect(ms, closeTo(TurningPages.folds.inMilliseconds, 10));
        await frames(tester, 1000);
        // (So however short a round is, its last dot opens after that.)
        for (var count = 1; count <= 6; count++) {
          expect(
            RoundEnd.lastOf(count),
            greaterThanOrEqualTo(TurningPages.folds),
          );
        }
      },
    );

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
    /// The loops on it: the sign of what comes back.
    Finder loops() => find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is VerdictSign,
    );

    testWidgets('two mistakes: exactly these two come back, with the sign they '
        'had on their pages', (tester) async {
      await begin(tester, gaps());
      final steps = await playAsks(tester, wrong: {1, 4});
      await frames(tester, 2000);
      expect(find.text(RoundEnd.practised), findsOneWidget);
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
      for (var i = 0; i < 6; i++) {
        final loop = find.descendant(of: papers().at(i), matching: loops());
        if (i != 1 && i != 4) {
          expect(loop, findsNothing, reason: '$i');
          continue;
        }
        final sign = tester.widget<CustomPaint>(loop).painter! as VerdictSign;
        expect(sign.verdict, Verdict.missed);
        expect(sign.t, 1);
        expect(sign.ink, tester.element(loop).tutorColors.correction);
      }
    });

    testWidgets('nothing missed: nothing is marked', (tester) async {
      await begin(tester, gaps());
      await playAsks(tester);
      await frames(tester, 2000);
      expect(papers(), findsNWidgets(6));
      expect(find.text(RoundEnd.again), findsNothing);
      expect(loops(), findsNothing);
    });

    testWidgets('it says how the rule is asked next time, also when something '
        'was missed', (tester) async {
      for (final (at, wrong, next) in [
        (RuleStage.choose, <int>{}, RuleStage.build),
        (RuleStage.choose, {3}, RuleStage.build),
        // (Nearly: as before. Its forms are picked again, which needs no word:
        // what was missed says that it comes back.)
        (RuleStage.choose, {1, 4}, RuleStage.choose),
        (RuleStage.build, {1, 4}, RuleStage.build),
        // (Hardly any: a step back.)
        (RuleStage.write, {0, 1, 2, 3}, RuleStage.build),
      ]) {
        final (who, _) = await begin(tester, gaps(), stage: at);
        await playAsks(tester, wrong: wrong);
        await frames(tester, 2000);
        expect(who.practiceOf(rule).stage, next, reason: '$at, $wrong');
        for (final MapEntry(key: stage, value: (de, en))
            in GrammarCardView.nextTime.entries) {
          final once = stage == next ? findsOneWidget : findsNothing;
          expect(find.text(de), once, reason: '$at, $wrong');
          expect(find.text(en), once, reason: '$at, $wrong');
        }
        expect(find.text(RoundEnd.again), findsNWidgets(wrong.length));
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 500);
      }
    });

    testWidgets('one glance: all six sentences are in sight, and the way on is '
        'where every page had it', (tester) async {
      await begin(tester, gaps(), framed: true, stage: RuleStage.build);
      await toTheLast(tester, wrong: {1, 4});
      final way = tester.getRect(onwards());
      await next(tester);
      await frames(tester, 2000);
      expect(find.text(RoundEnd.again), findsNWidgets(2));
      expect(
        find.text(GrammarCardView.nextTime[RuleStage.build]!.$1),
        findsOneWidget,
      );
      final list = tester.getRect(find.byType(SingleChildScrollView));
      expect(papers(), findsNWidgets(6));
      for (var i = 0; i < 6; i++) {
        final at = tester.getRect(papers().at(i));
        expect(at.top, greaterThanOrEqualTo(list.top), reason: '$i');
        expect(at.bottom, lessThanOrEqualTo(list.bottom), reason: '$i');
      }
      expect(tester.getRect(onwards()), way);
    });

    testWidgets('what can be touched is as large as a finger', (tester) async {
      await begin(tester, mixed());
      await playAsks(tester);
      await frames(tester, 2000);
      final link = find.byType(FootLink);
      for (final at in [
        for (var i = 0; i < 6; i++) tester.getSize(papers().at(i)),
        tester.getSize(onwards()),
        tester.getSize(link),
      ]) {
        expect(at.height, greaterThanOrEqualTo(48));
        expect(at.width, greaterThanOrEqualTo(48));
      }
      // Another round.
      await tester.tap(link);
      await frames(tester, 1500);
      expect(find.byType(RoundEnd), findsNothing);
      expect(marks(tester).indexOf(StepMark.current), 0);
    });

    testWidgets('the dots open one after the other, 70 ms apart, from where the '
        'header had them', (tester) async {
      await begin(tester, gaps());
      await toTheLast(tester);
      final row = tester.getTopLeft(find.byType(ProgressDots));
      final dots = [
        for (final at in ProgressDots.placesOf(marks(tester))) at.shift(row),
      ];
      await next(tester);
      // They are there in every frame, and wait until the last page gives way.
      Rect from(int i) {
        final paper = tester.widget<CustomPaint>(papers().at(i));
        return ((paper.painter! as dynamic).from() as Rect).shift(
          tester.getTopLeft(papers().at(i)),
        );
      }

      for (var i = 0; i < 6; i++) {
        expect((from(i).topLeft - dots[i].topLeft).distance, lessThan(0.01));
        expect(from(i).size, dots[i].size);
      }
      expect([
        for (final paper in tester.widgetList<CustomPaint>(papers()))
          (paper.painter! as dynamic).begun,
      ], everyElement(isTrue));
      await tester.pump(const Duration(milliseconds: 100));
      expect(opens(tester), everyElement(0));
      await tester.pump(const Duration(milliseconds: 250));
      final now = opens(tester);
      expect(now.first, closeTo(250 / 460, 0.002));
      for (var i = 1; i < 4; i++) {
        expect(now[i - 1] - now[i], closeTo(70 / 460, 0.002));
      }
      expect(now.last, 0);
      // The last one begins to open 350 ms after the first, and takes 460.
      await tester.pump(const Duration(milliseconds: 550));
      expect(opens(tester).last, lessThan(1));
      await tester.pump(const Duration(milliseconds: 20));
      expect(opens(tester), everyElement(1));
    });

    testWidgets(
      'a sentence on its way passes behind those that come before it: '
      'their words only ever get clearer',
      (tester) async {
        await begin(tester, gaps());
        await toTheLast(tester);
        await next(tester);
        while (opens(tester).first < 0.7) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        // (Where the first one's paper is already, and its words come in.)
        final card = tester.getRect(papers().first);
        Future<int> ink() async {
          final (wide, all) = await painted(tester);
          var ink = 0;
          for (var y = card.top.ceil() + 8; y < card.bottom - 8; y++) {
            for (var x = card.left.ceil() + 60; x < card.right - 40; x++) {
              ink += 255 - all[4 * (y * wide + x) + 1];
            }
          }
          return ink;
        }

        var was = await ink();
        final first = was;
        while (opens(tester).last < 1) {
          await tester.pump(const Duration(milliseconds: 20));
          final now = await ink();
          // (To a hair: the edges of letters are rounded.)
          expect(now, greaterThan(was * 0.99), reason: '${opens(tester)}');
          was = now;
        }
        expect(was, greaterThan(2 * first));
      },
    );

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

    testWidgets('a table has its columns\' names and its words, and opens with '
        'where each stands', (tester) async {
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
      const words = 'Tisch, Lampe, Krankenhaus, Bett';
      expect(
        cards(tester)[sort].attributedLabel!.string,
        'der · die · das $words',
      );
      expect(cards(tester)[endings].attributedLabel!.string, 'lernen to learn');
      final said = find.descendant(
        of: papers().at(sort),
        matching: find.text(words),
      );
      expect(tester.getSize(said).height, greaterThan(12));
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
      // (Open, the table says it all, and nothing is there twice.)
      final line = find.ancestor(
        of: said,
        matching: find.byType(SizeTransition),
      );
      expect(tester.getSize(line.first).height, 0);
      expect(cards(tester)[sort].attributedLabel!.string, 'der · die · das');
      expect(find.text('Jedes Nomen hat ein Genus.'), findsOneWidget);
    });

    testWidgets('it fits a small phone, and only its sentences scroll', (
      tester,
    ) async {
      for (final (scale, wrong) in [
        for (final scale in [1.0, 1.6]) ...[
          (scale, {3}),
          (scale, {0, 3}),
        ],
      ]) {
        await begin(
          tester,
          mixed(),
          size: const Size(320, 568),
          textScale: scale,
          framed: true,
        );
        await playAsks(tester, wrong: wrong);
        await frames(tester, 2000);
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
        expect(find.text(RoundEnd.again), findsNWidgets(wrong.length));
        // How it goes on: at the foot, or with large text under the sentences. (After
        // two misses it is asked as before, and there is nothing to say of it.)
        final said = find.text(GrammarCardView.nextTime[RuleStage.build]!.$1);
        expect(
          find.descendant(of: list, matching: said),
          scale > 1 && wrong.length == 1 ? findsOneWidget : findsNothing,
        );
        if (wrong.length == 1) {
          if (scale > 1) await tester.ensureVisible(said);
          await tester.pump();
          final at = tester.getRect(said);
          expect(at.left, greaterThanOrEqualTo(24));
          expect(at.right, lessThanOrEqualTo(320 - 24));
          expect(at.bottom, lessThanOrEqualTo(places[1].top));
        }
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
      expect(opens(tester), everyElement(1));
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

    for (final (name, theme) in [
      ('light', AppTheme.light),
      ('dark', AppTheme.dark),
    ]) {
      testWidgets('the end at one glance, $name', (tester) async {
        await begin(
          tester,
          gaps(),
          theme: theme,
          framed: true,
          stage: RuleStage.build,
        );
        await playAsks(tester, wrong: {1, 4});
        await frames(tester, 2000);
        await expectLater(
          find.byType(AmbientWash),
          matchesGoldenFile('goldens/round_end_glance_$name.png'),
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
