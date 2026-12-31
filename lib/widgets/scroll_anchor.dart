import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Keeps a part of a list where it stands on the screen while what is above it
/// becomes shorter or longer: [hold] it right before the change. Without it
/// the list keeps its offset, and what the learner looks at jumps away.
///
/// The list needs its [physics]: they move it along within the same frame, so
/// nothing flickers.
class ScrollAnchor {
  /// The platform's own, but for the frame after a [hold].
  late final ScrollPhysics physics = _AnchoredPhysics(_moved);

  BuildContext? _part;
  double _top = 0;

  /// [part] stays where it is through the next frame.
  void hold(BuildContext part) {
    final top = _topOf(part);
    if (top == null) return;
    _part = part;
    _top = top;
    WidgetsBinding.instance.addPostFrameCallback((_) => _part = null);
  }

  /// How far what is held has moved in the layout that is going on.
  double _moved() {
    final part = _part;
    final top = part == null ? null : _topOf(part);
    return top == null ? 0 : top - _top;
  }

  static double? _topOf(BuildContext part) {
    final box = part.mounted ? part.findRenderObject() : null;
    if (box is! RenderBox) return null;
    final list = RenderAbstractViewport.maybeOf(box);
    return list == null
        ? null
        : box.localToGlobal(Offset.zero, ancestor: list).dy;
  }
}

class _AnchoredPhysics extends ScrollPhysics {
  const _AnchoredPhysics(this.moved, {super.parent});

  final ValueGetter<double> moved;

  @override
  _AnchoredPhysics applyTo(ScrollPhysics? ancestor) =>
      _AnchoredPhysics(moved, parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    final by = moved();
    if (by.abs() < 0.5) {
      return super.adjustPositionForNewDimensions(
        oldPosition: oldPosition,
        newPosition: newPosition,
        isScrolling: isScrolling,
        velocity: velocity,
      );
    }
    return (newPosition.pixels + by).clamp(
      newPosition.minScrollExtent,
      newPosition.maxScrollExtent,
    );
  }
}
