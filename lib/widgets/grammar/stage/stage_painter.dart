import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../grammar/scene.dart' show LineEnd;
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
        for (final a in const ['der', 'die', 'das']) a: tutor.ofArticle(a),
      },
      paper: SpeechBubble.fillFor(scheme),
      shadows: lifted(scheme),
    );
  }

  final Color ink, mark, onMark, line, paper;

  /// Under a word in the air: the paper's own kind, deeper.
  final List<BoxShadow> shadows;

  /// Under whatever is lifted, in the air or in the hand: [strength] of it.
  static List<BoxShadow> lifted(ColorScheme scheme, [double strength = 1]) {
    final dark = scheme.brightness == Brightness.dark;
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: (dark ? 0.5 : 0.14) * strength),
        blurRadius: 22,
        offset: const Offset(0, 9),
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: (dark ? 0.3 : 0.07) * strength),
        blurRadius: 5,
        offset: const Offset(0, 2),
      ),
    ];
  }

  /// Each article's fill, its ink, and the tone its lines have.
  final Map<String, ({Color fill, Color ink, Color edge})> articles;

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

  Color fillOf(String? article) => articles[article]?.fill ?? mark;
  Color inkOf(String? article) => articles[article]?.ink ?? onMark;
  Color edgeOf(String? article) => articles[article]?.edge ?? line;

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

  /// How thick a line is.
  static const stroke = 1.6;

  @override
  void paint(Canvas canvas, Size size) {
    // (On the paper, not on the words: they stay as clear as they are.)
    for (final flight in pose.flying) {
      paintShadow(canvas, flight.tile, colors, strength: flight.solid);
    }
    for (final mark in pose.marks) {
      paintMark(canvas, mark, colors);
    }
    for (final line in pose.lines) {
      paintLine(canvas, line, colors.line);
    }
    if (words) {
      for (final run in pose.letters) {
        paintLetters(canvas, run, measure, colors);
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
      paintFlight(canvas, flight, measure, colors);
    }
  }

  /// Words in the air, on their tile.
  static void paintFlight(
    Canvas canvas,
    PosedFlight flight,
    StageMeasure measure,
    StageColors colors,
  ) {
    paintTile(canvas, flight.tile, colors, solid: flight.solid);
    // (Letters roll on the tile, never past it.)
    canvas
      ..save()
      ..clipRect(flight.tile);
    for (final mark in flight.marks) {
      paintMark(canvas, mark, colors);
    }
    for (final run in flight.letters) {
      paintLetters(canvas, run, measure, colors);
    }
    canvas.restore();
  }

  /// A soft mark, [reach] past its letters on each side.
  static void paintMark(
    Canvas canvas,
    PosedMark m,
    StageColors colors, {
    double reach = reach,
    double radius = 6,
  }) {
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
        Radius.circular(radius),
      ),
      Paint()..color = fill.withValues(alpha: fill.a * m.strength),
    );
  }

  static void paintLetters(
    Canvas canvas,
    PosedLetters run,
    StageMeasure measure,
    StageColors colors,
  ) {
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

  /// The corners of the tile a word flies on.
  static const tileRadius = 9.0;

  static void paintShadow(
    Canvas canvas,
    Rect tile,
    StageColors colors, {
    double strength = 1,
    double radius = tileRadius,
    List<BoxShadow>? shadows,
  }) {
    if (strength <= 0) return;
    for (final s in shadows ?? colors.shadows) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(tile, Radius.circular(radius)).shift(s.offset),
        s.toPaint()..color = s.color.withValues(alpha: s.color.a * strength),
      );
    }
  }

  /// The small piece of paper a word flies on, [solid] of it; its thin [edge]
  /// (how much of the accent it has).
  static void paintTile(
    Canvas canvas,
    Rect tile,
    StageColors colors, {
    double solid = 1,
    double radius = tileRadius,
    double edge = 0.45,
  }) {
    if (solid <= 0) return;
    final box = RRect.fromRectAndRadius(tile, Radius.circular(radius));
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
          ..color = colors.line.withValues(alpha: edge * solid),
      );
  }

  /// How much of the accent a line has.
  static const lineInk = 0.85;

  /// A line as far as it is drawn, a little light at its tip on the way.
  static void paintLine(
    Canvas canvas,
    PosedLine line,
    Color color, {
    double width = stroke,
    double point = 2.6,
  }) {
    if (line.opacity <= 0 || line.drawn <= 0) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color.withValues(alpha: lineInk * line.opacity);
    final metrics = line.path.computeMetrics().toList();
    if (line.drawn >= 1) {
      canvas.drawPath(line.path, paint);
      _end(canvas, line.end, metrics.last, paint, point, 1);
      return;
    }
    final total = metrics.fold(0.0, (sum, m) => sum + m.length);
    var left = total * line.drawn;
    Offset? tip;
    for (final ui.PathMetric m in line.back ? metrics.reversed : metrics) {
      if (left <= 0) break;
      final part = left < m.length ? left : m.length;
      final from = line.back ? m.length - part : 0.0;
      canvas.drawPath(m.extractPath(from, from + part), paint);
      tip = m.getTangentForOffset(line.back ? from : part)?.position;
      left -= m.length;
    }
    if (tip == null) return;
    // (What it ends in comes last, also where the line began there.)
    if (line.drawn > 0.9) {
      final size = (line.drawn - 0.9) / 0.1;
      _end(canvas, line.end, metrics.last, paint, point, size);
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

  /// What a line ends in: a small point ([radius]), an open arrow head along
  /// the way it comes, or nothing. [size]: how far it has come in.
  static void _end(
    Canvas canvas,
    LineEnd end,
    ui.PathMetric line,
    Paint paint,
    double radius,
    double size,
  ) {
    final at = line.getTangentForOffset(line.length)?.position;
    if (end == LineEnd.none || at == null) return;
    if (end == LineEnd.point) {
      canvas.drawCircle(at, radius * size, Paint()..color = paint.color);
      return;
    }
    // (Along its last stretch: at the very end a curve says little.)
    final before = line
        .getTangentForOffset(math.max(0, line.length - 3))!
        .position;
    final way = (at - before) / (at - before).distance * size;
    final side = Offset(-way.dy, way.dx);
    canvas.drawPath(
      Path()
        ..moveTo((at - way * 6.5 + side * 5).dx, (at - way * 6.5 + side * 5).dy)
        ..lineTo(at.dx, at.dy)
        ..lineTo(
          (at - way * 6.5 - side * 5).dx,
          (at - way * 6.5 - side * 5).dy,
        ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = paint.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = paint.color,
    );
  }

  @override
  bool shouldRepaint(StagePainter old) =>
      !identical(old.pose, pose) || old.colors != colors || old.words != words;
}
