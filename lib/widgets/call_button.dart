import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../theme/tutor_colors.dart';
import 'answer_chip.dart';
import 'hub/hub_button.dart';
import 'spoken_language.dart';
import 'tutor_orb.dart';

/// A round button beside the orb during a call (2026-12-25): the app's glass,
/// its word under it. One on each side: a thumb reaches them, and the room
/// over and under the orb stays free.
class CallButton extends StatefulWidget {
  const CallButton({
    super.key,
    required this.icon,
    required this.label,
    required this.spoken,
    required this.onPressed,
  });

  /// The way out of the call, its handset in the app's coral. [help]: its
  /// English for a screen reader.
  factory CallButton.end({
    Key? key,
    required VoidCallback onPressed,
    bool help = false,
  }) => CallButton(
    key: key,
    icon: Builder(
      builder: (context) => Icon(
        Icons.call_end_rounded,
        size: iconSize,
        color: endInk(context.tutorColors),
      ),
    ),
    label: endLabel,
    spoken: help
        ? german(_endSpoken) + english(', end the conversation')
        : german(_endSpoken),
    onPressed: onPressed,
  );

  /// Drawn in [iconSize].
  final Widget icon;
  final String label;

  /// What a screen reader says for it.
  final AttributedString spoken;
  final VoidCallback onPressed;

  /// What the handset is drawn in, and the lifebelt.
  static Color endInk(TutorColors colors) => colors.orbRecording;
  static Color helpInk(ColorScheme colors) => colors.primary;

  static const endLabel = 'Beenden';
  static const _endSpoken = 'Gespräch beenden';

  /// The circle, and what is drawn in it.
  static const size = 56.0;
  static const iconSize = 26.0;

  /// The room of its word. It grows with the learner's text size only as far
  /// as both words still fit on the narrowest phone: the picture says it too.
  static const wide = 96.0;
  static const _largest = 1.5;

  /// How far the circle is from the page's side.
  static const edge = Space.lg;

  @override
  State<CallButton> createState() => _CallButtonState();
}

class _CallButtonState extends State<CallButton> {
  bool _pressed = false;

  void _press(bool down) => setState(() => _pressed = down);

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    attributedLabel: widget.spoken,
    excludeSemantics: true,
    onTap: widget.onPressed,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTapDown: (_) => _press(true),
      onTapUp: (_) => _press(false),
      onTapCancel: () => _press(false),
      onTap: () {
        unawaited(HapticFeedback.selectionClick());
        widget.onPressed();
      },
      child: SizedBox(
        width: CallButton.wide,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedScale(
              scale: _pressed ? OrbSize.pressedScale : 1,
              duration: context.motion(AppMotion.quick),
              curve: AppMotion.curve,
              child: _Glass(size: CallButton.size, child: widget.icon),
            ),
            const SizedBox(height: Space.xs),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: CallButton._largest,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.label,
                  maxLines: 1,
                  style: context.text.labelMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The microphone's switch along the top of a call, in the menu button's place
/// and form ([HubButton]). [off], it is filled as the orb is then.
class MicSwitch extends StatelessWidget {
  const MicSwitch({
    super.key,
    required this.off,
    required this.onPressed,
    this.help = false,
  });

  final bool off;
  final VoidCallback onPressed;

  /// Its English for a screen reader (A0–A1).
  final bool help;

  static const turnOff = 'Mikrofon ausschalten';
  static const turnOn = 'Mikrofon einschalten';

  @override
  Widget build(BuildContext context) {
    final label = off ? turnOn : turnOff;
    final muted = TutorOrb.colorsFor(
      OrbState.muted,
      context.colors,
      context.tutorColors,
    );
    return Semantics(
      container: true,
      button: true,
      attributedLabel: help
          ? german(label) +
                english(', turn the microphone ${off ? 'on' : 'off'}')
          : german(label),
      excludeSemantics: true,
      onTap: onPressed,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: InkResponse(
          onTap: () {
            unawaited(HapticFeedback.selectionClick());
            onPressed();
          },
          radius: OrbSize.minTapTarget / 2,
          child: SizedBox.square(
            dimension: OrbSize.minTapTarget,
            child: Center(
              child: _Glass(
                size: HubButton.size,
                fill: off ? muted.fill : null,
                child: Icon(
                  off ? Icons.mic_off_rounded : Icons.mic_rounded,
                  size: 20,
                  color: off ? muted.icon : context.colors.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A circle of the app's glass, or filled with [fill].
class _Glass extends StatelessWidget {
  const _Glass({required this.size, this.fill, required this.child});

  final double size;
  final Color? fill;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    return AnimatedContainer(
      duration: context.motion(AppMotion.quick),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fill ?? glass.fill,
        shape: BoxShape.circle,
        border: Border.all(color: fill ?? glass.edge, width: glass.edgeWidth),
      ),
      child: Center(child: child),
    );
  }
}
