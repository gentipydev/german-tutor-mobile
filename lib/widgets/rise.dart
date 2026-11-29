import 'package:flutter/widgets.dart';

/// Fades [child] in and lifts it [rise] px into place as [progress] runs
/// 0 → 1, optionally growing from [fromScale]. A negative [rise] brings it
/// down into place instead; run [progress] backwards (1 → 0) and the child
/// leaves the same way it would have come.
class Rise extends StatelessWidget {
  const Rise({
    super.key,
    required this.progress,
    required this.child,
    this.rise = 0,
    this.fromScale = 1,
  });

  final Animation<double> progress;
  final double rise;
  final double fromScale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: progress,
      child: AnimatedBuilder(
        animation: progress,
        child: child,
        builder: (context, child) {
          final left = 1 - progress.value;
          return Transform.translate(
            offset: Offset(0, rise * left),
            child: Transform.scale(
              scale: 1 - (1 - fromScale) * left,
              child: child,
            ),
          );
        },
      ),
    );
  }
}
