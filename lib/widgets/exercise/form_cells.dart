import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../grammar/word_change.dart' show LetterRange;
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../grammar/stage/stage_layout.dart' show StageMeasure;
import '../speech_bubble.dart';

/// One form in a row of them (2026-12-23), and over it what it is: under a
/// wrong answer (`FormStrip`), and on the board of the cases (`CaseBoard`).
/// The drawing of a row is here once.
///
/// It has no line around it: the only line is the marker's ([FormMarker]).
class FormCellView extends StatelessWidget {
  const FormCellView({
    super.key,
    required this.form,
    required this.style,
    this.label = '',
    this.labelStyle,
    this.article,
    this.soft = 1,
    this.changed,
  });

  final String form, label;

  /// Of the form, and of what stands over it; no [labelStyle]: nothing does.
  final TextStyle style;
  final TextStyle? labelStyle;

  /// der, die or das: it has that article's colour, [soft] of it.
  final String? article;
  final double soft;

  /// The letters with a line under them: what is different here.
  final LetterRange? changed;

  static const radius = 14.0;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors, paper = SpeechBubble.fillFor(scheme);
    final its = switch (article) {
      final article? => context.tutorColors.ofArticle(article),
      null => null,
    };
    // (On a soft tint the words have the page's own ink.)
    final own = soft >= 1 ? its?.ink : null;
    final word = Text(
      form,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
      style: style.copyWith(color: own ?? scheme.onSurface),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: switch (its) {
          final its? when soft >= 1 => its.fill,
          final its? => Color.alphaBlend(
            its.fill.withValues(alpha: its.fill.a * soft),
            paper,
          ),
          null => paper.withValues(alpha: 0.65),
        },
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (labelStyle case final style?)
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: style.copyWith(color: own ?? scheme.onSurfaceVariant),
            ),
          switch (changed) {
            final letters? => CustomPaint(
              foregroundPainter: _UnderLetters(
                form,
                letters,
                measure: StageMeasure(
                  style: style,
                  scaler: MediaQuery.textScalerOf(context),
                ),
                color: scheme.primary,
              ),
              child: word,
            ),
            null => word,
          },
        ],
      ),
    );
  }
}

/// A line under some letters of a word.
class _UnderLetters extends CustomPainter {
  const _UnderLetters(
    this.word,
    this.letters, {
    required this.measure,
    required this.color,
  });

  final String word;
  final LetterRange letters;
  final StageMeasure measure;
  final Color color;

  static const _thick = 2.0;

  @override
  void paint(Canvas canvas, Size size) {
    final top = measure.baseline + measure.scaler.scale(3);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          measure.placeOf(word, letters.from),
          top,
          measure.placeOf(word, letters.to),
          top + _thick,
        ),
        const Radius.circular(_thick / 2),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_UnderLetters old) =>
      old.word != word || old.letters != letters || old.color != color;
}

/// The marker over a form, on its way from one or two others to the one:
/// two of them flow into one.
class FormMarker extends CustomPainter {
  FormMarker({
    required this.from,
    required this.to,
    required this.way,
    required this.come,
    required this.color,
    required this.fills,
  }) : super(repaint: Listenable.merge([way, come]));

  final List<Rect> from;
  final Rect to;

  /// How far it is, eased here; and how far it has come in.
  final Animation<double> way, come;
  final Color color;

  /// It tints what it lies on; else it is a ring a little apart from it.
  final bool fills;

  static const _apart = 2.5;

  /// Where it is now, seen as one (of several: the first).
  Rect get now =>
      Rect.lerp(from.first, to, AppMotion.settle.transform(way.value))!;

  @override
  void paint(Canvas canvas, Size size) {
    final shown = const Interval(
      0.3,
      1,
      curve: Curves.easeOut,
    ).transform(come.value);
    if (shown <= 0) return;
    final p = AppMotion.settle.transform(way.value);
    final out = fills ? -Hairline.state / 2 : _apart;
    Path? all;
    for (final rect in from) {
      final box = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          lerpDouble(rect.left, to.left, p)!,
          lerpDouble(rect.top, to.top, p)!,
          lerpDouble(rect.width, to.width, p)!,
          lerpDouble(rect.height, to.height, p)!,
        ).inflate(out),
        Radius.circular(FormCellView.radius + (fills ? 0 : _apart)),
      );
      final own = Path()..addRRect(box);
      all = all == null ? own : Path.combine(PathOperation.union, all, own);
    }
    if (fills) {
      canvas.drawPath(
        all!,
        Paint()..color = color.withValues(alpha: 0.10 * shown),
      );
    }
    canvas.drawPath(
      all!,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = Hairline.state
        ..color = color.withValues(alpha: shown),
    );
  }

  @override
  bool shouldRepaint(FormMarker old) =>
      old.to != to ||
      old.color != color ||
      old.fills != fills ||
      old.from.length != from.length ||
      old.from.first != from.first;
}
