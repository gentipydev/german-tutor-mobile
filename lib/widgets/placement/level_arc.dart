import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../learner/learner_profile.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../light.dart';
import '../spoken_language.dart';

/// Nico's estimate at the end of the placement check: one fine arc over the
/// levels he can find (A0 at its left end, B2 at its right), the level large
/// in its middle ("A2") and what it means under it ("Einfache Sätze").
///
/// It's a reveal in three beats (2026-12-14; a medal in two rings before):
/// - [drawn] 0 → 1: the faint line draws itself from the left, while he
///   takes a moment ("Mal sehen…"), its two ends named;
/// - as [reached] climbs, in levels (0 → the estimate's place + 1), its
///   segments light one after another and the code in the middle rolls up
///   with them, quieter while it's still climbing;
/// - once [landed] (as he says the level), the code and the estimate's
///   segment take the accent colour, what it means comes in, and a ring of
///   light leaves it ([ring]).
///
/// With [reached] null it's all there at once.
class LevelArc extends StatelessWidget {
  const LevelArc({
    super.key,
    required this.level,
    this.drawn = kAlwaysCompleteAnimation,
    this.reached,
    this.landed = true,
    this.ring = kAlwaysDismissedAnimation,
  });

  /// The levels it spans, lowest first: those he can estimate.
  static const scale = [
    CefrLevel.a0,
    CefrLevel.a1,
    CefrLevel.a2,
    CefrLevel.b1,
    CefrLevel.b2,
  ];

  /// The circle the arc is on, and its line.
  static const diameter = 136.0;
  static const line = 3.0;

  /// It covers this much of a turn, open at the bottom, its segments this
  /// far apart (their round ends take half of that).
  static const _sweep = 240 * math.pi / 180;
  static const _gap = 5.5 * math.pi / 180;

  /// Where its ends are, from the top of the circle.
  static final _endsY =
      diameter / 2 * (1 + math.sin((240 - 180) / 2 * math.pi / 180));

  /// Between the arc's ends and their names, and under those.
  static const _space = 6.0;

  static const _codeSize = 44.0;
  static const _roll = Duration(milliseconds: 260);

  final CefrLevel level;
  final Animation<double> drawn;

  /// How many of [scale]'s segments are lit, as a fraction while one fills;
  /// null: up to [level], at once.
  final Animation<double>? reached;

  /// He has said the level: it's final.
  final bool landed;
  final Animation<double> ring;

  /// Where [level] is on the arc (C1+ at its end).
  static int placeOf(CefrLevel level) =>
      scale.contains(level) ? scale.indexOf(level) : scale.length - 1;

  static TextStyle _nameStyle(TextTheme text) =>
      text.displaySmall!.copyWith(fontSize: 13, height: 1.2);
  static TextStyle _meaningStyle(TextTheme text) => text.labelLarge!;

  static double _line(TextStyle style, TextScaler scaler) =>
      (scaler.scale(style.fontSize!) * style.height!).ceilToDouble();

  /// Its height at the learner's text size: the page keeps this room for it.
  static double heightFor(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return _endsY +
        _space +
        _line(_nameStyle(context.text), scaler) +
        _space +
        _line(_meaningStyle(context.text), scaler);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final dark = scheme.brightness == Brightness.dark;
    final reached = this.reached;
    final place = placeOf(level);
    final names = _nameStyle(context.text)
        .copyWith(color: scheme.onSurfaceVariant);

    final code = reached == null
        ? _Code(level: level, settled: true)
        : AnimatedBuilder(
            animation: reached,
            builder: (context, _) {
              // The level whose segment is (mostly) lit; none before the
              // first is half way.
              final at = (reached.value - 0.5).floor();
              return _Code(
                level: at < 0 ? null : scale[math.min(at, scale.length - 1)],
                settled: landed,
              );
            },
          );

    return ExcludeSemantics(
      // Not before he says it: a screen reader would read it out at once.
      excluding: !landed,
      child: Semantics(
        container: true,
        liveRegion: true,
        attributedLabel: german('${level.code}, ${level.description}'),
        excludeSemantics: true,
        child: SizedBox(
          width: diameter + 2 * Space.lg,
          height: heightFor(context),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              LightRing(
                progress: ring,
                color: scheme.primary,
                reach: 34,
                strength: 0.8,
                child: SizedBox.square(
                  dimension: diameter,
                  child: CustomPaint(
                    painter: _ArcPainter(
                      drawn: drawn,
                      reached: reached,
                      all: place + 1.0,
                      count: scale.length,
                      landed: landed,
                      lit: scheme.primary,
                      unlit: scheme.onSurface.withValues(
                        alpha: dark ? 0.16 : 0.10,
                      ),
                    ),
                    child: Center(child: code),
                  ),
                ),
              ),
              // The ends' names, under them.
              for (final (i, end) in [scale.first, scale.last].indexed)
                Positioned(
                  top: _endsY + _space,
                  left: i == 0 ? 0 : null,
                  right: i == 1 ? 0 : null,
                  width: 2 * (Space.lg + _endInset),
                  child: FadeTransition(
                    // Each as the line gets to it.
                    opacity: drawn.drive(
                      CurveTween(
                        curve: i == 0
                            ? const Interval(0, 0.5)
                            : const Interval(0.5, 1),
                      ),
                    ),
                    child: Text(
                      end.code,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      style: names,
                    ),
                  ),
                ),
              Positioned(
                left: -Space.xl,
                right: -Space.xl,
                bottom: 0,
                child: AnimatedOpacity(
                  opacity: landed ? 1 : 0,
                  duration: context.motion(AppMotion.enter),
                  curve: AppMotion.settle,
                  child: AnimatedSlide(
                    offset: Offset(0, landed ? 0 : 0.35),
                    duration: context.motion(AppMotion.enter),
                    curve: AppMotion.settle,
                    child: Text(
                      level.description,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: _meaningStyle(context.text)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// How far in from the circle's side an end of the arc is.
  static final _endInset =
      diameter / 2 * (1 - math.cos((240 - 180) / 2 * math.pi / 180));
}

/// The code in the arc: rolling up like an odometer as it changes (the old
/// one up and out, the new one up from below, as the greeting's word rolls
/// into the welcome); quiet while the arc still climbs, in the accent once
/// [settled].
class _Code extends StatelessWidget {
  const _Code({required this.level, required this.settled});

  final CefrLevel? level;
  final bool settled;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final code = level?.code ?? '';
    final style = context.text.displaySmall!.copyWith(
      fontSize: LevelArc._codeSize,
      height: 1.15,
      color: settled
          ? scheme.primary
          : scheme.onSurfaceVariant.withValues(alpha: 0.5),
    );
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: AnimatedSwitcher(
            duration: context.motion(LevelArc._roll),
            switchInCurve: AppMotion.curve,
            switchOutCurve: AppMotion.curve,
            transitionBuilder: (child, animation) {
              final incoming = child.key == ValueKey(code);
              return SlideTransition(
                position: animation.drive(
                  Tween(
                    begin: Offset(0, incoming ? 0.4 : -0.4),
                    end: Offset.zero,
                  ),
                ),
                child: FadeTransition(opacity: animation, child: child),
              );
            },
            child: AnimatedDefaultTextStyle(
              key: ValueKey(code),
              duration: context.motion(AppMotion.enter),
              curve: AppMotion.settle,
              style: style,
              child: Text(code),
            ),
          ),
        ),
      ),
    );
  }
}

/// The arc: [count] segments, drawn faint as far as [drawn], lit from the
/// left as [reached] climbs (each filling along its length); once [landed],
/// the estimate's own in full colour, the ones before it lighter.
class _ArcPainter extends CustomPainter {
  _ArcPainter({
    required this.drawn,
    required this.reached,
    required this.all,
    required this.count,
    required this.landed,
    required this.lit,
    required this.unlit,
  }) : super(repaint: Listenable.merge([drawn, reached]));

  final Animation<double> drawn;
  final Animation<double>? reached;

  /// [reached] when it's all the way.
  final double all;
  final int count;
  final bool landed;
  final Color lit, unlit;

  /// The lit segments' share of the accent, on the way and before the
  /// estimate's own.
  static const _passed = 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    final value = reached?.value ?? all;
    final shown = drawn.value;
    if (shown <= 0) return;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: (size.shortestSide - LevelArc.line) / 2,
    );
    const gap = LevelArc._gap;
    final each = (LevelArc._sweep - (count - 1) * gap) / count;
    // From the bottom left, round over the top.
    const start = math.pi / 2 + (2 * math.pi - LevelArc._sweep) / 2;
    final end = start + LevelArc._sweep * shown;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = LevelArc.line
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < count; i++) {
      final from = start + i * (each + gap);
      final there = math.min(each, end - from);
      if (there <= 0) break;
      canvas.drawArc(rect, from, there, false, paint..color = unlit);
      final fill = (value - i).clamp(0.0, 1.0);
      if (fill <= 0) continue;
      final own = landed && i == all.round() - 1;
      canvas.drawArc(
        rect,
        from,
        each * fill,
        false,
        paint..color = lit.withValues(alpha: own ? 1 : _passed),
      );
    }
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.drawn != drawn ||
      old.reached != reached ||
      old.all != all ||
      old.landed != landed ||
      old.lit != lit ||
      old.unlit != unlit;
}
