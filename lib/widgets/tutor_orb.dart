import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../theme/tutor_colors.dart';

/// The state of the lesson, carried by the orb.
enum OrbState {
  idle('Tap to start a lesson', Icons.mic_none_rounded),
  listening('Listening', Icons.mic_rounded),
  thinking('Tutor is thinking', Icons.more_horiz_rounded),
  speaking('Tutor is speaking', Icons.graphic_eq_rounded);

  const OrbState(this.label, this.icon);

  /// Shown as the status line and announced by screen readers.
  final String label;

  /// Each state has its own icon, so the state never relies on color alone.
  final IconData icon;
}

/// The central tutor orb: one element that shows the state of the lesson.
///
/// The fill animates between states, and the orb pulses gently while the
/// student speaks. With the system "reduce motion" setting on, it changes
/// color instantly and doesn't pulse.
class TutorOrb extends StatefulWidget {
  const TutorOrb({super.key, required this.state, this.onTap});

  final OrbState state;
  final VoidCallback? onTap;

  /// Fill and icon color for [state]. The fill comes from the orb tokens in
  /// [TutorColors]; the icon uses the matching existing on-role.
  /// Public so the contrast test checks exactly what the orb paints.
  static ({Color fill, Color icon}) colorsFor(
    OrbState state,
    ColorScheme scheme,
    TutorColors tutor,
  ) {
    return switch (state) {
      OrbState.idle => (fill: tutor.orbIdle, icon: scheme.onPrimaryContainer),
      OrbState.listening => (fill: tutor.orbListening, icon: tutor.onSuccess),
      // White on primary at 60 % is too faint in light mode, so the icon
      // uses the dark ink of the primary container instead.
      OrbState.thinking => (
        fill: tutor.orbThinking,
        icon: scheme.onPrimaryContainer,
      ),
      OrbState.speaking => (fill: tutor.orbSpeaking, icon: scheme.onPrimary),
    };
  }

  @override
  State<TutorOrb> createState() => _TutorOrbState();
}

class _TutorOrbState extends State<TutorOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this);
  late final Animation<double> _scale = Tween<double>(
    begin: 1,
    end: OrbSize.pulseScale,
  ).animate(CurvedAnimation(parent: _pulse, curve: AppMotion.curve));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse(); // the reduce-motion setting may have changed
  }

  @override
  void didUpdateWidget(TutorOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) _syncPulse();
  }

  bool _pulsing = false;

  void _syncPulse() {
    final shouldPulse =
        widget.state == OrbState.listening && !context.reduceMotion;
    if (shouldPulse == _pulsing) return;
    _pulsing = shouldPulse;

    if (shouldPulse) {
      // One full in-and-out breath takes AppMotion.orbPulse.
      _pulse.repeat(reverse: true, period: AppMotion.orbPulse ~/ 2);
    } else if (context.reduceMotion) {
      _pulse.value = 0;
    } else {
      // Settle back to rest instead of snapping.
      _pulse.animateBack(0, duration: AppMotion.quick, curve: AppMotion.curve);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = TutorOrb.colorsFor(
      widget.state,
      context.colors,
      context.tutorColors,
    );
    const shape = CircleBorder();

    return Semantics(
      container: true,
      label: widget.state.label,
      button: true,
      liveRegion: true,
      child: ScaleTransition(
        scale: _scale,
        child: AnimatedContainer(
          duration: context.motion(AppMotion.standard),
          curve: AppMotion.curve,
          width: OrbSize.diameter,
          height: OrbSize.diameter,
          decoration: ShapeDecoration(color: colors.fill, shape: shape),
          child: Material(
            type: MaterialType.transparency,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: shape,
              onTap: widget.onTap,
              child: Center(
                child: AnimatedSwitcher(
                  duration: context.motion(AppMotion.quick),
                  child: Icon(
                    widget.state.icon,
                    key: ValueKey(widget.state),
                    size: OrbSize.iconSize,
                    color: colors.icon,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
