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
}
