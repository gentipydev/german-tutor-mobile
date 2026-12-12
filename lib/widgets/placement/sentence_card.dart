import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../placement/placement_items.dart';
import '../../theme/theme_context.dart';
import '../spoken_language.dart';
import 'answer_card.dart';
import 'placement_metrics.dart';
import 'sentence_flow.dart';

/// A gap or build card's sentence: a light paper card that closes up around
/// the words put into it (2026-12-10).
///
/// The words themselves are the cards that fly into the slots; this draws
/// the paper, the sentence's own words and the empty slots (dashed pills),
/// each where [SentenceFlow.layout] puts it for [fills], and glides them
/// there over [move] when [fills] change: the same time and curve as the
/// card on its way, so word, slot and sentence arrive together.
///
/// It fills the room kept for it ([SentenceFlow.reserve], times [scale]),
/// the paper top-centred in it.
class SentenceCard extends StatelessWidget {
  const SentenceCard({
    super.key,
    required this.item,
    required this.flow,
    required this.fills,
    required this.dashed,
    required this.move,
    this.curve = Curves.easeOutCubic,
    this.scale = 1,
    this.breath,
    this.expecting,
  });

  final PlacementItem item;
  final SentenceFlow flow;

  /// One per slot: the width of the card in it (unscaled), null if empty.
  final List<double?> fills;

  /// One per slot: whether its dashes show (they go as a card lands).
  final List<bool> dashed;

  /// How long a change of [fills] takes.
  final Duration move;
  final Curve curve;

  /// Below 1 when the layout had to shrink the cards (large text).
  final double scale;

  /// Seconds passing: the empty slots breathe with it. Null: they're still.
  final ValueListenable<double>? breath;

  /// A word is held down: the empty slots brighten for it.
  final ValueListenable<bool>? expecting;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final dark = scheme.brightness == Brightness.dark;
    final laid = flow.layout(fills);
    final reserve = flow.reserve;
    final left = (reserve.width - laid.size.width) / 2;
    final style = PlacementMetrics.sentenceStyle(context.text)
        .copyWith(color: scheme.onSurface);
    final spoken = item.sentence!
        .replaceAll(PlacementItem.slot, '…')
        .replaceAll('\u00A0', ' ');

    final paper = AnimatedPositioned.fromRect(
      key: const ValueKey('paper'),
      rect: Offset(left, 0) & laid.size,
      duration: move,
      curve: curve,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dark
              ? scheme.surfaceContainerHigh.withValues(alpha: 0.9)
              : scheme.surfaceContainerLowest.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: scheme.onSurface.withValues(alpha: dark ? 0.14 : 0.08),
            width: 0.5,
          ),
        ),
      ),
    );

    return Semantics(
      container: true,
      attributedLabel: german(spoken),
      liveRegion: true,
      excludeSemantics: true,
      child: Align(
        alignment: Alignment.topCenter,
        child: SizedBox.fromSize(
          size: reserve * scale,
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox.fromSize(
              size: reserve,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  paper,
                  for (final (i, word) in flow.words.indexed)
                    AnimatedPositioned.fromRect(
                      key: ValueKey('word-$i'),
                      rect: laid.words[i].shift(Offset(left, 0)),
                      duration: move,
                      curve: curve,
                      // Never wrapped by a rounding hair: it has its width.
                      child: OverflowBox(
                        maxWidth: double.infinity,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          word,
                          maxLines: 1,
                          softWrap: false,
                          textScaler: flow.scaler,
                          style: style,
                        ),
                      ),
                    ),
                  for (var i = 0; i < flow.slots; i++)
                    AnimatedPositioned.fromRect(
                      key: ValueKey('slot-$i'),
                      rect: laid.slots[i].shift(Offset(left, 0)),
                      duration: move,
                      curve: curve,
                      child: AnimatedOpacity(
                        opacity: dashed[i] ? 1 : 0,
                        duration: move,
                        // Out as the card lands; back in at once.
                        curve: dashed[i]
                            ? const Interval(0, 0.5)
                            : const Interval(0.5, 1),
                        child: _Slot(
                          color: scheme.primary,
                          breath: breath,
                          expecting: expecting,
                          phase: i * 0.31,
                        ),
                      ),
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

/// An empty slot: a dashed pill, as tall as a seated card, breathing a
/// little and brighter while a word is held.
class _Slot extends StatelessWidget {
  const _Slot({
    required this.color,
    required this.breath,
    required this.expecting,
    required this.phase,
  });

  final Color color;
  final ValueListenable<double>? breath;
  final ValueListenable<bool>? expecting;
  final double phase;

  /// How strong the dashes are: at rest, breathing between the two; held.
  static const _low = 0.35, _high = 0.6, _held = 0.85, _still = 0.45;
  static const _period = 2.6;

  @override
  Widget build(BuildContext context) {
    final breath = this.breath;
    final expecting = this.expecting;
    final listen = Listenable.merge([breath, expecting]);
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: PlacementCard.seatedInset / 2,
      ),
      child: AnimatedBuilder(
        animation: listen,
        builder: (context, _) {
          final double alpha;
          if (expecting?.value ?? false) {
            alpha = _held;
          } else if (breath == null) {
            alpha = _still;
          } else {
            final wave = math.sin(
              2 * math.pi * (breath.value / _period + phase),
            );
            alpha = _low + (_high - _low) * (0.5 + 0.5 * wave);
          }
          return CustomPaint(
            painter: _SlotPainter(color.withValues(alpha: alpha)),
          );
        },
      ),
    );
  }
}

class _SlotPainter extends CustomPainter {
  _SlotPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.6),
      Radius.circular(size.height / 2),
    );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    const dash = 5.0, gap = 4.0;
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_SlotPainter old) => old.color != color;
}
