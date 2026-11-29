import 'dart:async';

import 'package:flutter/material.dart';

import '../live/expression_director.dart';
import '../live/live_tutor_session.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/rise.dart';
import '../widgets/theme_toggle_button.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_orb.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';
import 'lesson_screen.dart';

/// Talking with Nico: he stands where the sign-in page left him
/// ([TutorStage]), with the mic orb and its hint under him and a toolbar
/// along the top.
///
/// Taking him over from the sign-in page ([presence]), the page changes
/// nothing on him: the same face in the same place, still smiling the
/// welcome's smile ([TutorPresence.handedOverMood]). Only the page's own
/// controls come in: the orb grows in, its hint follows, then the toolbar.
/// A moment later his smile relaxes on its own, and from then on the
/// conversation sets his face.
class LiveTutorScreen extends StatefulWidget {
  const LiveTutorScreen({super.key, this.onSignOut, this.presence});

  /// Shown as a button while no conversation is running.
  final Future<void> Function()? onSignOut;

  /// Nico, shared with the page that handed him over; null gives the page
  /// its own. The same one for the page's whole life.
  final TutorPresence? presence;

  @override
  State<LiveTutorScreen> createState() => _LiveTutorScreenState();
}

class _LiveTutorScreenState extends State<LiveTutorScreen>
    with SingleTickerProviderStateMixin {
  /// The controls' entrance, in ms after the page opens: the orb, the hint
  /// under it, then the toolbar.
  static const _enterMs = 700;

  /// How long the mood he's handed over in (the welcome's smile) stays once
  /// the page is up, before it relaxes into the conversation's. Long enough
  /// that the smile outlasts the controls coming in, so his face changes on
  /// its own, not with the page.
  static const _carryTime = Duration(milliseconds: 1000);

  late final TutorPresence _nico = widget.presence ?? TutorPresence();
  TutorLook get _look => _nico.look;

  final _director = ExpressionDirector();
  late final _session = LiveTutorSession(
    lipSync: _nico.lipSync,
    director: _director,
  );
  ConversationPhase _lastPhase = ConversationPhase.idle;

  late final _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _enterMs),
  );
  late final _orbIn = _span(0, 450);
  late final _hintIn = _span(100, 550);
  late final _barIn = _span(200, 700);
  bool _entered = false;

  /// The mood he came in with, while it lasts ([_carryTime]); then the
  /// director's.
  TutorMood? _carried;
  Timer? _carryTimer;

  Animation<double> _span(int fromMs, int toMs) => CurvedAnimation(
    parent: _enter,
    curve: Interval(
      fromMs / _enterMs,
      toMs / _enterMs,
      curve: AppMotion.curveEnter,
    ),
  );

  TutorMood get _mood => _carried ?? _director.mood;

  @override
  void initState() {
    super.initState();
    _director.addListener(_onDirector);
    _session.addListener(_onSession);
    _carried = _nico.handedOverMood;
    _nico.handedOverMood = null;
    if (_carried != null) {
      // Eyes on the learner while he smiles; idle glances once he lets go.
      _look.autoGlances = false;
      _carryTimer = Timer(_carryTime, _letGo);
    } else {
      _look.autoGlances = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _director.reduceMotion = context.reduceMotion;
    if (!_entered) {
      _entered = true;
      _enter.forward();
    }
    if (context.reduceMotion) _enter.value = 1;
  }

  /// The welcome's smile relaxes; the conversation has his face now.
  void _letGo() {
    _carryTimer?.cancel();
    if (_carried == null) return;
    setState(() => _carried = null);
    _syncGlances();
  }

  /// A conversation starting ends the welcome's smile at once.
  void _onSession() {
    if (_session.status != LiveStatus.offline) _letGo();
    setState(() {});
  }

  /// Eye contact while the learner talks; idle glances otherwise (never
  /// while thinking: that mood moves the eyes itself).
  void _onDirector() {
    final phase = _director.phase;
    if (phase != _lastPhase) {
      if (phase == ConversationPhase.listening) _look.reset();
      _lastPhase = phase;
      _syncGlances();
    }
    setState(() {});
  }

  void _syncGlances() {
    final phase = _director.phase;
    _look.autoGlances =
        _carried == null &&
        (phase == ConversationPhase.idle ||
            phase == ConversationPhase.speaking);
  }

  void _onOrb() {
    switch (_session.status) {
      case LiveStatus.offline || LiveStatus.error:
        _session.start();
      case LiveStatus.connecting:
        break;
      case LiveStatus.live:
        if (_session.tutorSpeaking) _session.interrupt();
    }
  }

  OrbState get _orb => switch (_session.status) {
    LiveStatus.offline || LiveStatus.error => OrbState.idle,
    LiveStatus.connecting => OrbState.thinking,
    LiveStatus.live => switch (_director.phase) {
      ConversationPhase.speaking => OrbState.speaking,
      ConversationPhase.thinking => OrbState.thinking,
      ConversationPhase.idle ||
      ConversationPhase.listening => OrbState.listening,
    },
  };

  String get _hint => switch (_session.status) {
    LiveStatus.offline => 'Tap the mic to start talking with Nico',
    LiveStatus.connecting => 'Connecting…',
    LiveStatus.error => 'Tap the mic to try again',
    LiveStatus.live => switch (_director.phase) {
      ConversationPhase.speaking => 'Tap to interrupt',
      ConversationPhase.thinking => 'Nico is thinking',
      ConversationPhase.listening => 'Listening…',
      ConversationPhase.idle => 'Your turn: just speak',
    },
  };

  @override
  void dispose() {
    _carryTimer?.cancel();
    _session.removeListener(_onSession);
    _director.removeListener(_onDirector);
    _session.dispose();
    _director.dispose();
    if (widget.presence == null) _nico.dispose();
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = _session.status == LiveStatus.live;
    return TutorStage(
      top: Rise(
        progress: _barIn,
        child: _TopBar(
          live: live,
          muted: _session.muted,
          onMute: () => _session.setMuted(!_session.muted),
          onStop: _session.stop,
          onSignOut: widget.onSignOut,
          onTour: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const LessonScreen())),
        ),
      ),
      nico: AmbientGlow(
        level: _session.glow,
        drift: _nico.glowDrift,
        child: TutorCharacter(
          key: _nico.face,
          talking: _director.talking,
          mood: _mood,
          gestures: _director.gestures,
          lipSync: _nico.lipSync,
          look: _look,
          followTouch: true,
          onTapReact: true,
        ),
      ),
      band: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Captions(
            tutor: _session.tutorCaption,
            student: _session.studentCaption,
          ),
          if (live) _LessonButtons(onEvent: _session.lessonEvent),
          const SizedBox(height: Space.sm),
          Rise(
            progress: _orbIn,
            rise: 12,
            fromScale: 0.85,
            child: TutorOrb(state: _orb, onTap: _onOrb),
          ),
          const SizedBox(height: Space.sm),
          Rise(
            progress: _hintIn,
            rise: 6,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: Text(
                _session.error ?? _hint,
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodyMedium?.copyWith(
                  color: _session.error != null
                      ? context.colors.error
                      : context.colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.md),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.live,
    required this.muted,
    required this.onMute,
    required this.onStop,
    required this.onTour,
    this.onSignOut,
  });

  final bool live, muted;
  final VoidCallback onMute, onStop, onTour;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Expression tour',
            onPressed: onTour,
            icon: const Icon(Icons.theater_comedy_outlined),
          ),
          const Spacer(),
          if (live) ...[
            IconButton(
              tooltip: muted ? 'Unmute microphone' : 'Mute microphone',
              onPressed: onMute,
              icon: Icon(muted ? Icons.mic_off_rounded : Icons.mic_rounded),
            ),
            IconButton(
              tooltip: 'End the conversation',
              onPressed: onStop,
              icon: const Icon(Icons.call_end_rounded),
            ),
          ],
          const ThemeToggleButton(),
          if (!live && onSignOut != null)
            IconButton(
              tooltip: 'Sign out',
              onPressed: onSignOut,
              icon: const Icon(Icons.logout_rounded),
            ),
        ],
      ),
    );
  }
}

class _Captions extends StatelessWidget {
  const _Captions({required this.tutor, required this.student});

  final String tutor, student;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: Column(
        children: [
          if (tutor.isNotEmpty)
            Text(
              tutor,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleMedium,
            ),
          if (student.isNotEmpty) ...[
            const SizedBox(height: Space.xs),
            Text(
              student,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodyMedium?.copyWith(
                fontStyle: FontStyle.italic,
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Stand-ins for the lesson engine's events, which outrank speech cues.
class _LessonButtons extends StatelessWidget {
  const _LessonButtons({required this.onEvent});

  final void Function(LessonEvent) onEvent;

  static const _labels = {
    LessonEvent.correct: 'Correct',
    LessonEvent.incorrect: 'Wrong',
    LessonEvent.newWord: 'New word',
    LessonEvent.hint: 'Hint',
    LessonEvent.complete: 'Done',
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: Space.xs,
        runSpacing: Space.xs,
        children: [
          for (final e in _labels.entries)
            ActionChip(
              label: Text(e.value),
              visualDensity: VisualDensity.compact,
              onPressed: () => onEvent(e.key),
            ),
        ],
      ),
    );
  }
}
