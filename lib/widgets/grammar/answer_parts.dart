import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';

/// Something to tap that gives a little under the finger, as the answer
/// cards do. What it is, its child draws (and says to a screen reader).
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.onTap, required this.child});

  /// Null: it takes no taps.
  final VoidCallback? onTap;
  final Widget child;

  /// Its size under the finger.
  static const pressed = 0.97;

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
        scale: _down ? Pressable.pressed : 1,
        duration: context.motion(AppMotion.quick),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    ),
  );
}

/// Something small to tap, with the room a finger needs around it.
class CornerButton extends StatelessWidget {
  const CornerButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.toggled,
  });

  /// What a screen reader calls it.
  final AttributedString label;
  final VoidCallback onTap;
  final Widget child;

  /// It is on or off; null: it isn't that kind.
  final bool? toggled;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    toggled: toggled,
    attributedLabel: label,
    onTap: onTap,
    excludeSemantics: true,
    child: Pressable(
      onTap: onTap,
      child: SizedBox.square(
        dimension: OrbSize.minTapTarget,
        child: Center(child: child),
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
