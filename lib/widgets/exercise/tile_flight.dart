import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// A tile on its way from where it was tapped into the sentence (2026-12-23):
/// off at once, as if the finger had pushed it, and easing home. Its word
/// grows on the way from the size it has on its key to the sentence's.
///
/// Pure geometry: who flies it says at which moment, and paints it. The
/// words of a rule's keys fly like this (`PressChange`); the exercises' tiles
/// will, once they can be dragged.
@immutable
class TileFlight {
  const TileFlight({required this.from, required this.to, this.scale = 1});

  /// Where its letters begin, their line's top left corner: on the key, and
  /// in the sentence.
  final Offset from, to;

  /// How large its letters are on the key, as a share of what they are in the
  /// sentence.
  final double scale;

  /// A word leans this far into a way to the side, half way there.
  static const lean = 3 * math.pi / 180;

  static double _out(double t) =>
      1 - math.pow(1 - t.clamp(0.0, 1.0), 3).toDouble();

  /// Where it is at [t] (0–1) of its way, how large, and how far it leans.
  /// (Up a little later than to the side: a shallow bow, not a ruler's line.)
  ({Offset at, double scale, double turn}) poseAt(double t) {
    final x = _out(t), y = _out(math.pow(t.clamp(0.0, 1.0), 1.12).toDouble());
    return (
      at: Offset(
        lerpDouble(from.dx, to.dx, x)!,
        lerpDouble(from.dy, to.dy, y)!,
      ),
      scale: lerpDouble(scale, 1, x)!,
      turn:
          lean *
          ((to.dx - from.dx) / 270).clamp(-1.0, 1.0) *
          math.sin(math.pi * t.clamp(0.0, 1.0)),
    );
  }
}
