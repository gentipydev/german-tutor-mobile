import 'dart:math' as math;
import 'dart:ui';

import '../tutor_stage.dart';
import 'nico_outline.dart';

/// The way of a progress dot between the top of the page and the band under
/// Nico: out around the side of his head and shoulders, never over his face
/// (2026-12-10; a dot used to cross his chin, nose and forehead).
///
/// From [from] to [to] in the stage's field. Where the straight way passes
/// his height, it goes out to his [left] or right side first ([margin]
/// clear of the widest he gets on the way, [NicoOutline]), down (or up)
/// beside him, and in again, the corners rounded.
class DotPath {
  DotPath(
    this.from,
    this.to,
    StageGeometry stage, {
    required this.left,
    this.margin = 14,
  }) {
    final rows = NicoOutline.rows;
    final headTop = stage.figure.top + rows.first.$1 * stage.unit;
    final feet =
        stage.figure.top + (rows.last.$1 + NicoOutline.step) * stage.unit;
    final top = math.max(math.min(from.dy, to.dy), headTop);
    final bottom = math.min(math.max(from.dy, to.dy), feet);
    final path = Path()..moveTo(from.dx, from.dy);
    if (top >= bottom) {
      path.lineTo(to.dx, to.dy);
    } else {
      final edge = left
          ? NicoOutline.leftOf(top, bottom, stage)
          : NicoOutline.rightOf(top, bottom, stage);
      final beside = edge == null
          ? (from.dx + to.dx) / 2
          : left
          ? math.max(edgeKeep, edge - margin)
          : math.min(stage.size.width - edgeKeep, edge + margin);
      final down = from.dy < to.dy;
      // Not higher than the trip's own top, nor lower than its bottom.
      final above = Offset(
        beside,
        math.max(top - lead, math.min(from.dy, to.dy)),
      );
      final below = Offset(
        beside,
        math.min(bottom + lead, math.max(from.dy, to.dy)),
      );
      final first = down ? above : below;
      final second = down ? below : above;
      // Straight beside him, each turn rounded within [lead] of its corner,
      // so no curve cuts in over his hair or his shoulders.
      void turn(Offset before, Offset corner, Offset after) {
        Offset toward(Offset other) {
          final leg = other - corner;
          final length = leg.distance;
          if (length == 0) return corner;
          return corner + leg / length * math.min(lead, length / 2);
        }

        final a = toward(before), b = toward(after);
        path
          ..lineTo(a.dx, a.dy)
          ..quadraticBezierTo(corner.dx, corner.dy, b.dx, b.dy);
      }

      turn(from, first, second);
      turn(first, second, to);
      path.lineTo(to.dx, to.dy);
    }
    _metric = path.computeMetrics().first;
  }

  /// A dot keeps this far from the page's sides.
  static const edgeKeep = 10.0;

  /// It turns this far above his head and under his shoulders, and rounds
  /// its turns within as much.
  static const lead = 24.0;

  final Offset from, to;
  final bool left;
  final double margin;
  late final PathMetric _metric;

  double get length => _metric.length;

  /// The point [t] (0 → 1) of the way along.
  Offset at(double t) =>
      _metric.getTangentForOffset(_metric.length * t.clamp(0.0, 1.0))!.position;
}
