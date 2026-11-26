import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/theme_context.dart';

/// A subtle vertical wash behind the whole lesson screen: a touch brighter at
/// the top, as if lit from above, settling into deeper paper near the orb.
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

/// A soft, out-of-focus glow behind [child] (the tutor's head and shoulders),
/// like a studio light on a backdrop. Gives the portrait depth without
/// looking like a room or a camera feed.
///
/// The glow reaches past [child]'s bounds and fades to nothing before its own
/// edges, so it never shows a hard line.
class AmbientGlow extends StatelessWidget {
  const AmbientGlow({super.key, required this.child});

  final Widget child;

  /// How far the glow reaches, as a multiple of [child]'s size.
  static const _reach = Size(1.7, 1.4);

  /// Falloff from the glow's center (0) to its edge (1): a Gaussian, shifted
  /// to reach exactly zero at the edge. Reads as out of focus, not as a ring.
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
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        RepaintBoundary(
          child: FractionallySizedBox(
            widthFactor: _reach.width,
            heightFactor: _reach.height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  radius: 0.5,
                  colors: [for (final a in _alphas) glow.withValues(alpha: a)],
                  stops: _stops,
                  transform: const _FillEllipse(),
                ),
              ),
            ),
          ),
        ),
        // The tutor animates every frame; keep that from repainting the glow
        // and the wash behind it.
        RepaintBoundary(child: child),
      ],
    );
  }
}

/// Stretches a centered [RadialGradient]'s circle into the ellipse inscribed
/// in its box, so the glow follows the portrait's tall shape.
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
