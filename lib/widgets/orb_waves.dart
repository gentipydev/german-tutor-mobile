import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// A soft band of light on its way out from the orb: how far past the orb's
/// edge it has come, and how strong it is (1 = a full wave).
typedef OrbWave = ({double reach, double strength});

/// The inviting orb's loop ([AppMotion.orbInvite]), as plain functions of
/// where it is in it, `t` from 0 to 1:
///
/// - it breathes in ([_inhaled]);
/// - at the top of the breath a wave leaves it, then a fainter one ([_waves]);
/// - it breathes out ([_exhaled]) and rests until the next breath.
///
/// The waves are gone by the loop's end, so it joins up with itself and
/// starts with nothing on its way.
abstract final class OrbInvite {
  static const _inhaled = 900;
  static const _exhaled = 2400;
  static const _waves = [
    (at: 900, reach: OrbSize.waveReach, strength: 1.0),
    (at: 1250, reach: 30.0, strength: 0.5),
  ];

  /// The wave of an answer is this much stronger than the loop's own.
  static const answerStrength = 1.5;

  static double _ms(double t) => t * AppMotion.orbInvite.inMilliseconds;

  /// How far the orb has breathed in, 0–1.
  static double breath(double t) {
    final ms = _ms(t);
    if (ms < _inhaled) return Curves.easeInOutSine.transform(ms / _inhaled);
    if (ms >= _exhaled) return 0;
    return 1 -
        Curves.easeInOutSine.transform((ms - _inhaled) / (_exhaled - _inhaled));
  }

  /// The waves on their way.
  static List<OrbWave> waves(double t) {
    final ms = _ms(t);
    final end = AppMotion.orbInvite.inMilliseconds;
    return [
      for (final w in _waves)
        if (ms > w.at && ms < end)
          travel((ms - w.at) / (end - w.at), w.reach, w.strength),
    ];
  }

  /// The answer's wave, [p] (0–1) of the way through [AppMotion.orbAnswer].
  static OrbWave? answer(double p) =>
      p <= 0 || p >= 1 ? null : travel(p, OrbSize.waveReach, answerStrength);

  /// Out fast, then drifting; in over the first 15 %, then fading all the way.
  /// (Every light in the app travels like this: `LightRing`, `LightWave`.)
  static OrbWave travel(double p, double reach, double strength) {
    final rise = Curves.easeOut.transform((p / 0.15).clamp(0.0, 1.0));
    final left = 1 - p;
    return (
      reach: reach * Curves.easeOutQuad.transform(p),
      strength: strength * rise * left * math.sqrt(left),
    );
  }
}

/// What glows around the orb at one moment.
@immutable
class OrbLight {
  const OrbLight({
    this.haloReach = OrbSize.haloReach,
    this.haloStrength = 0,
    this.waves = const [],
  });

  /// The light around an orb that is inviting by [inviting] (0–1, easing in
  /// and out), [t] into its loop; hearing the learner by [hearing] (0–1),
  /// their voice at [level]; and [answer] (0–1) into an answer's wave. All
  /// of it at [glow] of its strength.
  factory OrbLight.at({
    double t = 0,
    double inviting = 0,
    double hearing = 0,
    double level = 0,
    double answer = 0,
    double glow = 1,
  }) {
    final breath = OrbInvite.breath(t);
    final shown = inviting + hearing;
    // Between the two, the halo is their mix; both start from the same rest.
    double mix(double breathing, double voiced) =>
        shown == 0 ? 0 : (inviting * breathing + hearing * voiced) / shown;
    final answering = OrbInvite.answer(answer);
    return OrbLight(
      haloReach:
          OrbSize.haloReach + mix(_breathReach * breath, _voiceReach * level),
      haloStrength:
          shown.clamp(0.0, 1.0) *
          glow *
          (_rest + (1 - _rest) * mix(breath, level)),
      waves: [
        for (final w in OrbInvite.waves(t))
          (reach: w.reach, strength: w.strength * inviting * glow),
        if (answering != null)
          (reach: answering.reach, strength: answering.strength * glow),
      ],
    );
  }

  /// How much further the halo reaches at the top of a breath, and at the
  /// learner's full voice.
  static const _breathReach = 8.0;
  static const _voiceReach = 24.0;

  /// The halo's share of its full strength at rest.
  static const _rest = 0.6;

  final double haloReach, haloStrength;
  final List<OrbWave> waves;

  /// How much of the light is left beside words, so they stay readable over
  /// it (contrast_test.dart): captions, and an error, whose red takes least.
  static const besideWords = 0.5;
  static const besideError = 0.25;

  /// Beside the warm-up's words once every tile is seen: a little brighter
  /// than [besideWords], as it says "ready"; its own line under it
  /// ("Los geht's") is in full ink (contrast_test.dart).
  static const ready = 0.75;

  /// The alpha of a full wave, and of the halo, at their strongest point.
  static const waveAlpha = 0.30;
  static const haloAlpha = 0.34;

  /// A wave from its centre (0) to its rim (1): a band with no outline, lit
  /// just inside the rim, fading slowly inwards and softly outwards.
  static double band(double x) {
    const inner = 0.5, crest = 0.86;
    if (x <= inner || x >= 1) return 0;
    final rising = x < crest;
    final v = rising ? (x - inner) / (crest - inner) : (1 - x) / (1 - crest);
    return _smooth(v);
  }

  /// The halo from its centre (0) to its rim (1): what reaches past the orb
  /// is brighter the bigger it grows.
  static double glow(double x) => x <= 0.5 ? 1 : _smooth((1 - x) / 0.5);

  static double _smooth(double v) {
    final x = v.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  /// How strongly all of it together tints the page [past] the orb's edge.
  double alphaAt(double past) {
    const r = OrbSize.diameter / 2;
    final at = r + past;
    var clear = 1 - haloAlpha * haloStrength * glow(at / (r + haloReach));
    for (final w in waves) {
      clear *= 1 - waveAlpha * w.strength * band(at / (r + w.reach));
    }
    return 1 - clear;
  }
}

/// Paints [OrbLight] around the orb, past its own box. Each shape is one
/// gradient, made once and scaled, so a frame costs a few circles: no blurs,
/// no rebuilds.
///
/// Nothing is painted under the orb, which is see-through while it thinks.
class OrbWavesPainter extends CustomPainter {
  OrbWavesPainter({
    required this.light,
    required this.orbScale,
    required this.color,
    super.repaint,
  });

  /// The light now, asked for on every paint.
  final ValueGetter<OrbLight> light;

  /// The orb's own scale now, for the place it leaves clear.
  final ValueGetter<double> orbScale;

  final Color color;

  static const _steps = 20;

  // Drawn at the strength of the strongest wave, and dimmed to each one's.
  late final _band = _gradient(
    OrbLight.band,
    OrbLight.waveAlpha * OrbInvite.answerStrength,
  );
  late final _glow = _gradient(OrbLight.glow, OrbLight.haloAlpha);

  ui.Gradient _gradient(double Function(double) profile, double peak) =>
      ui.Gradient.radial(
        Offset.zero,
        1,
        [
          for (var i = 0; i <= _steps; i++)
            color.withValues(alpha: peak * profile(i / _steps)),
        ],
        [for (var i = 0; i <= _steps; i++) i / _steps],
      );

  @override
  void paint(Canvas canvas, Size size) {
    final now = light();
    // Half a point in, so no gap shows around the orb's edge.
    final hole = OrbSize.diameter / 2 * orbScale() - 0.5;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2);
    _ring(canvas, _glow, hole, now.haloReach, now.haloStrength);
    for (final w in now.waves) {
      _ring(
        canvas,
        _band,
        hole,
        w.reach,
        w.strength / OrbInvite.answerStrength,
      );
    }
    canvas.restore();
  }

  void _ring(
    Canvas canvas,
    ui.Gradient shape,
    double hole,
    double reach,
    double share,
  ) {
    final radius = OrbSize.diameter / 2 + reach;
    // None of it yet, or all of it still under the orb.
    if (share <= 0 || hole >= radius) return;
    canvas
      ..save()
      ..scale(radius)
      ..drawDRRect(
        _circle(1),
        _circle(hole / radius),
        Paint()
          ..shader = shape
          ..color = Color.fromRGBO(0, 0, 0, share),
      )
      ..restore();
  }

  static RRect _circle(double radius) => RRect.fromRectXY(
    Rect.fromCircle(center: Offset.zero, radius: radius),
    radius,
    radius,
  );

  @override
  bool shouldRepaint(OrbWavesPainter oldDelegate) => oldDelegate.color != color;
}
