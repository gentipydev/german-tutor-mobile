import '../stage/stage_timing.dart';

/// A part of a press, as shares of its time.
typedef Span = (double, double);

extension SpanTime on Span {
  /// How far it is through at [p], soft at both ends.
  double at(double p) => StageTiming.smooth((p - $1) / ($2 - $1));

  double get length => $2 - $1;

  /// The part of it from [from] to [to], as shares of its own time.
  Span within(double from, double to) => ($1 + from * length, $1 + to * length);
}

/// When what happens as a key is pressed (2026-12-23): the cause first, then
/// the line, then what follows from it. While something moves there is
/// nothing to read; what there is to read stands at the end.
class PressTiming {
  const PressTiming({
    required this.out,
    required this.dim,
    required this.slide,
    required this.fly,
    required this.come,
    required this.line,
    required this.act,
    required this.tag,
    required this.back,
  });

  /// What was, leaves; words that have no part in it step back.
  final Span out, dim;

  /// The others make room; the word flies in from its key.
  final Span slide, fly;

  /// Words that are new to the sentence, but not what this is about.
  final Span come;

  /// The line runs from the word that decides; what follows from it comes in;
  /// a word is named under it.
  final Span line, act, tag;

  /// The rest comes back, and the reason stands under the sentence.
  final Span back;

  /// A word flies in from the key.
  static const flies = PressTiming(
    out: (0, 0.10),
    dim: (0, 0.07),
    slide: (0.05, 0.27),
    fly: (0.02, 0.32),
    come: (0.24, 0.36),
    line: (0.34, 0.50),
    act: (0.46, 0.64),
    tag: (0.60, 0.70),
    back: (0.66, 0.80),
  );

  /// The key names a kind of sentence, or its word is there already: nothing
  /// flies.
  static const named = PressTiming(
    out: (0, 0.12),
    dim: (0, 0.07),
    slide: (0.06, 0.38),
    fly: (0.04, 0.44),
    come: (0.30, 0.44),
    line: (0.20, 0.42),
    act: (0.30, 0.62),
    tag: (0.60, 0.72),
    back: (0.68, 0.82),
  );

  /// The word from the key lands.
  double get land => fly.$2;

  /// The first time a state is shown it takes longer than later on; where
  /// nothing flies, four fifths of it.
  static const first = Duration(milliseconds: 2300);
  static const again = Duration(milliseconds: 1500);

  static Duration of({required bool seen, required bool flies}) =>
      (seen ? again : first) * (flies ? 1 : 0.8);

  /// The new form, down into its key.
  static const form = Duration(milliseconds: 560);

  /// As the page opens: the sentence stands, its form goes into its key; a
  /// while later the next key presses itself. Then it waits, and shows the
  /// next key once more if nothing is touched.
  static const start = Duration(milliseconds: 160);
  static const reads = Duration(milliseconds: 500);
  static const demo = Duration(milliseconds: 1200);
  static const dips = Duration(milliseconds: 260);
  static const hint = Duration(milliseconds: 2600);
  static const ring = Duration(milliseconds: 620);
}
