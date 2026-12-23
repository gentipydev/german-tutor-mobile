import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../speech_bubble.dart';
import 'laid_text.dart';
import 'stage_layout.dart';
import 'stage_pose.dart';

/// The stage's colours, from the theme: the words' ink, the marks and lines
/// in the accent, the articles' soft fills, and the paper a word flies on.
@immutable
class StageColors {
  const StageColors({
    required this.ink,
    required this.mark,
    required this.onMark,
    required this.line,
    required this.articles,
    required this.paper,
    required this.shadows,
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
      paper: SpeechBubble.fillFor(scheme),
      shadows: _lifted(dark: scheme.brightness == Brightness.dark),
    );
  }

  final Color ink, mark, onMark, line, paper;

  /// Under a word in the air: the paper's own kind, deeper.
  final List<BoxShadow> shadows;

  static List<BoxShadow> _lifted({required bool dark}) => [
    BoxShadow(
      color: Colors.black.withValues(alpha: dark ? 0.5 : 0.14),
      blurRadius: 22,
      offset: const Offset(0, 9),
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: dark ? 0.3 : 0.07),
      blurRadius: 5,
      offset: const Offset(0, 2),
    ),
  ];

  /// Each article's fill and ink.
  final Map<String, (Color, Color)> articles;

  /// The same with the words in [ink].
  StageColors withInk(Color ink) => StageColors(
    ink: ink,
    mark: mark,
    onMark: onMark,
    line: line,
    articles: articles,
    paper: paper,
    shadows: shadows,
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
      other.paper == paper &&
      other.articles['der'] == articles['der'];

  @override
  int get hashCode =>
      Object.hash(ink, mark, onMark, line, paper, articles['der']);
}

/// Draws a [StagePose]: marks behind, lines under, letters on top, a tag
/// under its word; and over them all the words in the air, each on its tile.
/// Everything is in the pose; nothing is decided here.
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
    // (On the paper, not on the words: they stay as clear as they are.)
    for (final flight in pose.flying) {
      _shadow(canvas, flight.tile, flight.solid);
    }
    for (final mark in pose.marks) {
      _mark(canvas, mark);
    }
    for (final line in pose.lines) {
      paintLine(canvas, line, colors.line);
    }
    if (words) {
      for (final run in pose.letters) {
        _letters(canvas, run);
      }
    }
    for (final t in pose.tags) {
      final text = LaidText.shared.of(
        t.text,
        tag.copyWith(
          color: colors.line.withValues(alpha: LaidText.step(t.opacity)),
        ),
        measure.scaler,
      );
      text.paint(canvas, t.at - Offset(text.width / 2, 0));
    }
    for (final flight in pose.flying) {
      _tile(canvas, flight.tile, flight.solid);
      // (Letters roll on the tile, never past it.)
      canvas
        ..save()
        ..clipRect(flight.tile);
      for (final mark in flight.marks) {
        _mark(canvas, mark);
      }
      for (final run in flight.letters) {
        _letters(canvas, run);
      }
      canvas.restore();
    }
  }

  void _mark(Canvas canvas, PosedMark m) {
    if (m.strength <= 0) return;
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

  void _letters(Canvas canvas, PosedLetters run) {
    if (run.opacity <= 0) return;
    final ink = Color.lerp(
      colors.ink,
      colors.inkOf(run.article),
      LaidText.step(run.lit),
    )!;
    LaidText.shared
        .of(
          run.text,
          measure.style.copyWith(
            color: ink.withValues(alpha: ink.a * LaidText.step(run.opacity)),
          ),
          measure.scaler,
        )
        .paint(canvas, run.at);
  }

  static RRect _boxOf(Rect tile) =>
      RRect.fromRectAndRadius(tile, const Radius.circular(9));

  void _shadow(Canvas canvas, Rect tile, double solid) {
    for (final s in colors.shadows) {
      canvas.drawRRect(
        _boxOf(tile).shift(s.offset),
        s.toPaint()..color = s.color.withValues(alpha: s.color.a * solid),
      );
    }
  }

  /// The small piece of paper a word flies on.
  void _tile(Canvas canvas, Rect tile, double solid) {
    final box = _boxOf(tile);
    canvas
      ..drawRRect(
        box,
        Paint()..color = colors.paper.withValues(alpha: colors.paper.a * solid),
      )
      ..drawRRect(
        box.deflate(Hairline.state / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = Hairline.state
          ..color = colors.line.withValues(alpha: 0.45 * solid),
      );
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

  @override
  bool shouldRepaint(StagePainter old) =>
      !identical(old.pose, pose) || old.colors != colors || old.words != words;
}
