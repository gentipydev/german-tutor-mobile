import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../theme/theme_context.dart';
import 'light.dart';

class AmbientWash extends StatelessWidget {
  const AmbientWash({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.tutorColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.ambientWashTop, colors.ambientWashBottom],
        ),
      ),
      child: child,
    );
  }
}

class AmbientGlow extends StatelessWidget {
  const AmbientGlow({
    super.key,
    required this.child,
    this.level,
    this.drift,
    this.reveal,
    this.wave,
  });

  final Widget child;

  /// An optional voice level, 0–1, that swells and brightens the glow while
  /// the tutor speaks. At 0, or with reduce motion on, the glow is static.
  final ValueListenable<double>? level;

  /// Moves the glow (never [child]) by this share of its own size, like a
  /// light following where the tutor looks. Callers keep it small (the entry
  /// screen uses up to 0.06). Ignored with reduce motion.
  final ValueListenable<Offset>? drift;

  /// Fades the glow in and grows it from [revealScale] as this runs 0 → 1,
  /// for an entrance. Null shows the glow fully.
  final Animation<double>? reveal;

  /// A wave of the glow's light leaving from behind [child] across the page,
  /// once, as this runs 0 → 1 ([LightWave]): Nico's welcome. It is painted
  /// past this box, over the wash and under [child] and the page's words.
  /// Null, or with reduce motion: none.
  final Animation<double>? wave;

  /// The glow's size when [reveal] starts (1.0 = full size).
  static const revealScale = 0.92;

  /// How much the glow grows at full level (fraction of its size).
  static const swell = 0.12;

  /// How far the glow's colour moves at full level towards a stronger tone
  /// of itself (deeper amber in light, brighter indigo in dark). Its centre
  /// is already opaque, so the voice has to show as colour, not alpha.
  static const intensify = 1.0;

  /// The glow colour at full voice: more saturated, and further from the
  /// background (darker on the light wash, lighter on the dark one).
  static Color voiceColor(Color glow, Brightness brightness) {
    final hsl = HSLColor.fromColor(glow);
    final light = brightness == Brightness.light;
    return hsl
        .withSaturation((hsl.saturation + 0.10).clamp(0.0, 1.0))
        .withLightness((hsl.lightness + (light ? -0.12 : 0.13)).clamp(0.0, 1.0))
        .toColor();
  }

  /// How far the glow reaches past its box, as a share of the box (both ways).
  static const reach = Size(1.7, 1.4);

  static const _sharpness = 2.6;
  static final _stops = [for (var i = 0; i <= 8; i++) i / 8];
  static final _alphas = [
    for (final r in _stops)
      (math.exp(-_sharpness * r * r) - math.exp(-_sharpness)) /
          (1 - math.exp(-_sharpness)),
  ];

  @override
  Widget build(BuildContext context) {
    final glow = context.tutorColors.ambientGlow;
    final level = context.reduceMotion ? null : this.level;
    final drift = context.reduceMotion ? null : this.drift;
    final reveal = this.reveal;
    final wave = context.reduceMotion ? null : this.wave;
    final voice = voiceColor(glow, context.theme.brightness);
    Widget halo(double v) => DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          radius: 0.5,
          colors: [
            for (final a in _alphas)
              Color.lerp(glow, voice, intensify * v)!.withValues(alpha: a),
          ],
          stops: _stops,
          transform: const _FillEllipse(),
        ),
      ),
    );
    Widget light = level == null
        ? halo(0)
        : ValueListenableBuilder<double>(
            valueListenable: level,
            builder: (context, v, _) {
              final l = v.clamp(0.0, 1.0);
              return Transform.scale(scale: 1 + swell * l, child: halo(l));
            },
          );
    if (reveal != null) {
      light = FadeTransition(
        opacity: reveal,
        child: ScaleTransition(
          scale: reveal.drive(Tween(begin: revealScale, end: 1.0)),
          child: light,
        ),
      );
    }
    if (drift != null) {
      light = ValueListenableBuilder<Offset>(
        valueListenable: drift,
        builder: (context, d, light) =>
            FractionalTranslation(translation: d, child: light),
        child: light,
      );
    }
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        // Light only: it never takes a tap (a page may draw the tutor over
        // its own things, `TutorStage.place`).
        IgnorePointer(
          child: RepaintBoundary(
            child: FractionallySizedBox(
              widthFactor: reach.width,
              heightFactor: reach.height,
              child: light,
            ),
          ),
        ),
        if (wave != null)
          IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                // The glow's own light, a little warmed: his voice is lighting
                // the glow at the same time.
                painter: LightWavePainter(
                  progress: wave,
                  color: Color.lerp(glow, voice, 0.35)!,
                ),
              ),
            ),
          ),
        RepaintBoundary(child: child),
      ],
    );
  }
}

class _FillEllipse extends GradientTransform {
  const _FillEllipse();

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    if (bounds.isEmpty) return null;
    final sx = bounds.width / bounds.shortestSide;
    final sy = bounds.height / bounds.shortestSide;
    final c = bounds.center;
    return Matrix4.diagonal3Values(sx, sy, 1)
      ..setTranslationRaw(c.dx * (1 - sx), c.dy * (1 - sy), 0);
  }
}
