import 'package:flutter/material.dart';

import 'rule_flight.dart';

/// A page over the page before it ([GrownPage]): on its way out of a row of
/// that page, there, or on its way back into it.
class PageLayer {
  PageLayer(
    TickerProvider vsync, {
    AnimationBehavior behavior = AnimationBehavior.normal,
  }) : flight = AnimationController(
         vsync: vsync,
         duration: RuleFlight.opens,
         reverseDuration: RuleFlight.closes,
         animationBehavior: behavior,
       );

  /// How far it has come out of its row, in its own time.
  final AnimationController flight;

  /// The row; null: it doesn't move.
  GlobalKey? from;

  /// It has arrived; it is on its way back.
  bool landed = true, closing = false;

  bool get moving => !landed || closing;

  /// How far it has grown out of its row, eased: 1 at rest.
  double get grown =>
      moving ? RuleFlight.eased(flight.value, closing: closing) : 1;

  /// It goes back from where it is now, also in the middle of its way out.
  void turnBack() {
    final here = grown;
    closing = true;
    if (landed) return;
    // (Both ways are eased their own way: the time at which the way back is
    // where it is now.)
    var from = 0.0, to = 1.0;
    for (var i = 0; i < 20; i++) {
      final half = (from + to) / 2;
      if (RuleFlight.eased(half, closing: true) < here) {
        from = half;
      } else {
        to = half;
      }
    }
    flight.value = to;
  }

  void rest() {
    from = null;
    landed = true;
    closing = false;
  }
}

/// A page with another one [open] over it: it takes no tap and isn't read, and
/// once it is [covered] it isn't drawn either. It keeps its place.
class PageBehind extends StatelessWidget {
  const PageBehind({
    super.key,
    required this.open,
    required this.covered,
    required this.child,
  });

  final bool open, covered;
  final Widget child;

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: covered,
    child: TickerMode(
      enabled: !open,
      child: IgnorePointer(
        ignoring: open,
        child: ExcludeSemantics(excluding: open, child: child),
      ),
    ),
  );
}

/// The box all of a screen's pages stand in: where something is in it, and
/// where it is on the screen.
extension PageArea on GlobalKey {
  /// Where [key]'s box is, from this one's top left corner; null: it isn't
  /// there.
  Rect? rectOf(GlobalKey? key) {
    final box = key?.currentContext?.findRenderObject();
    final area = currentContext?.findRenderObject();
    if (box is! RenderBox || area is! RenderBox) return null;
    if (!box.attached || !box.hasSize || !area.attached) return null;
    return box.localToGlobal(Offset.zero, ancestor: area) & box.size;
  }

  /// Where its top left corner is on the screen.
  Offset get corner => switch (currentContext?.findRenderObject()) {
    final RenderBox area when area.attached => area.localToGlobal(Offset.zero),
    _ => Offset.zero,
  };
}
