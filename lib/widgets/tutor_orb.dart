import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../theme/tutor_colors.dart';
import 'orb_waves.dart';

/// The state of the lesson, carried by the orb.
enum OrbState {
  idle('Tap to start a lesson', Icons.mic_none_rounded),

  /// Asking for a tap on its own, with no words beside it.
  inviting('Tap to start talking with Nico', Icons.mic_rounded),
  listening('Listening', Icons.mic_rounded),

  /// Recording a take of the learner's own (Probe, 2026-12-18): a coral of
  /// its own and a stop sign, so it plainly shows it records and that a tap
  /// ends it. It moves with the voice as [listening] does. Only Probe has it.
  recording('Recording', Icons.stop_rounded),

  /// Resting until tomorrow (2026-12-18): the day's minutes are used up. The
  /// inviting green, pale and still: it asks for nothing, and stays the
  /// tutor page's own colour.
  resting("Today's minutes are used. They're back tomorrow.",
      Icons.mic_none_rounded),
  thinking('Tutor is thinking', Icons.more_horiz_rounded),
  speaking('Tutor is speaking', Icons.graphic_eq_rounded),

  /// In a call with the microphone off (2026-12-25): grey and still, nobody
  /// hears the learner. Only the tutor page has it.
  muted('Your microphone is off. Tap to turn it on', Icons.mic_off_rounded);

  const OrbState(this.label, this.icon);

  /// Shown as the status line and announced by screen readers.
  final String label;

  /// The state never relies on color alone: each has its own icon, except
  /// that [inviting] and [listening] share the mic. Those two differ in how
  /// they move (see [TutorOrb]); [recording] has its stop sign.
  final IconData icon;
}

/// The central tutor orb: one element that shows the state of the lesson.
///
/// The fill animates between states, and the orb moves where the learner's
/// part comes:
/// - **inviting**, it breathes by itself and sends soft waves of light
///   ([OrbInvite]), asking for a tap. A tap answers with a light haptic and
///   one brighter wave, as does an event on [ripples];
/// - **listening**, it moves with the learner's voice ([level]) and is still
///   while they're quiet: what moves by itself wants a tap, what moves with
///   you hears you. Without a [level] it pulses gently instead.
/// - **recording** (Probe's takes), it moves just as listening does, in its
///   own coral, its light too, with a stop sign.
/// - in a call ([stepsBack]) it is a little smaller while the tutor speaks or
///   thinks, and comes forward again when the turn is the learner's: whose
///   turn it is can be seen from the corner of an eye, without a word.
///
/// The light is painted past its own box, behind it, and takes no taps. Every
/// change eases. With the system "reduce motion" setting on, it changes color
/// instantly and is still; only a steady halo marks it as inviting.
class TutorOrb extends StatefulWidget {
  const TutorOrb({
    super.key,
    required this.state,
    this.label,
    this.onTap,
    this.level,
    this.ripples,
    this.glow = 1,
    this.attributedLabel,
    this.stepsBack = false,
    this.announces = true,
  });

  final OrbState state;

  /// What screen readers say for it; null for [state]'s own words.
  final String? label;

  /// The same in a language of its own (Probe's German, 2026-12-18); over
  /// [label] where given.
  final AttributedString? attributedLabel;
  final VoidCallback? onTap;

  /// The learner's voice, 0–1, while listening.
  final ValueListenable<double>? level;

  /// Each event sends one brighter wave out.
  final Stream<void>? ripples;

  /// How much of its light shows, 0–1: less beside words
  /// ([OrbLight.besideWords]). Its breath stays as it is.
  final double glow;

  /// Whether it steps back ([OrbSize.backScale]) while the tutor has the turn.
  final bool stepsBack;

  /// Whether a screen reader says each change of it. Not in a call, where it
  /// would talk into the conversation.
  final bool announces;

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
      OrbState.resting => (
        fill: tutor.successContainer,
        icon: tutor.onSuccessContainer,
      ),
      OrbState.inviting ||
      OrbState.listening => (fill: tutor.orbListening, icon: tutor.onSuccess),
      OrbState.recording => (
        fill: tutor.orbRecording,
        icon: tutor.onOrbRecording,
      ),
      // White on primary at 60 % is too faint in light mode, so the icon
      // uses the dark ink of the primary container instead.
      OrbState.thinking => (
        fill: tutor.orbThinking,
        icon: scheme.onPrimaryContainer,
      ),
      OrbState.speaking => (fill: tutor.orbSpeaking, icon: scheme.onPrimary),
      OrbState.muted => (fill: scheme.outline, icon: scheme.surface),
    };
  }

  @override
  State<TutorOrb> createState() => _TutorOrbState();
}

class _TutorOrbState extends State<TutorOrb> with TickerProviderStateMixin {
  /// The gentle pulse while listening with no [TutorOrb.level].
  late final _pulse = AnimationController(vsync: this);
  late final _pulseIn = CurvedAnimation(parent: _pulse, curve: AppMotion.curve);

  /// The inviting loop; runs for as long as any of it shows.
  late final _loop = AnimationController(
    vsync: this,
    duration: AppMotion.orbInvite,
  );

  /// How much of the invitation, and of hearing the learner, shows.
  late final _inviting = _presence();
  late final _hearing = _presence();
  late final _invitingIn = _eased(_inviting);
  late final _hearingIn = _eased(_hearing);

  /// How far it has stepped back.
  late final _back = AnimationController(
    vsync: this,
    duration: AppMotion.enter,
  );
  late final _backIn = CurvedAnimation(
    parent: _back,
    curve: AppMotion.settle,
    reverseCurve: AppMotion.settle.flipped,
  );

  /// How much of the light shows.
  late final _glow = AnimationController(vsync: this, value: widget.glow);

  /// The answer's wave.
  late final _answer = AnimationController(
    vsync: this,
    duration: AppMotion.orbAnswer,
  );

  AnimationController _presence() =>
      AnimationController(vsync: this, duration: AppMotion.standard);

  Animation<double> _eased(AnimationController c) =>
      CurvedAnimation(parent: c, curve: AppMotion.curve);

  StreamSubscription<void>? _ripples;

  /// How far a finger has pressed it in.
  late final _press = AnimationController(
    vsync: this,
    duration: AppMotion.quick,
  );
  late final _pressIn = _eased(_press);

  bool _pulsing = false;
  bool _placed = false;

  /// Its signs so far. A turn can come and go faster than a sign fades, and
  /// then two of the same kind fade at once: each has a key of its own.
  int _signs = 0;

  @override
  void initState() {
    super.initState();
    _inviting.addStatusListener((status) {
      // The next invitation starts its loop from the beginning.
      if (status.isDismissed) _loop.value = 0;
    });
    _listenRipples();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion(); // the reduce-motion setting may have changed
  }

  @override
  void didUpdateWidget(TutorOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ripples != widget.ripples) _listenRipples();
    if (oldWidget.state != widget.state) _signs++;
    if (oldWidget.state != widget.state ||
        oldWidget.level != widget.level ||
        oldWidget.stepsBack != widget.stepsBack) {
      _syncMotion();
    }
    if (oldWidget.glow != widget.glow) {
      _glow.animateTo(
        widget.glow,
        duration: context.motion(AppMotion.standard),
        curve: AppMotion.curve,
      );
    }
  }

  void _listenRipples() {
    _ripples?.cancel();
    _ripples = widget.ripples?.listen((_) => _sendWave());
  }

  void _syncMotion() {
    final inviting = widget.state == OrbState.inviting;
    // (Recording a take moves just as listening does.)
    final listening =
        widget.state == OrbState.listening ||
        widget.state == OrbState.recording;
    final hearing = listening && widget.level != null;
    final back =
        widget.stepsBack &&
        (widget.state == OrbState.speaking ||
            widget.state == OrbState.thinking);
    final still = context.reduceMotion;

    // It opens in its state; only a change of state eases.
    _show(_inviting, inviting, atOnce: still || !_placed);
    _show(_hearing, hearing, atOnce: still || !_placed);
    _show(_back, back, atOnce: still || !_placed);
    _placed = true;
    if (still) {
      _loop.value = 0;
      _answer.value = 0;
    } else if (inviting && !_loop.isAnimating) {
      _loop.repeat();
    }
    _syncPulse(listening && !hearing && !still);
  }

  void _show(AnimationController c, bool shown, {required bool atOnce}) {
    if (atOnce) {
      c.value = shown ? 1 : 0;
    } else {
      shown ? c.forward() : c.reverse();
    }
  }

  void _syncPulse(bool shouldPulse) {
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

  void _sendWave() {
    if (!context.reduceMotion) _answer.forward(from: 0);
  }

  void _pressed(bool down) {
    if (context.reduceMotion) {
      _press.value = down ? 1 : 0;
    } else {
      down ? _press.forward() : _press.reverse();
    }
  }

  void _tap() {
    if (widget.state == OrbState.inviting) {
      HapticFeedback.lightImpact();
      _sendWave();
    }
    widget.onTap!();
  }

  /// The learner's voice, as far as it moves the orb.
  double get _voice =>
      context.reduceMotion ? 0 : (widget.level?.value ?? 0).clamp(0.0, 1.0);

  /// The orb's size now: its breath, its pulse or the voice, and the finger.
  double get _scale =>
      (1 +
          (OrbSize.inviteScale - 1) *
              OrbInvite.breath(_loop.value) *
              _invitingIn.value +
          (OrbSize.pulseScale - 1) *
              (_pulseIn.value + _voice * _hearingIn.value)) *
      (1 - (1 - OrbSize.backScale) * _backIn.value) *
      (1 - (1 - OrbSize.pressedScale) * _pressIn.value);

  OrbLight get _light => OrbLight.at(
    t: _loop.value,
    inviting: _invitingIn.value,
    hearing: _hearingIn.value,
    level: _voice,
    answer: _answer.value,
    glow: _glow.value,
  );

  @override
  void dispose() {
    _ripples?.cancel();
    _pulse.dispose();
    _loop.dispose();
    _inviting.dispose();
    _hearing.dispose();
    _back.dispose();
    _glow.dispose();
    _answer.dispose();
    _press.dispose();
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
    final tappable = widget.onTap != null;
    final moving = Listenable.merge([
      _pulse,
      _loop,
      _inviting,
      _hearing,
      _back,
      _press,
      widget.level,
    ]);

    return Semantics(
      container: true,
      label: widget.attributedLabel == null
          ? widget.label ?? widget.state.label
          : null,
      attributedLabel: widget.attributedLabel,
      button: true,
      liveRegion: widget.announces,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: OrbWavesPainter(
            light: () => _light,
            orbScale: () => _scale,
            color: widget.state == OrbState.recording
                ? context.tutorColors.orbRecording
                : context.tutorColors.orbListening,
            repaint: Listenable.merge([moving, _glow, _answer]),
          ),
          child: AnimatedBuilder(
            animation: moving,
            builder: (context, orb) =>
                Transform.scale(scale: _scale, child: orb),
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
                  onTap: tappable ? _tap : null,
                  onTapDown: tappable ? (_) => _pressed(true) : null,
                  onTapUp: tappable ? (_) => _pressed(false) : null,
                  onTapCancel: tappable ? () => _pressed(false) : null,
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: context.motion(AppMotion.quick),
                      child: Icon(
                        widget.state.icon,
                        key: ValueKey(_signs),
                        size: OrbSize.iconSize,
                        color: colors.icon,
                      ),
                    ),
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
