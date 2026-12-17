import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../answer_chip.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';
import 'topic_drawing.dart';

/// A topic on the topics page: the soft glass of the answer cards with a
/// hairline edge, its drawing (drawn as far as [drawn]), its title and what
/// it's about, its level and minutes.
///
/// A finished topic (2026-12-17: a unit done, or a preparation with every
/// step done) shows a small check in its corner, in thin strokes, in the
/// success colour: no score, no numbers. The first time the page shows it,
/// the check draws itself with a faint ring of light ([check]); after that
/// it is simply there.
class TopicCard extends StatefulWidget {
  const TopicCard({
    super.key,
    required this.topic,
    required this.help,
    required this.onTap,
    this.drawn = kAlwaysCompleteAnimation,
    this.check = kAlwaysCompleteAnimation,
    this.drawingKey,
    this.showDrawing = true,
  });

  final Topic topic;
  final bool help;
  final VoidCallback onTap;
  final Animation<double> drawn;

  /// How far a finished topic's check is drawn (0: not yet there, 1: there).
  final Animation<double> check;

  /// Where its drawing is (the page carries it from there).
  final GlobalKey? drawingKey;

  /// Its drawing shows (not while it's being carried).
  final bool showDrawing;

  /// The drawing's box: the drawings' own shape, at most this tall.
  static const drawingAspect = 3 / 2;
  static const drawingHeight = 96.0;

  static const radius = 16.0;

  /// What a finished topic's check says to a screen reader.
  static const finishedLabel = 'Fertig';

  @override
  State<TopicCard> createState() => _TopicCardState();
}

class _TopicCardState extends State<TopicCard> {
  bool _down = false;

  void _press(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.topic;
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    final muted = context.colors.onSurfaceVariant;
    final label = [
      t.titleDe,
      t.blurbDe,
      '${t.level.code}, ${t.minutes} Minuten',
      if (t.finished) TopicCard.finishedLabel,
    ].join('. ');
    return Semantics(
      button: true,
      attributedLabel: german(label),
      excludeSemantics: true,
      onTap: widget.onTap,
      child: Listener(
        onPointerDown: (_) => _press(true),
        onPointerUp: (_) => _press(false),
        onPointerCancel: (_) => _press(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onTap();
          },
          child: AnimatedScale(
            scale: _down ? 0.98 : 1,
            duration: context.motion(AppMotion.quick),
            curve: Curves.easeOutCubic,
            child: Stack(
              children: [
                _card(context, t, glass, muted),
                if (t.finished)
                  Positioned(
                    top: Space.sm,
                    right: Space.sm,
                    child: TopicCheck(progress: widget.check),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(
    BuildContext context,
    Topic t,
    ({Color fill, Color edge, double edgeWidth, Color ink}) glass,
    Color muted,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: glass.fill,
        borderRadius: BorderRadius.circular(TopicCard.radius),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(TopicCard.radius),
        border: Border.all(color: glass.edge, width: glass.edgeWidth),
      ),
      padding: const EdgeInsets.fromLTRB(
        Space.md,
        Space.md,
        Space.md,
        Space.sm + 4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // In one wide column (large text) it stays the size
          // it is in two.
          ConstrainedBox(
            constraints: const BoxConstraints(
              maxHeight: TopicCard.drawingHeight,
            ),
            child: AspectRatio(
              aspectRatio: TopicCard.drawingAspect,
              child: KeyedSubtree(
                key: widget.drawingKey,
                child: Opacity(
                  opacity: widget.showDrawing ? 1 : 0,
                  child: TopicDrawingView(
                    drawing: t.drawing,
                    progress: widget.drawn,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.sm),
          Text(
            t.titleDe,
            style: context.text.titleMedium?.copyWith(
              color: context.colors.onSurface,
            ),
          ),
          if (widget.help && t.titleEn.isNotEmpty) HelpLine(t.titleEn),
          const SizedBox(height: 2),
          Text(
            t.blurbDe,
            style: context.text.bodySmall?.copyWith(color: muted),
          ),
          if (widget.help && t.blurbEn.isNotEmpty) HelpLine(t.blurbEn),
          const SizedBox(height: Space.sm),
          Text(
            '${t.level.code} · ${t.minutes} Min.',
            style: context.text.labelMedium?.copyWith(color: muted),
          ),
        ],
      ),
    );
  }
}

/// A finished topic's check: thin strokes in the success colour, drawn as
/// far as [progress] (the stroke first, a faint ring of light spreading from
/// it as it lands). At 1 it is simply there.
class TopicCheck extends StatelessWidget {
  const TopicCheck({super.key, required this.progress, this.size = 20});

  final Animation<double> progress;
  final double size;

  /// How long it takes to draw itself, the first time.
  static const draw = Duration(milliseconds: 900);

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _CheckPainter(
        progress: progress,
        color: context.tutorColors.success,
      ),
    ),
  );
}

class _CheckPainter extends CustomPainter {
  _CheckPainter({required this.progress, required this.color})
    : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  static const _line = 1.8;

  /// The stroke is drawn over the first part; the ring spreads from then.
  static const _strokeEnd = 0.55, _ringStart = 0.4;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value.clamp(0.0, 1.0);
    if (t <= 0) return;
    final s = size.shortestSide;
    final centre = size.center(Offset.zero);
    // A check within the box: down to the low point, up to the right.
    final path = Path()
      ..moveTo(s * 0.18, s * 0.54)
      ..lineTo(s * 0.42, s * 0.76)
      ..lineTo(s * 0.84, s * 0.26);
    final drawn = Curves.easeOutCubic.transform((t / _strokeEnd).clamp(0, 1));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _line
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * drawn), paint);
    }
    if (t >= 1 || t <= _ringStart) return;
    final r = (t - _ringStart) / (1 - _ringStart);
    canvas.drawCircle(
      centre,
      s * (0.45 + 0.75 * Curves.easeOutCubic.transform(r)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = color.withValues(alpha: 0.32 * (1 - r)),
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.progress != progress || old.color != color;
}
