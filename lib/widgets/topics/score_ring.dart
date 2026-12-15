import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../light.dart';
import '../spoken_language.dart';

/// The score at the end of a training: one fine ring, filling from the top
/// round to the share right, the count in its middle rolling up with it, and
/// "von 14" under it. The placement check's level arc in another shape
/// (`LevelArc`): quiet while it fills, in the accent once it [landed], and a
/// ring of light leaves it then ([ring]).
///
/// [filled] runs 0 → [correct] (in answers); null: all there at once.
class ScoreRing extends StatelessWidget {
  const ScoreRing({
    super.key,
    required this.correct,
    required this.total,
    this.filled,
    this.landed = true,
    this.ring = kAlwaysDismissedAnimation,
  });

  final int correct, total;
  final Animation<double>? filled;
  final bool landed;
  final Animation<double> ring;

  static const diameter = 136.0;
  static const line = 3.0;
  static const _countSize = 44.0;
  static const _roll = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final dark = scheme.brightness == Brightness.dark;
    final filled = this.filled;
    final count = filled == null
        ? _Count(value: correct, settled: true)
        : AnimatedBuilder(
            animation: filled,
            builder: (context, _) =>
                _Count(value: filled.value.floor(), settled: landed),
          );
    return ExcludeSemantics(
      // Not before it lands: a screen reader would read it out at once.
      excluding: !landed,
      child: Semantics(
        container: true,
        liveRegion: true,
        attributedLabel: german('$correct von $total richtig'),
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: diameter,
          child: LightRing(
            progress: ring,
            color: scheme.primary,
            reach: 34,
            strength: 0.8,
            child: CustomPaint(
              painter: _RingPainter(
                filled: filled,
                all: correct.toDouble(),
                total: total,
                landed: landed,
                lit: scheme.primary,
                unlit: scheme.onSurface.withValues(alpha: dark ? 0.16 : 0.10),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    count,
                    Text(
                      'von $total',
                      style: context.text.labelLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The count: rolling up like an odometer as it changes; quiet while the
/// ring fills, in the accent once [settled].
class _Count extends StatelessWidget {
  const _Count({required this.value, required this.settled});

  final int value;
  final bool settled;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final style = context.text.displaySmall!.copyWith(
      fontSize: ScoreRing._countSize,
      height: 1.1,
      color: settled
          ? scheme.primary
          : scheme.onSurfaceVariant.withValues(alpha: 0.5),
    );
    return ClipRect(
      child: AnimatedSwitcher(
        duration: context.motion(ScoreRing._roll),
        switchInCurve: AppMotion.curve,
        switchOutCurve: AppMotion.curve,
        transitionBuilder: (child, animation) {
          final incoming = child.key == ValueKey(value);
          return SlideTransition(
            position: animation.drive(
              Tween(begin: Offset(0, incoming ? 0.4 : -0.4), end: Offset.zero),
            ),
            child: FadeTransition(opacity: animation, child: child),
          );
        },
        child: AnimatedDefaultTextStyle(
          key: ValueKey(value),
          duration: context.motion(AppMotion.enter),
          curve: AppMotion.settle,
          style: style,
          child: Text('$value', textScaler: TextScaler.noScaling),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.filled,
    required this.all,
    required this.total,
    required this.landed,
    required this.lit,
    required this.unlit,
  }) : super(repaint: filled);

  final Animation<double>? filled;
  final double all;
  final int total;
  final bool landed;
  final Color lit, unlit;

  /// The lit line's share of the accent while it fills.
  static const _filling = 0.55;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: (size.shortestSide - ScoreRing.line) / 2,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ScoreRing.line
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, paint..color = unlit);
    final value = (filled?.value ?? all).clamp(0.0, total.toDouble());
    if (value <= 0 || total <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * value / total,
      false,
      paint..color = lit.withValues(alpha: landed ? 1 : _filling),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.filled != filled ||
      old.all != all ||
      old.total != total ||
      old.landed != landed ||
      old.lit != lit ||
      old.unlit != unlit;
}
