import 'package:flutter/painting.dart';

import '../tutor_stage.dart';

/// A tutor's silhouette, where the placement check's cards never go.
///
/// Rows of their artboard (400 × 584 units, one every [step]), each the span
/// their hair, ears, face, neck and shoulders take in any pose they may
/// strike while the cards are up: turned toward a card, nodding, tilting the
/// head, mouth open. Measured from renders of the Rive file, as drawn on the
/// page; re-measure after the face changes. The free room beside the jaw and
/// neck, above the shoulders, is where a card may float next to them.
class TutorOutline {
  const TutorOutline(this.rows);

  static const step = 4;

  /// The rows: (top, left, right), in artboard units.
  final List<(int, double, double)> rows;

  /// [rect] (on the page) stays [margin] clear of them.
  bool clear(Rect rect, StageGeometry stage, {double margin = 0}) {
    final unit = stage.unit;
    final top = (rect.top - margin - stage.figure.top) / unit;
    final bottom = (rect.bottom + margin - stage.figure.top) / unit;
    final left = (rect.left - margin - stage.figure.left) / unit;
    final right = (rect.right + margin - stage.figure.left) / unit;
    for (final (y, l, r) in rows) {
      if (y + step <= top || y >= bottom) continue;
      if (right > l && left < r) return false;
    }
    return true;
  }

  /// Their leftmost point on the page between [top] and [bottom] (page y),
  /// or null where they aren't.
  double? leftOf(double top, double bottom, StageGeometry stage) {
    double? edge;
    for (final (_, l, _) in _rowsBetween(top, bottom, stage)) {
      final x = stage.figure.left + l * stage.unit;
      if (edge == null || x < edge) edge = x;
    }
    return edge;
  }

  /// Their rightmost point on the page between [top] and [bottom].
  double? rightOf(double top, double bottom, StageGeometry stage) {
    double? edge;
    for (final (_, _, r) in _rowsBetween(top, bottom, stage)) {
      final x = stage.figure.left + r * stage.unit;
      if (edge == null || x > edge) edge = x;
    }
    return edge;
  }

  Iterable<(int, double, double)> _rowsBetween(
    double top,
    double bottom,
    StageGeometry stage,
  ) {
    final from = (top - stage.figure.top) / stage.unit;
    final to = (bottom - stage.figure.top) / stage.unit;
    return rows.where((row) => row.$1 + step > from && row.$1 < to);
  }
}
