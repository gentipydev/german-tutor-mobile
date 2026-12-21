import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../continue_button.dart';
import '../placement/placement_metrics.dart';
import '../spoken_language.dart';

/// Something to tap that gives a little under the finger, as the answer
/// cards do. What it is, its child draws (and says to a screen reader).
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.onTap, required this.child});

  /// Null: it takes no taps.
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _press(bool down) {
    if (_down == down) return;
    setState(() => _down = down);
    if (down) HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: widget.onTap == null ? null : (_) => _press(true),
    onPointerUp: (_) => _press(false),
    onPointerCancel: (_) => _press(false),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      excludeFromSemantics: true,
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: context.motion(AppMotion.quick),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    ),
  );
}

/// Changes one page of words for another (its [child], by its key): the one
/// leaves before the next comes, so their words never mix.
class OneThenNext extends StatelessWidget {
  const OneThenNext({super.key, required this.child});

  final Widget child;

  static const duration = Duration(milliseconds: 380);

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(duration),
    switchInCurve: const Interval(0.4, 1, curve: Curves.easeOut),
    switchOutCurve: const Interval(0.6, 1, curve: Curves.easeIn),
    layoutBuilder: (current, before) =>
        Stack(fit: StackFit.expand, children: [...before, ?current]),
    child: child,
  );
}

/// "Weiß nicht", the quiet way out of an exercise; gone once it's answered.
class UnsureButton extends StatelessWidget {
  const UnsureButton({super.key, required this.shown, required this.onPressed});

  final bool shown;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _Shown(
    shown: shown,
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: context.colors.onSurfaceVariant,
        minimumSize: const Size(0, PlacementMetrics.tapHeight),
      ),
      child: Semantics(
        attributedLabel: german(PlacementMetrics.unsureText),
        excludeSemantics: true,
        child: const Text(PlacementMetrics.unsureText),
      ),
    ),
  );
}

/// "Weiter" at the foot of an exercise, in a room of its own from the start:
/// there once there is something to go on from.
class WaitingButton extends StatelessWidget {
  const WaitingButton({
    super.key,
    required this.shown,
    required this.onPressed,
  });

  final bool shown;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.md, top: Space.xs),
    child: Center(
      child: _Shown(
        shown: shown,
        child: ContinueButton(onPressed: onPressed),
      ),
    ),
  );
}

/// The few words that say why, coming in where nothing else is by then.
class AnswerWords extends StatelessWidget {
  const AnswerWords({super.key, required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      excluding: !shown,
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: context.motion(const Duration(milliseconds: 600)),
        curve: const Interval(0.3, 1, curve: Curves.easeOut),
        child: Semantics(liveRegion: shown, child: child),
      ),
    ),
  );
}

class _Shown extends StatelessWidget {
  const _Shown({required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: shown ? 1 : 0,
    duration: context.motion(AppMotion.standard),
    child: IgnorePointer(
      ignoring: !shown,
      child: ExcludeSemantics(excluding: !shown, child: child),
    ),
  );
}
