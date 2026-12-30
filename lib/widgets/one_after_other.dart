import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';

/// One thing after the other in the same place: what was there fades out,
/// then what comes fades in, so two texts never lie on each other. It fills
/// its place, and so does its [child]; a new [Key] makes it a new thing.
class OneAfterOther extends StatelessWidget {
  const OneAfterOther({super.key, required this.child});

  final Widget child;

  static const _comes = Interval(0.5, 1, curve: AppMotion.curveEnter);
  static const _goes = Interval(0.5, 1, curve: AppMotion.curve);

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(AppMotion.standard),
    switchInCurve: _comes,
    switchOutCurve: _goes,
    layoutBuilder: (now, before) => Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [...before, ?now],
    ),
    child: child,
  );
}
