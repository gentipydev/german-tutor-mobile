import 'dart:ui';

import '../tutor_stage.dart';
import 'tutor_outline.dart';

part 'nico_outline_rows.dart';

/// Nico's silhouette ([TutorOutline]), measured 2026-12-10
/// (`tools/face_check/placement_2026_12_10/outline.py`).
abstract final class NicoOutline {
  static const outline = TutorOutline(_rows);

  /// [TutorOutline.clear], of him.
  static bool clear(Rect rect, StageGeometry stage, {double margin = 0}) =>
      outline.clear(rect, stage, margin: margin);
}
