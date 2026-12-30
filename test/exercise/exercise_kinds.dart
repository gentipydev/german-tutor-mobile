// How the exercises of every kind (lib/lab/exercise_kinds.dart, which the lab
// shows too) are opened and answered: what exercise_page_test.dart measures and
// draws.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart' show Recall;
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/grammar/task_views.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart';
import '../course/fake_sound.dart';
import '../grammar/word_parts_fits.dart' show placeOf, tileOf;
import '../topics/topic_harness.dart';

export 'package:german_tutor_mobile/lab/exercise_kinds.dart' show Kind, kinds;

/// The phones, text sizes and themes every kind has to stand on.
const looks = [
  (size: Size(390, 844), scale: 1.0, dark: false),
  (size: Size(390, 844), scale: 1.0, dark: true),
  (size: Size(390, 844), scale: 1.6, dark: false),
  (size: Size(390, 844), scale: 1.6, dark: true),
  (size: Size(320, 568), scale: 1.0, dark: false),
  (size: Size(320, 568), scale: 1.0, dark: true),
  (size: Size(320, 568), scale: 1.6, dark: false),
  (size: Size(320, 568), scale: 1.6, dark: true),
];

/// [kind] as it is asked, everything in its place; something to write with
/// the keyboard up. [sound]: the phone has a German voice.
Future<void> openKind(
  WidgetTester tester,
  Kind kind, {
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
  bool reduceMotion = false,
  bool help = true,
  StepCues? cues,
  ValueChanged<Recall>? onAnswer,
  FakeUnitSound? sound,
}) async {
  useSound(sound: sound);
  await show(
    tester,
    RoundFrame(
      child: kind.view(
        help: help,
        cues: cues ?? StepCues.alone(),
        onAnswer: onAnswer,
      ),
    ),
    size: size,
    textScale: scale,
    reduceMotion: reduceMotion,
    theme: dark ? AppTheme.dark : AppTheme.light,
  );
  keyboard(tester, kind.write ? Kind.keyboardOn(size) : 0);
  await frames(tester, 1300);
}

/// The keyboard [up] pt high, or away.
void keyboard(WidgetTester tester, double up) {
  // (A phone that small has no notch and no line at its lower edge.)
  final small = tester.view.physicalSize.height < 700 * 3;
  final top = small ? 20.0 : 47.0, edge = small ? 0.0 : 34.0;
  tester.view.viewInsets = FakeViewPadding(bottom: up * 3);
  tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: edge * 3);
  // (On its way it covers that line bit by bit.)
  tester.view.padding = FakeViewPadding(
    top: top * 3,
    bottom: math.max(0, edge - up) * 3,
  );
}

/// Answers it: wrong at first, so that all that can be said is said; what is
/// said aloud is shown. Then until everything stands.
Future<void> answerKind(WidgetTester tester, Kind kind) async {
  if (kind.say) {
    await tester.tap(find.text(SayTaskView.show).hitTestable());
  } else if (kind.write) {
    await tester.enterText(find.byType(TextField), 'ein');
    await tester.pump();
    await tester.tap(find.text(WriteTaskView.check).hitTestable());
    await tester.pump();
    keyboard(tester, 0);
  } else if (kind.why) {
    await tester.tapAt(centreOf(tester, 0));
  } else if (kind.rail) {
    await showDocks(tester);
    await tester.tap(find.byKey(const ValueKey('dock-3')));
  } else if (kind.parts) {
    final right = [
      for (final tile in kind.word.tiles)
        if (tile.home != null) tile,
    ];
    final wrong = kind.word.tiles.lastWhere((tile) => tile.home == null);
    for (final tile in [...right.take(right.length - 1), wrong, right.last]) {
      await tester.tap(tileOf(kind.word, tile.text, seed: Kind.seed));
      await frames(tester, 300);
      final place = placeOf(tile.places.first);
      if (place.evaluate().isNotEmpty) await tester.tap(place);
      await frames(tester, 900);
    }
  } else {
    await answer(tester, kind.exercise, wrong: true);
  }
  // (Until what was wrong has become right, its sign stands, and the page has gone
  // on to the rule where it has no room for both.)
  await frames(tester, 4800);
}

/// The loose word shows its places.
Future<void> showDocks(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('loose')));
  await frames(tester, 900);
}

/// The part that could go to two places shows them.
Future<void> showPlaces(WidgetTester tester, Kind kind) async {
  final two = kind.word.tiles.firstWhere((tile) => tile.places.length > 1);
  await tester.tap(tileOf(kind.word, two.text, seed: Kind.seed));
  await frames(tester, 900);
}

/// The middle of the word at [place] in a sentence whose words are touched.
Offset centreOf(WidgetTester tester, int place) =>
    tester.getCenter(find.byKey(ValueKey('word-$place')));
