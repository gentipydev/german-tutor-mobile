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
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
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

TopicDetail detailOf(String id, {bool help = false}) =>
    TopicDetail.fromJson(detailJson(id, help: help));

/// The progress pill's dot of step [i] (from 0), to tap. (Since 2026-12-18
/// the pill's dots, a step's "Weiter" and Fertig's flag ([endMark]) are the
/// ways between a training's steps: the pages never follow a finger.)
Finder dotOf(int i) => find
    .descendant(
      of: find.byType(ProgressDots),
      matching: find.byType(GestureDetector),
    )
    .at(i);

/// The flag after the dots that leads to Fertig, once Fertig was reached.
Finder endMark() => find.byKey(ProgressDots.endKey);

/// A training's "Weiter" as the learner can tap it now (the first, where a
/// step shows more than one).
Finder weiter() => find.byType(ContinueButton).hitTestable().first;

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
