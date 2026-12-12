import 'dart:ui';

import '../tutor_stage.dart';

part 'nico_outline_rows.dart';

/// Nico's silhouette, where the placement check's cards never go (2026-12-10).
///
/// Rows of his artboard (400 × 584 units, one every [step]), each the span
/// his hair, ears, face, neck and shoulders take in any pose he may strike
/// while the cards are up: turned toward a card, nodding, tilting his head,
/// mouth open. Measured from renders of the Rive file
/// (`tools/face_check/placement_2026_12_10/outline.py`); re-measure after
/// the face changes. The free room beside his jaw and neck, above his
/// shoulders, is where a card may float next to him.
abstract final class NicoOutline {
  static const step = 4;

  /// The rows: (top, left, right), in artboard units.
  static List<(int, double, double)> get rows => _rows;

  /// [rect] (on the page) stays [margin] clear of him.
  static bool clear(Rect rect, StageGeometry stage, {double margin = 0}) {
    final unit = stage.unit;
    final top = (rect.top - margin - stage.figure.top) / unit;
    final bottom = (rect.bottom + margin - stage.figure.top) / unit;
    final left = (rect.left - margin - stage.figure.left) / unit;
    final right = (rect.right + margin - stage.figure.left) / unit;
    for (final (y, l, r) in _rows) {
      if (y + step <= top || y >= bottom) continue;
      if (right > l && left < r) return false;
    }
    return true;
  }

  /// The leftmost point of him on the page between [top] and [bottom] (page
  /// y), or null where he isn't.
  static double? leftOf(double top, double bottom, StageGeometry stage) {
    double? edge;
    for (final (y, l, _) in _rowsBetween(top, bottom, stage)) {
      final x = stage.figure.left + l * stage.unit;
      if (edge == null || x < edge) edge = x;
      assert(y >= 0);
    }
    return edge;
  }

  /// The rightmost point of him on the page between [top] and [bottom].
  static double? rightOf(double top, double bottom, StageGeometry stage) {
    double? edge;
    for (final (_, _, r) in _rowsBetween(top, bottom, stage)) {
      final x = stage.figure.left + r * stage.unit;
      if (edge == null || x > edge) edge = x;
    }
    return edge;
  }

  static Iterable<(int, double, double)> _rowsBetween(
    double top,
    double bottom,
    StageGeometry stage,
  ) {
    final from = (top - stage.figure.top) / stage.unit;
    final to = (bottom - stage.figure.top) / stage.unit;
    return _rows.where((row) => row.$1 + step > from && row.$1 < to);
  }
}
