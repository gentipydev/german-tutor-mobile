import 'package:flutter/material.dart';

import '../../grammar/scene.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';

/// The exercises' own sizes (2026-12-23). The placement check with Nico has
/// its own (`PlacementMetrics`): what changes here changes nothing there.
abstract final class ExerciseMetrics {
  /// From the page's edge to the paper, and from the paper's edge to its
  /// words.
  static const side = Space.lg, inset = 20.0;

  /// How big a sentence may be: the largest at which it needs at most
  /// [lines] lines; the last one, whatever it needs then.
  static const sentence = [26.0, 24.0, 22.0, 20.0];
  static const lines = 2, mostLines = 3;

  /// Where a page has the height ([PageRoom.tall]) the sentence is what fills it
  /// (2026-12-28): it is set larger than that, as long as it needs no more lines
  /// for it. (With large text it is that large already.)
  static List<double> larger(
    TextScaler scaler, {
    required bool tall,
    List<double> sizes = const [32, 29],
  }) => [
    if (tall)
      for (final size in sizes)
        if (scaler.scale(size) <= _largest) size,
  ];
  static const _largest = 42.0;

  /// What is set [at] the largest of the [larger] sizes at which it still needs
  /// the lines it needs in [usual]; that, if there is none.
  static T grown<T>(
    T usual,
    List<double> larger, {
    required T Function(double size) at,
    required int? Function(T set) lines,
  }) {
    final most = lines(usual);
    if (most == null) return usual;
    for (final size in larger) {
      final set = at(size);
      if (lines(set) case final needs? when needs <= most) return set;
    }
    return usual;
  }

  /// A word alone on its paper: what der, die or das belongs to.
  static const noun = [36.0, 32.0, 28.0, 24.0, 20.0];

  /// A pill to tap, and between two of them; the last row ends [last] over
  /// the foot.
  static const pill = 52.0, between = 12.0, last = 16.0;

  /// The words on the pills, never larger than the sentence; smaller where
  /// that would take the paper's room.
  static const pillText = [20.0, 18.0, 16.0, 14.0];

  /// A sentence to pick on its card, and the same.
  static const cardText = [18.0, 17.0, 16.0, 15.0, 14.0];

  /// [sizes], and with large text one more: that is as big on the screen then
  /// as a 16 is without.
  static List<double> withLarge(List<double> sizes, TextScaler scaler) =>
      scaler.scale(1) < 1.3 ? sizes : [...sizes, 12.0];

  /// With large text a sentence may be set smaller than that before every word
  /// of it gets a line of its own: on the screen it is still larger than the
  /// least is without.
  static List<double> belowLeast(TextScaler scaler) => [
    for (final size in const [18.0, 16.0, 14.0])
      if (scaler.scale(size) >= sentence.last * 1.1) size,
  ];

  /// The least a finger needs.
  static const touch = 48.0;

  /// The foot's one button.
  static const foot = 48.0;

  /// Tiles that show that they can be carried rise so far.
  static const shows = 20.0;

  /// Between the paper and what stands under it; and over and under a word's
  /// forms, where they stand between the two.
  static const under = Space.md, forms = 12.0;

  /// Between the paper and the row right over the keyboard.
  static const overKeys = Space.sm;

  static TextStyle taskStyle(TextTheme text) =>
      text.titleMedium!.copyWith(fontSize: 18, height: 1.3);

  /// What is given stands in plain weight.
  static TextStyle givenStyle(TextTheme text, double size) => text.titleMedium!
      .copyWith(fontSize: size, height: 1.35, fontWeight: FontWeight.w400);

  /// What the learner puts in stands in bold.
  static TextStyle answerStyle(TextTheme text, double size) =>
      text.titleMedium!.copyWith(fontSize: size, height: 1.35);

  static TextStyle cardStyle(TextTheme text, double size) =>
      text.bodyLarge!.copyWith(fontSize: size, height: 1.35);

  static TextStyle reasonStyle(TextTheme text) =>
      text.bodyMedium!.copyWith(height: 1.4);
  static TextStyle ruleStyle(TextTheme text) =>
      text.labelLarge!.copyWith(height: 1.4);

  /// How wide [text] is in one line.
  static double widthOf(
    String text,
    TextStyle? style, {
    required TextScaler scaler,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// How tall [text] is, [width] wide at most.
  static double heightOf(
    String text,
    TextStyle? style, {
    required TextScaler scaler,
    required double width,
  }) {
    if (text.isEmpty) return 0;
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }
}

/// Whether [show] draws something under its words: a line, a bracket, a tag.
bool hangsUnder(RuleShow? show) => switch (show?.sign) {
  null || RuleSign.light || RuleSign.article => false,
  _ => true,
};

/// When things happen on an exercise's page. What means the same on two pages has one
/// time, and it is here; what only one of them does has a name there (2026-12-29: all
/// of them are listed in `docs/design/grammar-exercises/plan.md`).
abstract final class ExerciseTiming {
  /// Whatever the answer, at most this long after the learner's last tap the finished
  /// sentence stands there and its rule begins to show itself
  /// (`time_to_sentence_test.dart`).
  static const most = Duration(milliseconds: 1600);

  /// Something on its way to its place: the app's one spring from rest
  /// (`AppMotion.settle`), nine tenths there after half of it.
  static const way = Duration(milliseconds: 610);

  /// An answer is taken in this long before it shows right or wrong.
  static const takeIn = Duration(milliseconds: 360);

  /// The rule begins to show itself this long after that: once the word that
  /// is right stands.
  static const rule = Duration(milliseconds: 280);
  static const ruleAfterWrong = Duration(milliseconds: 480);

  /// Something wrong stands this long before it becomes right: long enough to see
  /// that it is, and among its forms which one it was. (Until 2026-12-28 it was
  /// 900 ms, to read why; but that stays there, to be read in peace.) And where its
  /// forms aren't shown, or the page carries it to its place in full sight, from a
  /// wrong place in the sentence or from another column's door.
  static const seesWhy = Duration(milliseconds: 520);
  static const seesWrong = Duration(milliseconds: 260);

  /// With less motion nobody sees an answer on its way, nor what was wrong with it as
  /// it changes: on every page it stands so long with its verdict, and then what is
  /// right is there. (Until 2026-12-29 a wrong choice was gone after 156 ms.)
  static const standsWrong = Duration(milliseconds: 700);

  /// Something wrong is put right after that; else after [seen].
  static Duration beforeMending(BuildContext context, Duration seen) =>
      context.reduceMotion ? standsWrong : seen;

  /// Then its words change places, or their letters turn, step by step as on a
  /// rule's stage ([StageTiming.change]), only a little faster.
  static const mends = Duration(milliseconds: 1000);

  /// A sorted word turns into its finished form: its article comes, or its ending.
  /// (In a table it took 900 ms until 2026-12-29, and the last one, picked wrongly,
  /// could be read after 1.9 s.)
  static const turns = Duration(milliseconds: 520);

  /// The reason comes in this long after what is over it: by then the sheet is on
  /// its way down.
  static const why = Duration(milliseconds: 120);

  /// Where there is no room for the sentence and its rule at once, the page goes on
  /// to the rule this long after that showed itself: the sentence's sign is drawn by
  /// then, and seen.
  static const seesSign = Duration(milliseconds: 1100);

  /// Words that come in where nothing else is by then.
  static const words = AppMotion.enter;

  /// What can be done on a page shows itself this long after the page came, once
  /// the task has been read; and each of its steps stands so long.
  static const showsAfter = Duration(milliseconds: 1200);
  static const showsFor = Duration(milliseconds: 700);

  /// Of several tiles that do so, each sets off this long after the one before it.
  static const showsNext = Duration(milliseconds: 70);

  /// What isn't needed any more goes at once: the answers that weren't picked, all of
  /// them where there is nothing left to answer, and what is left of a page that is
  /// done.
  static const leaves = Duration(milliseconds: 150);

  /// What came flying becomes a part of what it lies on: a row of its column, the
  /// ending of its word.
  static const joins = Duration(milliseconds: 240);

  /// On in a round, from the tap or the swipe until the next exercise stands: the
  /// finished paper folds into its dot, and right behind it the next one comes up.
  static const turn = Duration(milliseconds: 600);

  /// The new page takes a touch this long after the tap, in any case: the second
  /// tap of a double tap on the way on is no answer.
  static const touch = Duration(milliseconds: 350);
}
