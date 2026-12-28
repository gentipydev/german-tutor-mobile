import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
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
