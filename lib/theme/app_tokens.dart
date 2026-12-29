import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Spacing on a 4-point grid. Use these instead of magic numbers.
abstract final class Space {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;
}

/// Corner radii.
abstract final class Radii {
  static const sm = Radius.circular(8);
  static const md = Radius.circular(16);
  static const lg = Radius.circular(28);
  static const full = Radius.circular(999);
}

/// How thick a line may be. A shape has one thin edge; a shape that says
/// something (picked, right, a gap to fill) has the same edge a hair firmer
/// and says it with its colour and its fill, never with a thick line
/// (2026-12-14).
abstract final class Hairline {
  /// Around a chip, a card, a button at rest.
  static const shape = 0.5;

  /// Around one that's picked, right, or waiting for a word.
  static const state = 0.75;
}

/// Motion. Named AppMotion to avoid clashing with Flutter's own
/// `Durations` and `Easing` classes. Wrap durations with
/// `context.motion(...)` so they respect the system "reduce motion" setting.
abstract final class AppMotion {
  static const quick = Duration(milliseconds: 150);
  static const standard = Duration(milliseconds: 300);
  static const orbPulse = Duration(milliseconds: 1400);

  /// One loop of the inviting orb: a breath, the waves it sends, a rest.
  static const orbInvite = Duration(milliseconds: 2800);

  /// The single brighter wave it answers with (a tap, or Nico's glance).
  static const orbAnswer = Duration(milliseconds: 1200);
  static const curve = Curves.easeInOutCubic;
  static const curveEnter = Curves.easeOutCubic;

  /// The first pages' one way to move (2026-12-14): settling into place like
  /// a spring that never overshoots, soft off the mark, with a long easy
  /// landing. Answers come in, cards glide and lines draw on it.
  static const Curve settle = SettleCurve();

  /// How an answer comes in: from [enterRise] lower and [enterScale] of its
  /// size, over [enter], each [enterStep] after the one before.
  static const enter = Duration(milliseconds: 420);
  static const enterStep = Duration(milliseconds: 45);
  static const enterRise = 10.0;
  static const enterScale = 0.96;

  /// A ring of light leaving something small (`LightRing`), and the wave that
  /// leaves from behind Nico across the page (`LightWave`).
  static const ring = Duration(milliseconds: 900);
  static const wave = Duration(milliseconds: 1500);
}

/// A critically damped spring as a curve: half way after a fifth of its time,
/// nine tenths after half, then easing home. (iOS calls it a smooth spring.)
class SettleCurve extends Curve {
  const SettleCurve() : _begins = 0;

  /// For what goes [speed] (pt/s) already, and has so much [way] to go now in so much
  /// [time]: it goes on as fast as it goes, and doesn't begin again. (Only not so fast
  /// that it would go too far; and what went the other way begins from rest.)
  SettleCurve.going(double speed, {required double way, required Duration time})
    : _begins = way == 0
          ? 0
          : (speed * time.inMicroseconds / Duration.microsecondsPerSecond / way)
                .clamp(0.0, _speed);

  /// How steep it is at its beginning.
  final double _begins;
  static const _speed = 8.0;

  double _spring(double t) =>
      1 - (1 + (_speed - _begins) * t) * math.exp(-_speed * t);

  @override
  double transformInternal(double t) => _spring(t) / _spring(1);
}

/// Size of the central tutor orb.
abstract final class OrbSize {
  // Compact: the character carries the lesson, the orb is the mic button.
  // Still well above the 48 dp minimum tap target.
  static const diameter = 88.0;
  static const minTapTarget = 48.0;
  static const iconSize = 40.0;

  /// Peak scale of the gentle listening pulse (1.0 = at rest).
  static const pulseScale = 1.06;

  /// Peak scale of the inviting breath.
  static const inviteScale = 1.08;

  /// Scale under a finger.
  static const pressedScale = 0.94;

  /// Scale while it isn't the learner's turn in a call: it steps back.
  static const backScale = 0.86;

  /// How far past the orb's edge its waves travel: out to twice its radius.
  static const waveReach = 44.0;

  /// How far past the edge the halo glows at rest.
  static const haloReach = 14.0;
}
