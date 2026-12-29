import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/edge_fade.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_metrics.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/set_sentence.dart';
import 'package:german_tutor_mobile/widgets/exercise/verdict.dart';
import 'package:german_tutor_mobile/widgets/exercise/with_paper.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/choice_view.dart';
import 'package:german_tutor_mobile/widgets/topics/reply_card.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';
import 'package:german_tutor_mobile/widgets/topics/step_swipe.dart';

import 'fake_topics.dart';

/// [child] on a phone (390 × 844, an iPhone's insets), in [theme], with
/// the learner's text at [textScale] and, if asked, reduce motion.
Future<void> show(
  WidgetTester tester,
  Widget child, {
  ThemeData? theme,
  double textScale = 1,
  bool reduceMotion = false,
  Size size = const Size(390, 844),
  EdgeInsets insets = const EdgeInsets.only(top: 47, bottom: 34),
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = FakeViewPadding(
    top: insets.top * 3,
    bottom: insets.bottom * 3,
  );
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      ),
      home: AmbientWash(child: child),
    ),
  );
}

/// A step on its own, filling a page under a SafeArea.
Widget page(Widget step) => SafeArea(child: step);

/// [ms] of 50 ms frames.
Future<void> frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The words of a step come, scattered, and find their groups; then what waits
/// for that (the hint, the way on).
Future<void> wordsLand(WidgetTester tester) => frames(tester, 3600);

TopicDetail detailOf(String id, {bool help = false}) =>
    TopicDetail.fromJson(detailJson(id, help: help));

/// A finger across a topic's page, as a learner swipes on to the next step
/// (or, [back], to the one before): [by] px in 160 ms, then a moment for the
/// page to settle. (Until 2026-12-27 the pages followed no finger, and this was
/// a tap on the pill's next dot.)
Future<void> drag(
  WidgetTester tester, {
  bool back = false,
  double by = 300,
  Offset? from,
}) async {
  final gesture = await tester.startGesture(
    from ?? tester.getCenter(find.byType(PageView)),
  );
  for (var i = 0; i < 10; i++) {
    await gesture.moveBy(Offset((back ? by : -by) / 10, 0));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await tester.pump();
  await frames(tester, 800);
}

/// The progress pill's dot of step [i] (from 0), to tap: any step, forward too.
Finder dotOf(int i) => find
    .descendant(
      of: find.byType(ProgressDots),
      matching: find.byType(GestureDetector),
    )
    .at(i);

/// The flag after the dots that leads to Fertig, once Fertig was reached.
Finder endMark() => find.byKey(ProgressDots.endKey);

/// Where a step offers its way on, as the learner can tap it now: in a topic
/// the sign of a swipe, elsewhere (and for a screen reader) "Weiter".
Finder wayOn() => find
    .byWidgetPredicate(
      (w) => switch (w) {
        SwipeSign(:final label) => label == 'Weiter',
        ContinueButton(:final text) => text == 'Weiter',
        _ => false,
      },
    )
    .hitTestable();

/// The first of them (a step may show more than one).
Finder weiter() => wayOn().first;

/// "Prüfen", there once every place of a sentence to build is taken: nothing of
/// it is judged before (2026-12-23).
Finder pruefen() => find.text(PageFoot.checks).hitTestable();

/// The paper's window as it cuts [tile], on the page; null: all of it shows.
Rect? windowOf(WidgetTester tester, Finder tile) {
  final cut = find.ancestor(of: tile, matching: find.byType(WithPaper)).first;
  final window = tester.widget<WithPaper>(cut).window;
  return window?.shift(tester.getTopLeft(cut));
}

/// The haptics asked for, by type ("HapticFeedbackType.lightImpact").
List<String> recordHaptics(WidgetTester tester) {
  final haptics = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add('${call.arguments}');
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return haptics;
}

/// What shows [text] to tap: an exercise's pill, or a reply's card in a
/// dialogue; null: "Weiß nicht".
Finder cardOf(String? text) => find.byWidgetPredicate(
  (w) => switch (w) {
    AnswerPill() => w.text == text,
    UnsureButton() => text == null,
    PlacementCard() => w.option?.text == text,
    _ => false,
  },
);

CardLook lookOf(WidgetTester tester, String? text) =>
    switch (tester.widget(cardOf(text))) {
      final AnswerPill pill => pill.look,
      final card => (card as PlacementCard).look,
    };

/// What the answered page says last, the rule above all, is in sight: all of it,
/// in its window over the foot. (What is longer than that begins at its top.)
/// Where the page has no room for the sentence and that at once, it goes on to it a
/// moment later: ask then.
void expectRuleInSight(WidgetTester tester, {String? reason}) {
  final said = find.byWidgetPredicate((w) => w is SaidLast && w.shown).last;
  expect(said, findsOneWidget, reason: reason);
  final window = _windowOf(tester, said), rule = tester.getRect(said);
  expect(rule.height, greaterThan(0), reason: reason);
  if (rule.height > window.height - EdgeFade.reach) {
    expect(
      rule.top,
      moreOrLessEquals(window.top + EdgeFade.reach, epsilon: 1),
      reason: reason,
    );
  } else {
    expect(rule.top, greaterThanOrEqualTo(window.top - 0.5), reason: reason);
    expect(rule.bottom, lessThanOrEqualTo(window.bottom + 0.5), reason: reason);
  }
  // (And it runs into nothing on the paper over it: 2026-12-29. Sorted words have
  // left theirs, and it stands there itself.)
  if (find
      .ancestor(of: said, matching: find.byType(PagePaper))
      .evaluate()
      .isNotEmpty) {
    return;
  }
  for (final e in _onPaper(
    (w) => w is RichText || w is CustomPaint,
  ).evaluate()) {
    final box = e.renderObject! as RenderBox;
    final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
    expect(
      bottom,
      lessThanOrEqualTo(rule.top + 0.5),
      reason: '$reason: ${e.widget}',
    );
  }
}

/// The same with less motion, from just after the answer on: what is wrong is read
/// first, then the rule shows itself, and then the page goes on to it.
Future<void> ruleComesInSight(WidgetTester tester, {String? reason}) async {
  await tester.pump(ExerciseTiming.seesWhy * 2);
  await tester.pump(ExerciseTiming.seesSign);
  await tester.pump();
  expect(tester.takeException(), isNull, reason: reason);
  expectRuleInSight(tester, reason: reason);
}

Finder _onPaper(WidgetPredicate what) => find.descendant(
  of: find.byType(PagePaper),
  matching: find.byWidgetPredicate(what),
);

/// What the page shows of [what], if that is long enough.
Rect _windowOf(WidgetTester tester, Finder what) {
  var window = tester.getRect(find.byType(ExercisePage));
  final around = find.ancestor(
    of: what,
    matching: find.byType(SingleChildScrollView),
  );
  for (var i = 0; i < around.evaluate().length; i++) {
    window = window.intersect(tester.getRect(around.at(i)));
  }
  return window;
}

/// The finished sentence on the answered paper is in sight: all its words, in its
/// window over the foot. (What is longer than that stands there from its beginning.)
void expectSentenceInSight(WidgetTester tester, {String? reason}) {
  final sentence = _onPaper((w) => w is FlowSentence || w is SentenceWords);
  final window = _windowOf(tester, sentence);
  final top = tester.getTopLeft(sentence).dy;
  final words = switch (tester.widget(sentence)) {
    FlowSentence(:final flow) =>
      (flow.lines - 1) * flow.pitch + flow.slotHeight,
    final other => (other as SentenceWords).sentence.letters,
  };
  expect(top, greaterThanOrEqualTo(window.top - 0.5), reason: reason);
  if (words <= window.height) {
    expect(top + words, lessThanOrEqualTo(window.bottom + 0.5), reason: reason);
  }
}

/// How the exercise on the page went, as its sheet says it; null: it isn't judged
/// yet. (What a screen reader hears of it: spoken_test.dart.)
Verdict? verdictOf(WidgetTester tester) =>
    tester.widget<PageSheet>(find.byType(PageSheet)).verdict;

/// The reply card showing [text]; the last one if it shows twice (the chat
/// line is the latest); in a choice, the card of the sentence to pick.
Finder replyOf(String text) => find.byWidgetPredicate(
  (w) =>
      (w is ReplyCard && w.text == text) || (w is OptionCard && w.text == text),
);

CardLook replyLook(WidgetTester tester, String text) =>
    tester.widget<ReplyCard>(replyOf(text).last).look;

/// Stands in for the training around one step: the answers it gives (the
/// first per question) and each "go on", with the answers given so far in
/// question order.
class StepRecorder {
  final answers = <int, bool>{};
  final nexts = <List<bool>>[];

  /// A one-question step's "go on"s, each with its answer.
  final firsts = <bool>[];

  late final StepCues cues = StepCues.alone(
    onNext: () {
      final given = [
        for (final q in answers.keys.toList()..sort()) answers[q]!,
      ];
      nexts.add(given);
      if (given.isNotEmpty) firsts.add(given.first);
    },
  );

  void answer(int q, bool right) => answers.putIfAbsent(q, () => right);
}
