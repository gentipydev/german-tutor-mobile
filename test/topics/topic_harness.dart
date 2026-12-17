import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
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

/// A finger across a training's page, as a learner swipes on to the next
/// step (or, with [back], to the one before). The words and the expressions
/// have no "Weiter" since 2026-12-17: this, or a dot of the pill ([dotOf]),
/// is how the learner moves on from them.
Future<void> swipeStep(WidgetTester tester, {bool back = false}) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byType(PageView)),
  );
  for (var i = 0; i < 10; i++) {
    await gesture.moveBy(Offset(back ? 30 : -30, 0));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await tester.pump();
}

/// The progress pill's dot of step [i] (from 0), to tap.
Finder dotOf(int i) => find
    .descendant(
      of: find.byType(ProgressDots),
      matching: find.byType(GestureDetector),
    )
    .at(i);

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

/// The placement card showing [text] (a word, "Weiß nicht" is null).
Finder cardOf(String? text) =>
    find.byWidgetPredicate((w) => w is PlacementCard && w.option?.text == text);

CardLook lookOf(WidgetTester tester, String? text) =>
    tester.widget<PlacementCard>(cardOf(text)).look;

/// The reply card showing [text]; the last one if it shows twice (the chat
/// line is the latest).
Finder replyOf(String text) =>
    find.byWidgetPredicate((w) => w is ReplyCard && w.text == text);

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
