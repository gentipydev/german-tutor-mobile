import 'dart:math' as math;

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
/// it's about, its level and minutes; once done, a small ring filled to the
/// learner's best and the score beside it.
class TopicCard extends StatefulWidget {
  const TopicCard({
    super.key,
    required this.topic,
    required this.help,
    required this.onTap,
    this.drawn = kAlwaysCompleteAnimation,
    this.drawingKey,
    this.showDrawing = true,
  });

  final Topic topic;
  final bool help;
  final VoidCallback onTap;
  final Animation<double> drawn;

  /// Where its drawing is (the page carries it from there).
  final GlobalKey? drawingKey;

  /// Its drawing shows (not while it's being carried).
  final bool showDrawing;

  /// The drawing's box: the drawings' own shape, at most this tall.
  static const drawingAspect = 3 / 2;
  static const drawingHeight = 96.0;

  static const radius = 16.0;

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
    final best = t.progress;
    final label = [
      t.titleDe,
      t.blurbDe,
      '${t.level.code}, ${t.minutes} Minuten',
      if (best != null)
        'Bestes Ergebnis: ${best.bestCorrect} von ${best.bestTotal}',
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
            child: Container(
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
                  Row(
                    children: [
                      Text(
                        '${t.level.code} · ${t.minutes} Min.',
                        style: context.text.labelMedium?.copyWith(color: muted),
                      ),
                      const Spacer(),
                      if (best != null) ...[
                        MiniRing(
                          share: best.bestTotal == 0
                              ? 0
                              : best.bestCorrect / best.bestTotal,
                        ),
                        const SizedBox(width: Space.xs + 2),
                        Text(
                          '${best.bestCorrect}/${best.bestTotal}',
                          style: context.text.labelMedium?.copyWith(
                            color: context.colors.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small fine ring filled to [share] (0–1): a done topic's best.
class MiniRing extends StatelessWidget {
  const MiniRing({super.key, required this.share, this.size = 14});

  final double share;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final dark = scheme.brightness == Brightness.dark;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _MiniRingPainter(
          share: share.clamp(0.0, 1.0),
          lit: scheme.primary,
          unlit: scheme.onSurface.withValues(alpha: dark ? 0.18 : 0.12),
        ),
      ),
    );
  }
}

class _MiniRingPainter extends CustomPainter {
  _MiniRingPainter({
    required this.share,
    required this.lit,
    required this.unlit,
  });

  final double share;
  final Color lit, unlit;

  static const _line = 1.6;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: (size.shortestSide - _line) / 2,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _line
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, paint..color = unlit);
    if (share > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * share,
        false,
        paint..color = lit,
      );
    }
  }

  @override
  bool shouldRepaint(_MiniRingPainter old) =>
      old.share != share || old.lit != lit || old.unlit != unlit;
}
