import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../theme/theme_context.dart';
import 'stage_layout.dart';
import 'stage_pose.dart';

/// The stage's colours, from the theme: the words' ink, the marks and lines
/// in the accent, the articles' soft fills.
@immutable
class StageColors {
  const StageColors({
    required this.ink,
    required this.mark,
    required this.onMark,
    required this.line,
    required this.articles,
  });

  factory StageColors.of(BuildContext context) {
    final scheme = context.colors, tutor = context.tutorColors;
    return StageColors(
      ink: scheme.onSurface,
      mark: scheme.primaryContainer,
      onMark: scheme.onPrimaryContainer,
      line: scheme.primary,
      articles: {
        for (final a in const ['der', 'die', 'das'])
          a: (tutor.ofArticle(a).fill, tutor.ofArticle(a).ink),
      },
    );
  }

  final Color ink, mark, onMark, line;

  /// Each article's fill and ink.
  final Map<String, (Color, Color)> articles;

  /// The same with the words in [ink].
  StageColors withInk(Color ink) => StageColors(
    ink: ink,
    mark: mark,
    onMark: onMark,
    line: line,
    articles: articles,
  );

  Color fillOf(String? article) => articles[article]?.$1 ?? mark;
  Color inkOf(String? article) => articles[article]?.$2 ?? onMark;

  @override
  bool operator ==(Object other) =>
      other is StageColors &&
      other.ink == ink &&
      other.mark == mark &&
      other.onMark == onMark &&
      other.line == line &&
      other.articles['der'] == articles['der'];

  @override
  int get hashCode => Object.hash(ink, mark, onMark, line, articles['der']);
}

/// Draws a [StagePose]: marks behind, lines under, letters on top, a tag
/// under its word. Everything is in the pose; nothing is decided here.
class StagePainter extends CustomPainter {
  StagePainter({
    required this.pose,
    required this.measure,
    required this.colors,
    required this.tag,
    this.words = true,
  });

  final StagePose pose;
  final StageMeasure measure;
  final StageColors colors;

  /// The style of a tag ("2", "Ende").
  final TextStyle tag;

  /// False: only the signs, over a sentence that is drawn by others.
  final bool words;

  /// A mark reaches this far past its letters on each side.
  static const reach = 2.0;
  static const stroke = 1.6;

  @override
  void paint(Canvas canvas, Size size) {
    for (final m in pose.marks) {
      if (m.strength <= 0) continue;
      final fill = Color.lerp(
        colors.fillOf(m.before ?? m.article),
        colors.fillOf(m.article),
        m.turn,
      )!;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            m.rect.left - reach,
            m.rect.top,
            m.rect.right + reach,
            m.rect.bottom,
          ),
          const Radius.circular(6),
        ),
        Paint()..color = fill.withValues(alpha: fill.a * m.strength),
      );
    }
    for (final line in pose.lines) {
      paintLine(canvas, line, colors.line);
    }
    if (words) {
      for (final run in pose.letters) {
        if (run.opacity <= 0) continue;
        final ink = Color.lerp(colors.ink, colors.inkOf(run.article), run.lit)!;
        _text(
          canvas,
          run.text,
          measure.style.copyWith(
            color: ink.withValues(alpha: ink.a * run.opacity),
          ),
          run.at,
        );
      }
    }
    for (final t in pose.tags) {
      _text(
        canvas,
        t.text,
        tag.copyWith(color: colors.line.withValues(alpha: t.opacity)),
        t.at,
        centred: true,
      );
    }
  }

  /// A line as far as it is drawn, a little light at its tip on the way.
  static void paintLine(Canvas canvas, PosedLine line, Color color) {
    if (line.opacity <= 0 || line.drawn <= 0) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color.withValues(alpha: 0.85 * line.opacity);
    if (line.drawn >= 1) {
      canvas.drawPath(line.path, paint);
      if (line.points) _point(canvas, line, paint.color, 1);
      return;
    }
    final metrics = line.path.computeMetrics().toList();
    final total = metrics.fold(0.0, (sum, m) => sum + m.length);
    var left = total * line.drawn;
    Offset? tip;
    for (final ui.PathMetric m in metrics) {
      if (left <= 0) break;
      final part = left < m.length ? left : m.length;
      canvas.drawPath(m.extractPath(0, part), paint);
      tip = m.getTangentForOffset(part)?.position;
      left -= m.length;
    }
    if (tip == null) return;
    if (line.points && line.drawn > 0.9) {
      _point(canvas, line, paint.color, (line.drawn - 0.9) / 0.1);
    }
    // (Brightest half way: it comes up as it leaves, and is gone as it
    // arrives.)
    final glow = 4 * line.drawn * (1 - line.drawn);
    canvas.drawCircle(
      tip,
      5,
      Paint()
        ..color = color.withValues(alpha: 0.5 * glow * line.opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
  }

  /// The small point a link ends in.
  static void _point(Canvas canvas, PosedLine line, Color color, double size) {
    final last = line.path.computeMetrics().last;
    final end = last.getTangentForOffset(last.length)?.position;
    if (end != null) {
      canvas.drawCircle(end, 2.6 * size, Paint()..color = color);
    }
  }

  void _text(
    Canvas canvas,
    String text,
    TextStyle style,
    Offset at, {
    bool centred = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: measure.scaler,
      maxLines: 1,
    )..layout();
    painter.paint(canvas, centred ? at - Offset(painter.width / 2, 0) : at);
    painter.dispose();
  }

  @override
  bool shouldRepaint(StagePainter old) =>
      !identical(old.pose, pose) || old.colors != colors || old.words != words;
}
