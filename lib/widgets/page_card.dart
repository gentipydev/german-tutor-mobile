import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'topics/topic_parts.dart' show solidGlass;

/// A card that rises over the tutor page's orb: what a conversation was
/// about (`RecapCard`), the question before the first one
/// (`VoiceConsentCard`). Its [head] and its [actions] stay in view; a [body]
/// that would make it taller than [maxHeight] scrolls between them.
class PageCard extends StatelessWidget {
  const PageCard({
    super.key,
    required this.head,
    required this.body,
    required this.actions,
    this.maxHeight = double.infinity,
  });

  final Widget head, body, actions;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    return _RiseIn(
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            constraints: BoxConstraints(maxHeight: maxHeight),
            decoration: ShapeDecoration(
              color: solidGlass(context),
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.all(Radii.lg),
                side: BorderSide(
                  color: context.colors.outlineVariant,
                  width: 0.75,
                ),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.sm,
              Space.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                head,
                Flexible(child: _Scrolls(child: body)),
                const SizedBox(height: Space.md),
                Padding(
                  padding: const EdgeInsets.only(right: Space.md),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: actions,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A long [child] scrolls; while it goes on below, it fades out at the edge.
class _Scrolls extends StatefulWidget {
  const _Scrolls({required this.child});

  final Widget child;

  @override
  State<_Scrolls> createState() => _ScrollsState();
}

class _ScrollsState extends State<_Scrolls> {
  static const _edge = 32.0;
  bool _more = false;

  bool _note(ScrollMetrics metrics) {
    final more = metrics.extentAfter > 1;
    if (more != _more) setState(() => _more = more);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final card = solidGlass(context);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) => _note(n.metrics),
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) => _note(n.metrics),
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(right: Space.md),
              child: widget.child,
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: _edge,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _more ? 1 : 0,
              duration: context.motion(AppMotion.standard),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [card.withValues(alpha: 0), card],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Comes up into its place, once, with the one settling curve.
class _RiseIn extends StatelessWidget {
  const _RiseIn({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: context.reduceMotion ? 1 : 0, end: 1),
    duration: context.motion(AppMotion.enter),
    curve: AppMotion.settle,
    builder: (context, t, child) => Opacity(
      opacity: t.clamp(0.0, 1.0),
      child: Transform.translate(offset: Offset(0, 16 * (1 - t)), child: child),
    ),
    child: child,
  );
}
