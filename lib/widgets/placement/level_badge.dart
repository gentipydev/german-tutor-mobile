import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../learner/learner_profile.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../spoken_language.dart';

/// Nico's estimate at the end of the placement check: a round glass medal
/// with the level ("A2") and what it means ("Einfache Sätze") under it. It
/// pops in as [shown] runs 0 → 1 (a little past full size, then back).
///
/// Since 2026-12-12 it's a reveal: a gauge of the levels he can find (A0 to
/// B2) rings the medal, and as [reached] climbs, in levels (0 → the
/// estimate's place + 1), its segments light one after another and the code
/// in the middle rolls up with them, quieter while it's still climbing;
/// once [landed] (as he says the level), the code takes the accent colour,
/// the estimate's segment glows and what it means comes in under it. With
/// [reached] null it's all there at once.
class LevelBadge extends StatelessWidget {
  const LevelBadge({
    super.key,
    required this.level,
    required this.shown,
    this.reached,
    this.landed = true,
    this.size = medal,
  });

  /// The medal's usual size.
  static const medal = 104.0;

  /// The levels the gauge shows, lowest first: those he can estimate.
  static const scale = [
    CefrLevel.a0,
    CefrLevel.a1,
    CefrLevel.a2,
    CefrLevel.b1,
    CefrLevel.b2,
  ];

  /// The gauge: this far outside the medal, this thick, over this much of
  /// a turn (open at the bottom), its segments this far apart.
  static const _ringGap = 9.0;
  static const _ringWidth = 3.5;
  static const _sweep = 240 * math.pi / 180;
  static const _segmentGap = 6 * math.pi / 180;

  static const _roll = Duration(milliseconds: 260);

  /// How far the gauge reaches above the medal: the badge keeps this much
  /// room over it, so the gauge never meets what's above.
  static const ringReach = _ringGap + _ringWidth;

  /// The medal's middle, from the top of the badge.
  static const medalCentreY = ringReach + medal / 2;

  final CefrLevel level;
  final Animation<double> shown;

  /// How many of [scale]'s segments are lit, as a fraction while one fills;
  /// null: up to [level], at once.
  final Animation<double>? reached;

  /// He has said the level: it's final.
  final bool landed;
  final double size;

  /// Where [level] is on the gauge (C1+ at its top).
  static int placeOf(CefrLevel level) =>
      scale.contains(level) ? scale.indexOf(level) : scale.length - 1;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final dark = scheme.brightness == Brightness.dark;
    final reached = this.reached;
    final medal = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [scheme.surfaceContainerHigh, scheme.surfaceContainerHighest]
              : [Colors.white.withValues(alpha: 0.92), const Color(0xFFF1EEFB)],
        ),
        border: Border.all(
          color: const Color(0xFFA5AEE9).withValues(alpha: dark ? 0.6 : 0.9),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF818CD2)
                .withValues(alpha: dark ? 0.35 : 0.22),
            blurRadius: 24,
            spreadRadius: 2,
          ),
        ],
      ),
      alignment: Alignment.center,
      child: reached == null
          ? _Code(level: level, settled: true)
          : AnimatedBuilder(
              animation: reached,
              builder: (context, _) {
                // The level whose segment is (mostly) lit; none before the
                // first is half way.
                final at = (reached.value - 0.5).floor();
                final shownLevel = at < 0
                    ? null
                    : scale[math.min(at, scale.length - 1)];
                return _Code(level: shownLevel, settled: landed);
              },
            ),
    );
    final place = placeOf(level);
    final gauge = SizedBox.square(
      dimension: size + 2 * (_ringGap + _ringWidth),
      child: CustomPaint(
        painter: _Gauge(
          reached: reached,
          all: place + 1.0,
          count: scale.length,
          landed: landed,
          lit: scheme.primary,
          unlit: scheme.onSurface.withValues(alpha: dark ? 0.18 : 0.10),
          dark: dark,
        ),
      ),
    );
    return Semantics(
      container: true,
      liveRegion: true,
      attributedLabel: german('${level.code}, ${level.description}'),
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: shown,
        builder: (context, child) {
          final t = shown.value;
          // Up to 1.06 at 70 %, then settles at 1.
          final scale = t < 0.7
              ? 0.6 + 0.46 * (t / 0.7)
              : 1.06 - 0.06 * ((t - 0.7) / 0.3);
          return Opacity(
            opacity: (t / 0.4).clamp(0, 1),
            child: Transform.scale(scale: scale, child: child),
          );
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The gauge rings the medal; only the room above it is kept (it
            // is open at the bottom, where the words are).
            Padding(
              padding: const EdgeInsets.only(top: ringReach),
              child: SizedBox.square(
                dimension: size,
                child: OverflowBox(
                  maxWidth: double.infinity,
                  maxHeight: double.infinity,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [gauge, medal],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            AnimatedOpacity(
              opacity: landed ? 1 : 0,
              duration: context.motion(AppMotion.standard),
              curve: AppMotion.curveEnter,
              child: AnimatedSlide(
                offset: Offset(0, landed ? 0 : 0.3),
                duration: context.motion(AppMotion.standard),
                curve: AppMotion.curveEnter,
                child: Text(
                  level.description,
                  style: context.text.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The code in the medal: rolling up like an odometer as it changes (the
/// old one up and out, the new one up from below, as the greeting's word
/// rolls into the welcome); quiet while the gauge still climbs, in the
/// accent once [settled].
class _Code extends StatelessWidget {
  const _Code({required this.level, required this.settled});

  final CefrLevel? level;
  final bool settled;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final code = level?.code ?? '';
    final style = context.text.displaySmall?.copyWith(
      color: settled
          ? scheme.primary
          : scheme.onSurfaceVariant.withValues(alpha: 0.55),
      fontWeight: FontWeight.w800,
    );
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: AnimatedSwitcher(
            duration: context.motion(LevelBadge._roll),
            switchInCurve: AppMotion.curve,
            switchOutCurve: AppMotion.curve,
            transitionBuilder: (child, animation) {
              final incoming = child.key == ValueKey(code);
              return SlideTransition(
                position: animation.drive(
                  Tween(
                    begin: Offset(0, incoming ? 0.6 : -0.6),
                    end: Offset.zero,
                  ),
                ),
                child: FadeTransition(opacity: animation, child: child),
              );
            },
            child: AnimatedDefaultTextStyle(
              key: ValueKey(code),
              duration: context.motion(AppMotion.standard),
              curve: AppMotion.curve,
              style: style ?? const TextStyle(),
              child: Text(code),
            ),
          ),
        ),
      ),
    );
  }
}

/// The gauge round the medal: [count] segments over [LevelBadge._sweep],
/// open at the bottom, lit from the left as [reached] climbs (each filling
/// along its arc), the last one glowing once [landed].
class _Gauge extends CustomPainter {
  _Gauge({
    required this.reached,
    required this.all,
    required this.count,
    required this.landed,
    required this.lit,
    required this.unlit,
    required this.dark,
  }) : super(repaint: reached);

  final Animation<double>? reached;

  /// [reached] when it's all the way.
  final double all;
  final int count;
  final bool landed;
  final Color lit, unlit;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final value = reached?.value ?? all;
    final centre = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - LevelBadge._ringWidth / 2;
    final rect = Rect.fromCircle(center: centre, radius: radius);
    final each =
        (LevelBadge._sweep - (count - 1) * LevelBadge._segmentGap) / count;
    // From the bottom left, round over the top.
    const start = math.pi / 2 + (2 * math.pi - LevelBadge._sweep) / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = LevelBadge._ringWidth
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < count; i++) {
      final from = start + i * (each + LevelBadge._segmentGap);
      canvas.drawArc(rect, from, each, false, paint..color = unlit);
      final fill = (value - i).clamp(0.0, 1.0);
      if (fill <= 0) continue;
      final top = i == all.round() - 1;
      if (top && landed) {
        canvas.drawArc(
          rect,
          from,
          each * fill,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = LevelBadge._ringWidth + 4
            ..strokeCap = StrokeCap.round
            ..color = lit.withValues(alpha: dark ? 0.45 : 0.3)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
      }
      canvas.drawArc(
        rect,
        from,
        each * fill,
        false,
        paint..color = lit.withValues(alpha: top && landed ? 1 : 0.6),
      );
    }
  }

  @override
  bool shouldRepaint(_Gauge old) =>
      old.reached != reached ||
      old.all != all ||
      old.landed != landed ||
      old.lit != lit ||
      old.unlit != unlit;
}
