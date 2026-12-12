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

  /// How far past the orb's edge its waves travel: out to twice its radius.
  static const waveReach = 44.0;

  /// How far past the edge the halo glows at rest.
  static const haloReach = 14.0;
}
