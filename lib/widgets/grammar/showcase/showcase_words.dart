import 'package:flutter/widgets.dart';

import '../stage/stage_layout.dart' show StageMeasure;
import '../stage/stage_pose.dart' show PosedLetters, PosedMark;

/// A word of a showcase's sentence as it stands at rest: its box, from the
/// sentence's top left corner, its letters and the soft marks behind them.
typedef ShowcaseWord = ({
  Rect box,
  List<PosedLetters> letters,
  List<PosedMark> marks,
});

/// Words of a showcase's sentence, for whoever brings them there
/// ([ShowcaseController.wordsAt]).
@immutable
class ShowcaseWords {
  const ShowcaseWords({
    required this.at,
    required this.measure,
    required this.words,
  });

  /// The sentence's top left corner on the screen.
  final Offset at;

  /// The sentence's own style, laid out.
  final StageMeasure measure;

  /// By their places in the sentence.
  final Map<int, ShowcaseWord> words;

  /// How big the sentence's letters are on the screen.
  double get size => measure.scaler.scale(measure.style.fontSize!);

  /// Whether something drawn at [at] belongs to the word in [box].
  static bool holds(Rect box, Offset at) =>
      at.dx >= box.left - 0.5 &&
      at.dx < box.right &&
      (at.dy - box.top).abs() < box.height / 2;
}
