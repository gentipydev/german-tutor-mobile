import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Around something that scrolls up and down: it fades out at the edges it goes
/// on behind, and only there.
class EdgeFade extends StatefulWidget {
  const EdgeFade({super.key, required this.child});

  final Widget child;

  /// Over how much of an edge.
  static const reach = 24.0;

  @override
  State<EdgeFade> createState() => _EdgeFadeState();
}

class _EdgeFadeState extends State<EdgeFade> {
  /// How much there is beyond the upper and the lower edge.
  final _hidden = ValueNotifier<(double, double)>((0, 0));

  @override
  void dispose() {
    _hidden.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NotificationListener<Notification>(
    onNotification: (now) {
      final metrics = switch (now) {
        ScrollMetricsNotification(:final metrics) ||
        ScrollUpdateNotification(:final metrics) => metrics,
        _ => null,
      };
      if (metrics != null) {
        _hidden.value = (metrics.extentBefore, metrics.extentAfter);
      }
      return false;
    },
    child: ValueListenableBuilder(
      valueListenable: _hidden,
      builder: (context, hidden, child) => ShaderMask(
        shaderCallback: (bounds) {
          final (before, after) = hidden;
          final reach = math.min(0.5, EdgeFade.reach / bounds.height);
          Color edge(double beyond) =>
              Color.fromRGBO(0, 0, 0, 1 - math.min(1, beyond / EdgeFade.reach));
          return LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              edge(before),
              const Color(0xFF000000),
              const Color(0xFF000000),
              edge(after),
            ],
            stops: [0, reach, 1 - reach, 1],
          ).createShader(bounds);
        },
        blendMode: BlendMode.dstIn,
        child: child,
      ),
      child: widget.child,
    ),
  );
}
