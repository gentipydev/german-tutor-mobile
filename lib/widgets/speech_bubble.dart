import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';

/// Words that are clearly Nico's: a small, calm bubble under him, its tail
/// pointing up at his mouth.
///
/// White on the light page (a lifted surface in dark mode), no edge, a faint
/// shadow. As wide as what it holds: give its words
/// `textWidthBasis: TextWidthBasis.longestLine` and they wrap within whatever
/// room it's given, and it hugs them.
///
/// [shown] fades it in and out (0 → gone, 1 → in place), growing it from
/// [fromScale] at its tail, as if from him. Whoever shows it drives that, so
/// it keeps their timing; it has no clock of its own.
class SpeechBubble extends StatelessWidget {
  const SpeechBubble({
    super.key,
    required this.child,
    this.shown = kAlwaysCompleteAnimation,
  });

  final Widget child;
  final Animation<double> shown;

  /// The tail, at the middle of its top edge.
  static const tailHeight = 9.0;
  static const tailWidth = 20.0;

  static const radius = 16.0;

  /// Around its words, under the tail.
  static const padding = EdgeInsets.fromLTRB(Space.md, 10, Space.md, 12);

  /// How small it is as it starts to come in.
  static const fromScale = 0.97;

  /// The fill: white, or in dark mode a surface a little above the page.
  static Color fillFor(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
      ? scheme.surfaceContainerHigh
      : scheme.surfaceContainerLowest;

  /// Its shadow (the placement check's sentence is on the same paper).
  static List<BoxShadow> shadowsFor(ColorScheme scheme) =>
      _shadows(scheme.brightness == Brightness.dark);

  static List<BoxShadow> _shadows(bool dark) => [
    // A soft shade, and a closer, fainter one that gives it an edge.
    BoxShadow(
      color: Colors.black.withValues(alpha: dark ? 0.28 : 0.06),
      blurRadius: 16,
      offset: const Offset(0, 3),
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: dark ? 0.2 : 0.035),
      blurRadius: 2,
      offset: const Offset(0, 0.5),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return FadeTransition(
      opacity: shown,
      child: AnimatedBuilder(
        animation: shown,
        builder: (context, child) => Transform.scale(
          scale: fromScale + (1 - fromScale) * shown.value,
          alignment: Alignment.topCenter,
          child: child,
        ),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: fillFor(scheme),
            shadows: shadowsFor(scheme),
            shape: const _BubbleShape(),
          ),
          child: Padding(
            padding: padding + const EdgeInsets.only(top: tailHeight),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A rounded box under a soft tail at the middle of its top edge; the tail's
/// tip is the top of the rect it's given.
class _BubbleShape extends ShapeBorder {
  const _BubbleShape({
    this.radius = SpeechBubble.radius,
    this.tailWidth = SpeechBubble.tailWidth,
    this.tailHeight = SpeechBubble.tailHeight,
  });

  final double radius, tailWidth, tailHeight;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.only(top: tailHeight);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final top = rect.top + tailHeight; // the box's own top edge
    final r = math.max(
      0.0,
      math.min(radius, math.min(rect.width, rect.bottom - top) / 2),
    );
    final cx = rect.center.dx;
    final half = math.min(tailWidth / 2, rect.width / 2 - r);
    final corner = Radius.circular(r);
    return Path()
      ..moveTo(rect.left + r, top)
      ..lineTo(cx - half, top)
      // Up to a rounded tip and down again, leaving the edge and meeting the
      // tip level, so neither end has a corner.
      ..cubicTo(cx - half * 0.45, top, cx - 2, rect.top, cx, rect.top)
      ..cubicTo(cx + 2, rect.top, cx + half * 0.45, top, cx + half, top)
      ..lineTo(rect.right - r, top)
      ..arcToPoint(Offset(rect.right, top + r), radius: corner)
      ..lineTo(rect.right, rect.bottom - r)
      ..arcToPoint(Offset(rect.right - r, rect.bottom), radius: corner)
      ..lineTo(rect.left + r, rect.bottom)
      ..arcToPoint(Offset(rect.left, rect.bottom - r), radius: corner)
      ..lineTo(rect.left, top + r)
      ..arcToPoint(Offset(rect.left + r, top), radius: corner)
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => _BubbleShape(
    radius: radius * t,
    tailWidth: tailWidth * t,
    tailHeight: tailHeight * t,
  );

  @override
  bool operator ==(Object other) =>
      other is _BubbleShape &&
      other.radius == radius &&
      other.tailWidth == tailWidth &&
      other.tailHeight == tailHeight;

  @override
  int get hashCode => Object.hash(radius, tailWidth, tailHeight);
}
