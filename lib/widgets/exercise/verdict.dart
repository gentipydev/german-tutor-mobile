import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../review/review_scheduler.dart' show Recall;
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../theme/tutor_colors.dart';
import '../placement/answer_card.dart' show CardLook;
import '../speech_bubble.dart';
import '../spoken_language.dart';
import 'exercise_metrics.dart';

/// How an exercise went, as its page says it (2026-12-28): the same few words
/// and the same two signs on every one of them.
///
/// What was right has a check on a full round. What wasn't comes back, and that
/// is its sign: an open loop with an arrow. So the two differ in their shape and
/// in a word, and the colour only helps: sage, or the theme's amber for what was
/// put right. None of them is a reproach: "Noch nicht" says that it will be.
enum Verdict {
  right('Richtig', 'Right'),

  /// As good as right: a slip first, or a place where people say it, too.
  nearly('Fast', 'Nearly'),

  /// Not right at the first try, or "Weiß nicht".
  missed('Noch nicht', 'Not yet'),

  /// Of several words to sort or endings to choose, some. (Not "Noch nicht alle":
  /// over a table that is full it reads as if there were more to do.)
  some('Noch nicht ganz', 'Not quite');

  const Verdict(this.de, this.en);

  final String de, en;

  static Verdict of(Recall recall) => switch (recall) {
    Recall.knew => right,
    Recall.nearly => nearly,
    Recall.notYet => missed,
  };

  /// How several answers went, each of them right or not. (With none right it isn't
  /// "not quite".)
  static Verdict ofAll(Iterable<bool> rights) => !rights.contains(false)
      ? right
      : rights.contains(true)
      ? some
      : missed;

  /// Nothing of it comes back.
  bool get knew => this == right;

  /// How one of several words went, for a screen reader, before it hears the next
  /// one; and after a miss what is right there: [its]. (Its row shows it.)
  static String before({required bool right, required String its}) =>
      right ? '${Verdict.right.de}. ' : '${Verdict.missed.de}: $its. ';

  /// Its sign and its words on the paper.
  Color ink(TutorColors tutor) => knew ? tutor.success : tutor.correction;
}

/// A sheet's fill and edge, which say how it went, too.
typedef SheetLook = ({Color fill, Color edge});

/// The look of the sheet: sage and with an edge for what was right; else it stays
/// the paper it was. (Amber all over looked like dirt on the cream page, and a
/// miss is no louder than a success.)
SheetLook sheetLook(
  Verdict? verdict, {
  required ColorScheme scheme,
  required TutorColors tutor,
}) {
  final paper = SpeechBubble.fillFor(scheme);
  return verdict == Verdict.right
      ? (
          fill: Color.alphaBlend(tutor.success.withValues(alpha: 0.10), paper),
          edge: tutor.success.withValues(alpha: 0.8),
        )
      : (fill: paper, edge: tutor.success.withValues(alpha: 0));
}

/// The verdict on the paper, under the sentence: its sign and its word, and the
/// English for A0 and A1 behind it. It is the first line of what is said there.
///
/// [centred]: nothing else stands on the paper any more (all the words are
/// sorted, and stand in their columns), so it is in its middle; and [large], its
/// sign over its word, where the paper has the room.
class VerdictLine extends StatelessWidget {
  const VerdictLine(
    this.verdict, {
    super.key,
    required this.help,
    this.centred = false,
    this.large = false,
  });

  final Verdict verdict;
  final bool help, centred, large;

  /// How big its sign is, and how far from its word.
  static const _sign = 20.0, _largeSign = 40.0, _gap = Space.sm;

  static TextStyle _style(TextTheme text, {bool large = false}) =>
      large ? text.titleLarge! : ExerciseMetrics.ruleStyle(text);

  static double _wide(String s, TextStyle? style, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final wide = painter.width;
    painter.dispose();
    return wide;
  }

  static double _tall(TextStyle? style, TextScaler scaler) =>
      ExerciseMetrics.heightOf(
        'Ag',
        style,
        scaler: scaler,
        width: double.infinity,
      );

  /// How tall the line with the German is, and the sign before it.
  static double _lineOf(
    TextTheme text,
    TextScaler scaler, {
    bool large = false,
  }) => math.max(
    large ? 0 : scaler.scale(_sign),
    _tall(_style(text, large: large), scaler),
  );

  /// How tall it is at the least: one line.
  static double leastOf(TextTheme text, TextScaler scaler) =>
      _lineOf(text, scaler);

  /// Whether the English has room behind the German.
  static bool _beside(
    Verdict verdict,
    TextTheme text,
    TextScaler scaler,
    double width,
  ) =>
      scaler.scale(_sign) +
          2 * _gap +
          _wide(verdict.de, _style(text), scaler) +
          _wide(verdict.en, text.bodySmall, scaler) <=
      width;

  /// The room it takes, [width] wide, whichever of [verdicts] it will be. ("Noch
  /// nicht" is the longest of those most pages have.)
  static double heightOf({
    required bool help,
    required TextTheme text,
    required TextScaler scaler,
    required double width,
    Iterable<Verdict> verdicts = const [Verdict.missed],
    bool large = false,
  }) {
    if (verdicts.isEmpty) return 0;
    final hint = help ? _tall(text.bodySmall, scaler) : 0.0;
    final line = _lineOf(text, scaler, large: large);
    if (large) return _largeSign + _gap + line + hint;
    return verdicts.any((v) => !_beside(v, text, scaler, width))
        ? line + hint
        : line;
  }

  @override
  Widget build(BuildContext context) => large
      ? _line(context, beside: false)
      : LayoutBuilder(
          builder: (context, constraints) => _line(
            context,
            beside:
                help &&
                _beside(
                  verdict,
                  context.text,
                  MediaQuery.textScalerOf(context),
                  constraints.maxWidth,
                ),
          ),
        );

  /// It, with its English [beside] the German or under it. (All of it is measured
  /// here: as it comes in, it only fades and draws its sign.)
  Widget _line(BuildContext context, {required bool beside}) {
    final tutor = context.tutorColors,
        scaler = MediaQuery.textScalerOf(context);
    final ink = verdict.ink(tutor);
    final paper = SpeechBubble.fillFor(context.colors);
    final tall = _lineOf(context.text, scaler, large: large);
    final wide = large ? _largeSign : scaler.scale(_sign);
    final word = Text(
      verdict.de,
      style: _style(
        context.text,
        large: large,
      ).copyWith(color: verdict.knew ? tutor.onSuccessContainer : ink),
    );
    final hint = !help
        ? null
        : Text(
            verdict.en,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          );
    return Semantics(
      container: true,
      liveRegion: true,
      attributedLabel: help
          ? german(verdict.de) + english(', ${verdict.en}')
          : german(verdict.de),
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: context.motion(AppMotion.enter),
        builder: (context, t, _) {
          // (The word is there before its sign is drawn to its end.)
          Widget comes(Widget child) => Opacity(
            opacity: Curves.easeOut.transform(math.min(1, t * 1.6)),
            child: child,
          );
          final sign = SizedBox.square(
            dimension: wide,
            child: CustomPaint(
              painter: VerdictSign(verdict, t: t, ink: ink, paper: paper),
            ),
          );
          // (With the largest text a small phone hasn't the width for "Noch nicht
          // ganz" in one line.)
          Widget line(Widget child) => SizedBox(
            height: tall,
            child: FittedBox(fit: BoxFit.scaleDown, child: child),
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: large || centred
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              if (large) ...[
                sign,
                const SizedBox(height: _gap),
                line(comes(word)),
              ] else
                line(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      sign,
                      const SizedBox(width: _gap),
                      comes(word),
                      if (hint != null && beside) ...[
                        const SizedBox(width: _gap),
                        comes(hint),
                      ],
                    ],
                  ),
                ),
              if (hint != null && !beside) comes(hint),
            ],
          );
        },
      ),
    );
  }
}

/// The two signs, as they draw themselves ([t], 0–1): a check on a full round,
/// or an open loop that comes back with an arrow.
class VerdictSign extends CustomPainter {
  const VerdictSign(
    this.verdict, {
    required this.t,
    required this.ink,
    required this.paper,
  });

  final Verdict verdict;
  final double t;
  final Color ink, paper;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0) return;
    final s = size.shortestSide, centre = size.center(Offset.zero);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final way = AppMotion.settle.transform(t);
    if (verdict.knew) {
      canvas.drawCircle(
        centre,
        s / 2 * (0.6 + 0.4 * way),
        Paint()..color = ink.withValues(alpha: math.min(1, t * 3)),
      );
      final path = Path()
        ..moveTo(s * 0.28, s * 0.52)
        ..lineTo(s * 0.44, s * 0.67)
        ..lineTo(s * 0.72, s * 0.35);
      final drawn = ((t - 0.15) / 0.6).clamp(0.0, 1.0);
      for (final part in path.computeMetrics()) {
        canvas.drawPath(
          part.extractPath(0, part.length * AppMotion.settle.transform(drawn)),
          line..color = paper,
        );
      }
      return;
    }
    // From the upper right all the way round, but for a gap; the arrow stands at
    // its end, where it comes back to.
    const from = -0.12 * math.pi, all = 1.62 * math.pi;
    final r = s * 0.38, sweep = all * way;
    line.color = ink;
    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: r),
      from,
      sweep,
      false,
      line,
    );
    final end = from + sweep;
    final tip = centre + Offset(math.cos(end), math.sin(end)) * r;
    final along = end + math.pi / 2, wing = s * 0.24 * math.min(1, t * 2);
    canvas.drawPath(
      Path()
        ..moveTo(
          tip.dx - wing * math.cos(along - 0.72),
          tip.dy - wing * math.sin(along - 0.72),
        )
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(
          tip.dx - wing * math.cos(along + 0.72),
          tip.dy - wing * math.sin(along + 0.72),
        ),
      line,
    );
  }

  @override
  bool shouldRepaint(VerdictSign old) =>
      old.t != t ||
      old.verdict != verdict ||
      old.ink != ink ||
      old.paper != paper;
}

/// Draws the edge of something round: a whole line; or a broken one, as far as
/// it is ([gaps], 0–1).
void paintEdge(
  Canvas canvas,
  RRect shape, {
  required Color color,
  required double width,
  double gaps = 0,
}) {
  if (color.a == 0 || width <= 0) return;
  if (gaps <= 0) {
    canvas.drawDRRect(shape, shape.deflate(width), Paint()..color = color);
    return;
  }
  const dash = 3.4, gap = 3.6;
  final dashes = Path();
  for (final part
      in (Path()..addRRect(shape.deflate(width / 2))).computeMetrics()) {
    final count = math.max(1, (part.length / (dash + gap)).round());
    final step = part.length / count;
    final long = step * (1 - gap / (dash + gap) * gaps);
    for (var i = 0; i < count; i++) {
      dashes.addPath(part.extractPath(i * step, i * step + long), Offset.zero);
    }
  }
  canvas.drawPath(
    dashes,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..color = color,
  );
}

/// The edge of a pill, a card or a row, which comes from one look to the next: a
/// whole line; or a broken one ([gaps]) around what stands there for the learner,
/// because they didn't have it.
class LookEdge extends OutlinedBorder {
  const LookEdge({required super.side, required this.radius, this.gaps = 0});

  /// Around something that looks like [look], in its colour.
  LookEdge.of(CardLook look, Color color, {required double radius})
    : this(
        side: BorderSide(color: color, width: widthOf(look)),
        radius: radius,
        gaps: broken(look) ? 1 : 0,
      );

  final double radius, gaps;

  /// Whether the edge of [look] is a broken line, and how wide it is. (A broken
  /// one is seen as that only where it is a little wider.)
  static bool broken(CardLook look) => look == CardLook.reveal;
  static double widthOf(CardLook look) =>
      broken(look) ? _brokenWidth : Hairline.state;
  static const _brokenWidth = 1.25;

  RRect _shape(Rect rect) => RRect.fromRectAndRadius(
    rect,
    Radius.circular(math.min(radius, rect.shortestSide / 2)),
  );

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_shape(rect));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_shape(rect).deflate(side.width));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) =>
      paintEdge(
        canvas,
        _shape(rect),
        color: side.color,
        width: side.width,
        gaps: gaps,
      );

  @override
  LookEdge copyWith({BorderSide? side}) =>
      LookEdge(side: side ?? this.side, radius: radius, gaps: gaps);

  @override
  LookEdge scale(double t) =>
      LookEdge(side: side.scale(t), radius: radius * t, gaps: gaps);

  static LookEdge _between(LookEdge a, LookEdge b, double t) => LookEdge(
    side: BorderSide.lerp(a.side, b.side, t),
    radius: lerpDouble(a.radius, b.radius, t)!,
    gaps: lerpDouble(a.gaps, b.gaps, t)!,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) =>
      a is LookEdge ? _between(a, this, t) : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) =>
      b is LookEdge ? _between(this, b, t) : super.lerpTo(b, t);

  @override
  bool operator ==(Object other) =>
      other is LookEdge &&
      other.side == side &&
      other.radius == radius &&
      other.gaps == gaps;

  @override
  int get hashCode => Object.hash(side, radius, gaps);
}
