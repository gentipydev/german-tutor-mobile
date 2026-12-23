import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../grammar/scene.dart';
import '../../theme/theme_context.dart';
import '../grammar/stage/laid_text.dart';
import '../grammar/stage/stage_change.dart';
import '../grammar/stage/stage_layout.dart';
import '../grammar/stage/stage_painter.dart';
import '../spoken_language.dart';
import 'exercise_metrics.dart';

/// A whole sentence set on an exercise's paper, or on a card to pick: as large
/// as it can be at two lines, with room under them for what its rule draws
/// there.
@immutable
class SetSentence {
  const SetSentence._(
    this.text,
    this.size,
    this.measure,
    this._layout,
    this.under,
  );

  factory SetSentence._at(
    String text,
    double size, {
    required RuleShow? show,
    required bool hangs,
    required TextStyle Function(double size) style,
    required TextScaler scaler,
    required double width,
  }) {
    final measure = StageMeasure(style: style(size), scaler: scaler);
    return SetSentence._(
      text,
      size,
      measure,
      StageLayout.of(
        [SceneFrame.of(text, show: show)],
        measure: measure,
        maxWidth: width,
        below: hangs ? _hangs : _plain,
      ),
      (hangs ? _hangs : _plain) * scaler.scale(1),
    );
  }

  /// [texts], all as large as each other: the largest of [sizes] at which none
  /// needs more than [lines] lines, or none more than [most] in all. [show]:
  /// what the rule draws in the first of them; there is room for it in all, so
  /// none gives itself away.
  static List<SetSentence> all(
    List<String> texts, {
    required TextStyle Function(double size) style,
    required TextScaler scaler,
    required double width,
    RuleShow? show,
    bool? hangs,
    List<double> sizes = ExerciseMetrics.sentence,
    int lines = ExerciseMetrics.lines,
    double Function(List<SetSentence> set)? tall,
    double most = double.infinity,
  }) {
    late List<SetSentence> set;
    // (Only a word that is wider than the paper, with large text on a small
    // phone, makes a sentence smaller than the least.)
    for (final size in [...sizes, 18.0, 16.0, 14.0, 12.0]) {
      if (size > sizes.first) continue;
      set = [
        for (final (i, text) in texts.indexed)
          SetSentence._at(
            text,
            size,
            show: i == 0 ? show : null,
            hangs: hangs ?? hangsUnder(show),
            style: style,
            scaler: scaler,
            width: width,
          ),
      ];
      if (set.any((s) => s._layout.size.width > width + 0.5)) continue;
      if (size <= sizes.last) break;
      if (tall != null
          ? tall(set) <= most
          : set.every((s) => s.lines <= lines)) {
        break;
      }
    }
    return set;
  }

  static SetSentence one(
    String text, {
    required TextStyle Function(double size) style,
    required TextScaler scaler,
    required double width,
    RuleShow? show,
    List<double> sizes = ExerciseMetrics.sentence,
  }) => all(
    [text],
    style: style,
    scaler: scaler,
    width: width,
    show: show,
    sizes: sizes,
  ).single;

  /// Under each line: for a line, a bracket or a tag; only a breath.
  static const _hangs = 18.0, _plain = 5.0;

  final String text;
  final double size;
  final StageMeasure measure;
  final StageLayout _layout;

  /// Between its lines.
  final double under;

  PlacedFrame get frame => _layout.frames.single;
  int get lines => frame.words.last.line + 1;
  double get width => _layout.size.width;

  /// With the room under its last line, where something may hang.
  double get height => _layout.size.height;

  /// The sentence alone, on a card.
  double get letters => frame.words.last.rect.bottom;

  /// Its rule showing itself in it.
  StageChange get stands => StageChange(null, frame, measure);
}

/// A [SetSentence], its rule showing itself as [sign] runs 0 → 1.
class SentenceWords extends StatelessWidget {
  const SentenceWords(this.sentence, {super.key, required this.sign, this.ink});

  final SetSentence sentence;
  final Animation<double> sign;

  /// Null: the page's.
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final stands = sentence.stands;
    final colors = StageColors.of(context);
    final tag = context.text.labelMedium!.copyWith(height: 1.2);
    return Semantics(
      attributedLabel: german(sentence.text),
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: sign,
        builder: (context, _) => CustomPaint(
          size: Size(sentence.width, sentence.height),
          painter: StagePainter(
            pose: stands.poseAt(sign.value),
            measure: sentence.measure,
            colors: ink == null ? colors : colors.withInk(ink!),
            tag: tag,
          ),
        ),
      ),
    );
  }
}

/// The words of a sentence on their way from a card ([from]) onto the paper
/// ([to]), as [p] goes from 0 to 1: the whole sentence grows as it goes. A word
/// that changes its line doesn't run through the others: it leaves, and comes
/// in on its new one.
class GrowingWords extends CustomPainter {
  GrowingWords({
    required this.from,
    required this.to,
    required this.p,
    required this.fromAt,
    required this.toAt,
    required this.ink,
  });

  final SetSentence from, to;
  final double p;

  /// Where each stands in the box drawn on.
  final Offset fromAt, toAt;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final least = from.size / to.size, scale = least + (1 - least) * p;
    final origin = Offset.lerp(fromAt, toAt, p)!;
    void word(PlacedWord w, SetSentence of, double strength) {
      if (strength <= 0) return;
      final style = of.measure.style.copyWith(
        color: ink.withValues(alpha: ink.a * LaidText.step(strength)),
      );
      // (Both sentences are drawn at the size they have by now.)
      final k = scale * to.size / of.size;
      canvas
        ..save()
        ..translate(origin.dx + w.rect.left * k, origin.dy)
        ..scale(k)
        ..translate(0, w.rect.top);
      LaidText.shared
          .of(w.text, style, of.measure.scaler)
          .paint(canvas, Offset.zero);
      canvas.restore();
    }

    for (final (i, b) in to.frame.words.indexed) {
      final a = from.frame.words[i];
      if (a.line == b.line) {
        // (From where it is on the card: its place there and here differ by
        // more than the size only after a word that has left the line.)
        final left =
            (a.rect.left / from.size) * (1 - p) * to.size + b.rect.left * p;
        final top =
            (a.rect.top / from.size) * (1 - p) * to.size + b.rect.top * p;
        word(
          PlacedWord(b.word, Offset(left, top) & b.rect.size, b.line),
          to,
          1,
        );
      } else {
        word(a, from, 1 - 2.5 * p);
        word(b, to, math.max(0, 2 * p - 1));
      }
    }
  }

  @override
  bool shouldRepaint(GrowingWords old) =>
      old.p != p ||
      !identical(old.from, from) ||
      !identical(old.to, to) ||
      old.ink != ink;
}
