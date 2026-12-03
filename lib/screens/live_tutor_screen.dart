import 'dart:async';

import 'package:flutter/material.dart';

import '../live/expression_director.dart';
import '../live/live_tutor_session.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/orb_waves.dart';
import '../widgets/rise.dart';
import '../widgets/theme_toggle_button.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_orb.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';
import 'lesson_screen.dart';

/// Talking with Nico: he stands where the sign-in page left him
/// ([TutorStage]), with the mic orb under him and a toolbar along the top.
///
/// Taking him over from the sign-in page ([presence]), the page changes
/// nothing on him: the same face in the same place, still smiling the
/// welcome's smile ([TutorPresence.handedOverMood]). Only the page's own
/// controls come in: the orb grows in, then the toolbar. A moment later his
/// smile relaxes on its own, and from then on the conversation sets his face.
///
/// No words ask for the tap that starts a conversation: the orb does, by
/// itself ([OrbState.inviting]). If no tap comes for a while, Nico glances
/// down at it and it answers with a wave of light, a few times, further and
/// further apart. Words come under the orb once there is something to say
/// (connecting, whose turn it is, an error), in a line it always keeps free,
/// so neither it nor Nico moves for them.
class LiveTutorScreen extends StatefulWidget {
  const LiveTutorScreen({
    super.key,
    this.onSignOut,
    this.presence,
    this.beforeConnect,
  });

  /// Shown as a button while no conversation is running.
  final Future<void> Function()? onSignOut;

  /// Runs before each conversation connects (`LiveTutorSession`), e.g. to
  /// finish saving the onboarding answers it's personalised from.
  final Future<void> Function()? beforeConnect;

  /// Nico, shared with the page that handed him over; null gives the page
  /// its own. The same one for the page's whole life.
  final TutorPresence? presence;

  @override
  State<LiveTutorScreen> createState() => _LiveTutorScreenState();
}

class _LiveTutorScreenState extends State<LiveTutorScreen>
    with SingleTickerProviderStateMixin {
  /// The controls' entrance, in ms after the page opens: the orb, then the
  /// toolbar.
  static const _enterMs = 700;

  /// How long the mood he's handed over in (the welcome's smile) stays once
  /// the page is up, before it relaxes into the conversation's. Long enough
  /// that the smile outlasts the controls coming in, so his face changes on
  /// its own, not with the page.
  static const _carryTime = Duration(milliseconds: 1000);

  /// Nico glances at the orb when nothing has happened for this long: first
  /// after the page opens (or a conversation ends), then after each glance.
  static const _glanceWaits = [
    Duration(seconds: 5),
    Duration(seconds: 12),
    Duration(seconds: 25),
  ];

  /// How long a glance rests on the orb.
  static const _glanceDwell = Duration(milliseconds: 1000);

  /// How long into a glance the orb answers: his eyes have arrived.
  static const _glanceAnswer = Duration(milliseconds: 350);

  late final TutorPresence _nico = widget.presence ?? TutorPresence();
  TutorLook get _look => _nico.look;

  final _director = ExpressionDirector();
  late final _session = LiveTutorSession(
    lipSync: _nico.lipSync,
    director: _director,
    beforeConnect: widget.beforeConnect,
  );
  ConversationPhase _lastPhase = ConversationPhase.idle;

  late final _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _enterMs),
  );
  late final _orbIn = _span(0, 450);
  late final _barIn = _span(200, 700);
  bool _entered = false;

  /// The mood he came in with, while it lasts ([_carryTime]); then the
  /// director's.
  TutorMood? _carried;
  Timer? _carryTimer;

  /// Nico's glances at the orb, and its answers to them.
  final _orbKey = GlobalKey(debugLabel: 'orb');
  final _ripples = StreamController<void>.broadcast();
  Timer? _glanceTimer;
  Timer? _answerTimer;
  int _glances = 0;
  bool _wasInviting = false;

  bool get _inviting =>
      _session.status == LiveStatus.offline ||
      _session.status == LiveStatus.error;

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
    _syncInviting();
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
    _syncInviting();
    setState(() {});
  }

  /// He glances at the orb only while it invites: a conversation starting
  /// brings his eyes back, and its end starts the waits afresh.
  void _syncInviting() {
    if (_inviting == _wasInviting) return;
    _wasInviting = _inviting;
    _answerTimer?.cancel();
    if (_inviting) {
      _glances = 0;
      _awaitGlance();
    } else {
      _glanceTimer?.cancel();
      _look.release();
    }
  }

  /// Starts the wait for the next glance, or starts it over.
  void _awaitGlance() {
    _glanceTimer?.cancel();
    if (!_inviting || _glances >= _glanceWaits.length) return;
    _glanceTimer = Timer(_glanceWaits[_glances], _glanceAtOrb);
  }

  /// A touch anywhere has his attention: a glance lets go, and the wait for
  /// the next one starts over.
  void _touched() {
    if (!_inviting) return;
    _answerTimer?.cancel();
    _look.release();
    _awaitGlance();
  }

  /// Nico looks down at the orb, as he does at the sign-in buttons (no brow
  /// lift: his brows lower on a look down), and it answers.
  void _glanceAtOrb() {
    final app = WidgetsBinding.instance.lifecycleState;
    final seen =
        (ModalRoute.of(context)?.isCurrent ?? true) &&
        (app == null || app == AppLifecycleState.resumed);
    if (seen && _carried == null && !context.reduceMotion) {
      _glances++;
      _look.presentToward(
        _orbKey,
        faceKey: _nico.face,
        dwell: _glanceDwell,
        browLift: false,
      );
      _answerTimer = Timer(_glanceAnswer, () => _ripples.add(null));
    }
    _awaitGlance();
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
    // Waiting for the learner, the small shifts of his eyes sometimes go
    // the orb's way.
    if (phase == ConversationPhase.idle) {
      _look.interestIn(_orbKey, faceKey: _nico.face);
    } else {
      _look.interestIn(null);
    }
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
    LiveStatus.offline || LiveStatus.error => OrbState.inviting,
    LiveStatus.connecting => OrbState.thinking,
    LiveStatus.live => switch (_director.phase) {
      ConversationPhase.speaking => OrbState.speaking,
      ConversationPhase.thinking => OrbState.thinking,
      ConversationPhase.idle ||
      ConversationPhase.listening => OrbState.listening,
    },
  };

  /// The orb's light turns down beside words: an error under it, or the last
  /// conversation's captions over it.
  double get _orbGlow {
    if (_session.error != null) return OrbLight.besideError;
    final captions =
        _session.tutorCaption.isNotEmpty || _session.studentCaption.isNotEmpty;
    return _inviting && captions ? OrbLight.besideWords : 1;
  }

  /// What to say under the orb: nothing while it invites by itself.
  String get _hint => switch (_session.status) {
    LiveStatus.offline || LiveStatus.error => '',
    LiveStatus.connecting => 'Connecting…',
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
    _glanceTimer?.cancel();
    _answerTimer?.cancel();
    _ripples.close();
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
    return Listener(
      onPointerDown: (_) => _touched(),
      child: TutorStage(
        top: Rise(
          progress: _barIn,
          child: _TopBar(
            live: live,
            muted: _session.muted,
            onMute: () => _session.setMuted(!_session.muted),
            onStop: _session.stop,
            onSignOut: widget.onSignOut,
            onTour: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const LessonScreen()),
            ),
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
          // From the bottom up, so the orb is painted first and its light
          // passes behind every word near it.
          verticalDirection: VerticalDirection.up,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: Space.sm),
                Rise(
                  progress: _orbIn,
                  rise: 12,
                  fromScale: 0.85,
                  child: TutorOrb(
                    key: _orbKey,
                    state: _orb,
                    onTap: _onOrb,
                    level: _session.micLevel,
                    ripples: _ripples.stream,
                    glow: _orbGlow,
                  ),
                ),
                const SizedBox(height: Space.sm),
                _Hint(_session.error ?? _hint, error: _session.error != null),
                const SizedBox(height: Space.md),
              ],
            ),
            if (live) _LessonButtons(onEvent: _session.lessonEvent),
            _Captions(
              tutor: _session.tutorCaption,
              student: _session.studentCaption,
            ),
          ],
        ),
      ),
    );
  }
}

/// The line under the orb. Empty, it keeps its height; its words fade in and
/// out, in the room of the ones showing now.
class _Hint extends StatelessWidget {
  const _Hint(this.text, {required this.error});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: AnimatedSwitcher(
        duration: context.motion(AppMotion.standard),
        layoutBuilder: (current, previous) => Stack(
          clipBehavior: Clip.none,
          children: [
            for (final gone in previous)
              Positioned(top: 0, left: 0, right: 0, child: gone),
            SizedBox(width: double.infinity, child: current),
          ],
        ),
        child: Text(
          text,
          key: ValueKey(text),
          textAlign: TextAlign.center,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: context.text.bodyMedium?.copyWith(
            color: error
                ? context.colors.error
                : context.colors.onSurfaceVariant,
          ),
        ),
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
