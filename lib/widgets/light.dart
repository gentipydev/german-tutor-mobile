import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'orb_waves.dart';

/// A soft ring of light leaving something, once: out from its edge by
/// [reach], widening and fading, as [progress] runs 0 → 1.
///
/// It's how the first pages say "yes" (2026-12-14; confetti and coloured
/// dots before): a small one from a right answer, a bigger one from the
/// level as Nico says it, and, the size of the page, his own as he welcomes
/// the learner ([LightWave]). The mic orb's waves are the same light and
/// travel the same way ([OrbInvite.travel]).
///
/// It follows the shape of [child] (round without a [radius], else a card
/// with such corners), painted behind it and outside its box: it takes no
/// room and no taps, and draws nothing at 0 or 1.
class LightRing extends StatelessWidget {
  const LightRing({
    super.key,
    required this.progress,
    required this.color,
    required this.child,
    this.radius,
    this.reach = 14,
    this.strength = 1,
  });

  final Animation<double> progress;
  final Color color;

  /// The corners of the shape it leaves; null: fully round.
  final double? radius;

  /// How far past the edge it gets.
  final double reach;

  /// 1: as bright as it comes.
  final double strength;
  final Widget child;

  /// The alpha of a full ring at its brightest.
  static const peak = 0.42;

  /// The ring [t] of its way (0–1) around [shape], for something that draws its
  /// own shape. Nothing at 0 or 1.
  static void paint(
    Canvas canvas,
    RRect shape,
    double t, {
    required Color color,
    double reach = 14,
    double strength = 1,
  }) {
    if (t <= 0 || t >= 1) return;
    final ring = OrbInvite.travel(t, reach, strength);
    // A soft band from the start, wider and softer as it goes: light, never
    // a second outline.
    final out = ring.reach / reach;
    canvas.drawRRect(
      shape.inflate(ring.reach),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4 + reach * 0.4 * out
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 + reach * 0.3 * out)
        ..color = color.withValues(
          alpha: (peak * ring.strength).clamp(0.0, 1.0),
        ),
    );
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _RingPainter(
      progress: progress,
      color: color,
      radius: radius,
      reach: reach,
      strength: strength,
    ),
    child: child,
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.color,
    required this.radius,
    required this.reach,
    required this.strength,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final double? radius;
  final double reach, strength;

  @override
  void paint(Canvas canvas, Size size) => LightRing.paint(
    canvas,
    RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius ?? size.shortestSide / 2),
    ),
    progress.value,
    color: color,
    reach: reach,
    strength: strength,
  );

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.radius != radius ||
      old.reach != reach ||
      old.strength != strength;
}

/// One band of light on its way across the page: how far its rim has got
/// from where it left (up and down; [LightWave.round] of that sideways), and
/// how strong it is (0–1).
typedef LightFront = ({double rim, double strength});

/// The wave of light that leaves from behind Nico as he welcomes a learner
/// (2026-12-14, in place of confetti): a broad soft band, shaped like his
/// own glow, coming out from behind him and going out over the page and the
/// words under him as it fades, a fainter one after it, over
/// [AppMotion.wave]. It has no edge anywhere: light, not a shape.
///
/// Plain functions of `t` (0–1) and the height of his box, so the page and the
/// words it passes ([CatchesLight]) agree on where it is.
abstract final class LightWave {
  /// The rim, in heights of his box: from well behind his head until the
  /// light is past the page's sides and the words under him.
  static const from = 0.1, to = 1.35;

  /// Its width, as a share of its height: his glow's shape, about.
  static const round = 0.82;

  /// The fainter band sets off this far into the wave, at this strength.
  static const _secondAt = 0.18, _second = 0.35;

  /// Each band comes up over this much of its way: it is only bright once it
  /// is out from behind him.
  static const _rise = 0.32;

  /// The alpha of the wave at its brightest.
  static const peak = 0.5;

  /// What words in [ink] turn towards where the light is brightest: the same
  /// colour lit up, not washed out.
  static Color onWords(Color ink, Brightness brightness) {
    if (brightness == Brightness.dark) return const Color(0xFFFFFFFF);
    final hsl = HSLColor.fromColor(ink);
    return hsl
        .withSaturation(1)
        .withLightness((hsl.lightness + 0.27).clamp(0.0, 1.0))
        .toColor();
  }

  /// The bands [t] of the way, for a box [height] high.
  static List<LightFront> fronts(double t, double height) {
    LightFront front(double p, double strength) => (
      rim: height * (from + (to - from) * Curves.easeOutSine.transform(p)),
      strength: strength * _smooth(p / _rise) * (1 - p * p),
    );
    if (t <= 0 || t >= 1) return const [];
    const run = 1 - _secondAt;
    return [
      if (t < run) front(t / run, 1),
      if (t > _secondAt) front((t - _secondAt) / run, _second),
    ];
  }

  /// A band from its middle (0) to its rim (1): a bell, brightest a little
  /// past half way, gone at the rim, with no edge anywhere.
  static double band(double x) {
    if (x <= 0 || x >= 1) return 0;
    const crest = 0.6, width = 0.2;
    final away = (x - crest) / width;
    // (Faded out over the last bit, where the bell still has a trace.)
    return math.exp(-away * away) * _smooth((1 - x) / 0.2);
  }

  /// How much light falls [away] from where it left (0–1).
  static double at(Offset away, List<LightFront> fronts) {
    final distance = Offset(away.dx / round, away.dy).distance;
    var dark = 1.0;
    for (final f in fronts) {
      dark *= 1 - f.strength * band(distance / f.rim);
    }
    return (1 - dark).clamp(0.0, 1.0);
  }

  static double _smooth(double v) {
    final x = v.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }
}

/// Paints [LightWave] from the middle of its box out over the page, in
/// [color]. One gradient, made once and scaled, as the orb's waves are.
class LightWavePainter extends CustomPainter {
  LightWavePainter({required this.progress, required this.color})
    : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  static const _steps = 28;

  late final _band = ui.Gradient.radial(
    Offset.zero,
    1,
    [
      for (var i = 0; i <= _steps; i++)
        color.withValues(alpha: LightWave.peak * LightWave.band(i / _steps)),
    ],
    [for (var i = 0; i <= _steps; i++) i / _steps],
  );

  @override
  void paint(Canvas canvas, Size size) {
    final fronts = LightWave.fronts(progress.value, size.height);
    if (fronts.isEmpty) return;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2);
    for (final front in fronts) {
      canvas
        ..save()
        ..scale(front.rim * LightWave.round, front.rim)
        ..drawCircle(
          Offset.zero,
          1,
          Paint()
            ..shader = _band
            ..color = Color.fromRGBO(0, 0, 0, front.strength.clamp(0.0, 1.0)),
        )
        ..restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(LightWavePainter old) =>
      old.progress != progress || old.color != color;
}

/// A line of words that catches [LightWave] as it passes over it: from [ink]
/// towards [light] and back, just where the wave is, so it looks like his
/// light on them. [child] is drawn in [ink] otherwise.
class CatchesLight extends StatelessWidget {
  const CatchesLight({
    super.key,
    required this.wave,
    required this.source,
    required this.ink,
    required this.light,
    required this.child,
  });

  final Animation<double> wave;

  /// The box the wave leaves from, at its middle.
  final GlobalKey source;
  final Color ink, light;
  final Widget child;

  static const _steps = 32;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: wave,
    child: child,
    builder: (context, child) {
      final t = wave.value;
      if (t <= 0 || t >= 1) return child!;
      return ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => _shader(context, bounds, t),
        child: child,
      );
    },
  );

  ui.Shader _shader(BuildContext context, Rect bounds, double t) {
    final from = source.currentContext?.findRenderObject();
    final words = context.findRenderObject();
    var fronts = const <LightFront>[];
    var centre = Offset.zero;
    if (from is RenderBox && words is RenderBox && from.hasSize) {
      // In the words' own measure (they may be scaled to fit).
      Offset here(Offset there) =>
          words.globalToLocal(from.localToGlobal(there));
      centre = here(from.size.center(Offset.zero));
      fronts = LightWave.fronts(
        t,
        2 * (here(from.size.bottomCenter(Offset.zero)) - centre).distance,
      );
    }
    // Along the line, where its middle is.
    return ui.Gradient.linear(
      bounds.centerLeft,
      bounds.centerRight,
      [
        for (var i = 0; i <= _steps; i++)
          Color.lerp(
            ink,
            light,
            // Words catch it readily: lit all the way well before the brightest.
            (1.35 *
                    LightWave.at(
                      Offset(
                            bounds.left + bounds.width * i / _steps,
                            bounds.center.dy,
                          ) -
                          centre,
                      fronts,
                    ))
                .clamp(0.0, 1.0),
          )!,
      ],
      [for (var i = 0; i <= _steps; i++) i / _steps],
    );
  }
}
