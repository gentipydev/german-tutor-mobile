import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../live/expression_director.dart';
import '../live/live_tutor_session.dart';
import '../live/mic_access.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../tutors/tutor.dart';
import '../tutors/tutor_texts.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/app_toast.dart';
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
/// itself ([OrbState.inviting]). A tap while the microphone isn't allowed
/// doesn't bring the system's question cold: the page clears itself away
/// and hands Nico to the mic page ([onMicNeeded]), where he asks for it
/// himself; back from there with the mic allowed, the conversation starts
/// by itself ([startOnOpen]). If no tap comes for a while, Nico glances
/// down at it and it answers with a wave of light, a few times, further and
/// further apart. Words come under the orb once there is something to say
/// (connecting, whose turn it is, an error), in a line it always keeps free,
/// so neither it nor Nico moves for them.
///
/// A conversation that can't start (the backend down, no microphone, a
/// sign-in that ran out) says so in a toast from the top, as the sign-in
/// page does, and Nico looks reassuring for a moment; the orb is ready for
/// another try at once.
///
/// Signing out shows at once, in the place it was asked for: the button
/// turns into a small spinning ring, the other controls dim and stop taking
/// taps, the orb goes quiet, "Signing out…" comes under it, and Nico gives
/// a calm nod. The page stays like that until [onSignOut] is done.
///
/// The notebook (a book in the toolbar, while no conversation runs) takes
/// Nico on as the pages before hand him here: this page clears its own
/// words first (the last conversation's captions, a line under the orb),
/// so the room they took closes and he is back in his place, then its
/// controls leave, then [onNotebook] switches pages with him as he is.
class LiveTutorScreen extends StatefulWidget {
  const LiveTutorScreen({
    super.key,
    this.onSignOut,
    this.presence,
    this.beforeConnect,
    this.onNotebook,
    this.onSwitchTutor,
    this.onMicNeeded,
    this.micAccess,
    this.startOnOpen = false,
    this.session,
  });

  /// Shown as a button while no conversation is running. The page shows
  /// that signing out is under way until the future completes.
  final Future<void> Function()? onSignOut;

  /// Runs before each conversation connects (`LiveTutorSession`), e.g. to
  /// finish saving the onboarding answers it's personalised from.
  final Future<void> Function()? beforeConnect;

  /// Nico, shared with the page that handed him over; null gives the page
  /// its own. The same one for the page's whole life.
  final TutorPresence? presence;

  /// Opens the notebook, once this page has cleared itself away and handed
  /// Nico over ([TutorPresence.handedOverMood]); false if it couldn't, and
  /// the page comes back. Null: no notebook button.
  final bool Function()? onNotebook;

  /// Opens the carousel to choose another tutor ("Tutor wechseln"), once this
  /// page has cleared itself away and handed Nico over, as for the notebook;
  /// false if it couldn't, and the page comes back. Null: no such button.
  final bool Function()? onSwitchTutor;

  /// Opens the mic page, once this page has cleared itself away and handed
  /// Nico over, as for the notebook; false if it couldn't, and the page
  /// comes back. Null: a tap on the orb starts the conversation whatever the
  /// mic's permission, and the session asks for it.
  final bool Function()? onMicNeeded;

  /// The microphone's permission, read when the orb is tapped (with
  /// [onMicNeeded]); null is the device's ([MicAccess.platform]).
  final MicAccess? micAccess;

  /// Start the conversation by itself, once the page is in and Nico's face
  /// has let go of the one he came with ([_carryTime]): the learner tapped
  /// the orb to talk, went to the mic page, and the mic is allowed now.
  final bool startOnOpen;

  /// Tests only: makes the conversation the page talks through, so a test
  /// can set its status and captions. Null: the page makes its own.
  @visibleForTesting
  final LiveTutorSession Function(
    TutorLipSync lipSync,
    ExpressionDirector director,
  )?
  session;

  @override
  State<LiveTutorScreen> createState() => _LiveTutorScreenState();
}

class _LiveTutorScreenState extends State<LiveTutorScreen>
    with TickerProviderStateMixin {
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

  /// Leaving for the notebook: the page's words fade, then the room they
  /// took under him closes, then the controls leave.
  static const _wordsFade = Duration(milliseconds: 150);
  static const _wordsClose = Duration(milliseconds: 300);
  static const _controlsLeave = Duration(milliseconds: 350);

  /// Proud closes his eyes for a while by its own sequence: handed over in
  /// it (from the notebook), he keeps it that long, so no other mood comes
  /// while his lids are still closing and opening.
  static const _proudCarry = Duration(milliseconds: 2600);

  late final TutorPresence _nico = widget.presence ?? TutorPresence();
  Tutor get _tutor => _nico.tutor;
  TutorLook get _look => _nico.look;

  final _director = ExpressionDirector();
  late final _session =
      widget.session?.call(_nico.lipSync, _director) ??
      LiveTutorSession(
        lipSync: _nico.lipSync,
        director: _director,
        tutor: _tutor.id,
        vowels: _tutor.voice.vowels,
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

  /// Signing out is under way ([_signOut]).
  bool _signingOut = false;

  /// The orb was tapped and the mic's permission is being read: further
  /// taps wait for it.
  late final MicAccess _mic = widget.micAccess ?? MicAccess.platform;
  bool _checkingMic = false;

  /// The conversation the page starts by itself ([LiveTutorScreen.startOnOpen]).
  Timer? _startTimer;
  bool _autoStarted = false;

  /// Leaving for the notebook ([_leaveForNotebook]): nothing on the page
  /// takes taps, and his face holds its blinks for the switch. The page's
  /// words fade ([_wordsFading]), then the room they took closes
  /// ([_wordsRoom], 1 → 0), then they're gone ([_wordsGone]).
  bool _exiting = false, _wordsFading = false, _wordsGone = false;
  late final _wordsRoom = AnimationController(
    vsync: this,
    duration: _wordsClose,
    value: 1,
  );

  /// A start that failed: its toast, and Nico's reassuring look for
  /// [_comfortTime] ([_comfort]).
  static const _comfortTime = Duration(seconds: 3);
  ToastHandle? _toast;
  TutorMood? _comfort;
  Timer? _comfortTimer;
  LiveStatus _lastStatus = LiveStatus.offline;

  bool get _inviting =>
      !_signingOut &&
      !_exiting &&
      (_session.status == LiveStatus.offline ||
          _session.status == LiveStatus.error);

  Animation<double> _span(int fromMs, int toMs) => CurvedAnimation(
    parent: _enter,
    curve: Interval(
      fromMs / _enterMs,
      toMs / _enterMs,
      curve: AppMotion.curveEnter,
    ),
  );

  TutorMood get _mood => _carried ?? _comfort ?? _director.mood;

  @override
  void initState() {
    super.initState();
    _director.addListener(_onDirector);
    _session.addListener(_onSession);
    _carried = _nico.handedOverMood;
    _nico.handedOverMood = null;
    // The sign-in and onboarding pages move his look as the Lesson demo
    // does; this page keeps the motion it has (2026-12-08).
    _look.natural = false;
    if (_carried != null) {
      // Eyes on the learner while he smiles; idle glances once he lets go.
      _look.autoGlances = false;
      _carryTimer = Timer(
        _carried == TutorMood.proud ? _proudCarry : _carryTime,
        _letGo,
      );
    } else {
      _look.autoGlances = true;
    }
    if (widget.startOnOpen) {
      // Once the page is in and his face has let go of the one he came
      // with: nothing on him changes with the switch.
      _startTimer = Timer(
        _carried == TutorMood.proud ? _proudCarry : _carryTime,
        () {
          if (!mounted) return;
          _letGo();
          if (!_inviting) return;
          _autoStarted = true;
          _clearFailure();
          _session.start();
        },
      );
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
    if (context.reduceMotion && !_exiting) _enter.value = 1;
  }

  /// The welcome's smile relaxes; the conversation has his face now.
  void _letGo() {
    _carryTimer?.cancel();
    if (_carried == null || _exiting) return;
    setState(() => _carried = null);
    _syncGlances();
  }

  /// A conversation starting ends the welcome's smile at once.
  void _onSession() {
    final status = _session.status;
    if (status != LiveStatus.offline) _letGo();
    if (status != _lastStatus) {
      _lastStatus = status;
      final problem = _session.problem;
      if (status == LiveStatus.error && problem != null) {
        _couldNotStart(problem);
      }
    }
    _syncInviting();
    setState(() {});
  }

  /// A conversation couldn't start: a toast says why, in words for the
  /// learner (the details go to the debug log), and Nico looks reassuring.
  void _couldNotStart(LiveProblem problem) {
    // No mic after all (turned off since it was read): Nico asks for it on
    // the mic page, unless he has just come back from there.
    final micNeeded = widget.onMicNeeded;
    if (problem == LiveProblem.microphone &&
        micNeeded != null &&
        !_autoStarted) {
      unawaited(_leaveFor(micNeeded));
      return;
    }
    final (title, message) = switch (problem) {
      LiveProblem.unreachable => ('Hoppla!', _tutor.unreachable),
      LiveProblem.microphone => ('Microphone needed', _tutor.micToTalk),
      LiveProblem.signIn => (
        'Hoppla!',
        'Your sign-in has run out. Please sign out and in again.',
      ),
    };
    _toast = showToast(
      context,
      tone: ToastTone.error,
      title: title,
      message: message,
    );
    _comfortTimer?.cancel();
    _comfort = TutorMood.reassuring;
    _comfortTimer = Timer(_comfortTime, () {
      if (mounted) setState(() => _comfort = null);
    });
  }

  /// A new try: the last one's toast and look go.
  void _clearFailure() {
    _toast?.dismiss();
    _toast = null;
    _comfortTimer?.cancel();
    _comfort = null;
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
    if (_exiting) return;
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
    if (_exiting || _checkingMic) return;
    switch (_session.status) {
      case LiveStatus.offline || LiveStatus.error:
        _clearFailure();
        if (widget.onMicNeeded == null) {
          _session.start();
        } else {
          unawaited(_startIfMic());
        }
      case LiveStatus.connecting:
        break;
      case LiveStatus.live:
        if (_session.tutorSpeaking) _session.interrupt();
    }
  }

  /// The orb was tapped: with the mic allowed, the conversation starts;
  /// without it, the page hands Nico to the mic page.
  Future<void> _startIfMic() async {
    _checkingMic = true;
    final MicPermission permission;
    try {
      permission = await _mic.status();
    } finally {
      _checkingMic = false;
    }
    if (!mounted || !_inviting) return;
    if (permission == MicPermission.granted) {
      _session.start();
    } else {
      await _leaveFor(widget.onMicNeeded!);
    }
  }

  /// The learner signs out: everything on the page says it's under way
  /// until [LiveTutorScreen.onSignOut] is done (see the class doc).
  Future<void> _signOut() async {
    final signOut = widget.onSignOut;
    if (signOut == null || _signingOut || _exiting) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _signingOut = true);
    _syncInviting();
    _director.farewell();
    try {
      await signOut();
    } finally {
      // Normally the page is gone by now; if it isn't, it comes back.
      if (mounted) {
        setState(() => _signingOut = false);
        _syncInviting();
      }
    }
  }

  /// Whether the notebook button shows: no conversation running or
  /// starting.
  bool get _notebookOffered =>
      widget.onNotebook != null &&
      (_session.status == LiveStatus.offline ||
          _session.status == LiveStatus.error);

  /// The page clears itself away for the notebook and hands Nico over (see
  /// the class doc). Nothing on it moves him: his face turns calm and holds
  /// its blinks for the switch (`TutorCharacter.handingOver`), his eyes
  /// come back to the learner, and the room the page's words took under
  /// him closes before the switch, so he is in his place on both pages.
  Future<void> _leaveForNotebook() async {
    if (widget.onNotebook case final open?) await _leaveFor(open);
  }

  /// The page clears itself away and [open] switches pages with Nico as he
  /// is: the notebook, or the mic page.
  Future<void> _leaveFor(bool Function() open) async {
    if (_exiting || !_inviting) return;
    final words =
        _session.tutorCaption.isNotEmpty ||
        _session.studentCaption.isNotEmpty ||
        _shownError != null;
    setState(() => _exiting = true);
    _carryTimer?.cancel();
    _glanceTimer?.cancel();
    _answerTimer?.cancel();
    _comfortTimer?.cancel();
    _toast?.dismiss();
    _toast = null;
    _look
      ..autoGlances = false
      ..tapped(duration: Duration.zero)
      ..interestIn(null)
      ..release();
    final still = context.reduceMotion;
    if (words) {
      setState(() => _wordsFading = true);
      if (still) {
        _wordsRoom.value = 0;
      } else {
        await Future<void>.delayed(_wordsFade);
        if (!mounted) return;
        try {
          await _wordsRoom.animateTo(0, curve: AppMotion.curve).orCancel;
        } on TickerCanceled {
          return;
        }
      }
      if (!mounted) return;
      setState(() => _wordsGone = true);
    }
    // A call the server ended is still being torn down for a moment: its
    // light under him fades out before the switch, as on the next page.
    for (var i = 0; i < 20 && _session.glow.value > 0.001; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (!mounted) return;
    }
    if (still) {
      _enter.value = 0;
    } else {
      try {
        await _enter
            .animateBack(0, duration: _controlsLeave, curve: AppMotion.curve)
            .orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    _nico.handedOverMood = _mood;
    if (open()) return;
    // It couldn't open: the page comes back as it was.
    setState(() {
      _exiting = _wordsFading = _wordsGone = false;
    });
    _wordsRoom.value = 1;
    _enter.forward();
    _syncGlances();
    _syncInviting();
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
    if (_shownError != null) return OrbLight.besideError;
    final captions =
        _session.tutorCaption.isNotEmpty || _session.studentCaption.isNotEmpty;
    return _inviting && captions ? OrbLight.besideWords : 1;
  }

  /// An error to show under the orb: one that came up in a conversation. A
  /// start that failed shows in a toast instead ([_couldNotStart]).
  String? get _shownError => _session.problem == null ? _session.error : null;

  /// What to say under the orb: nothing while it invites by itself.
  String get _hint => switch (_session.status) {
    LiveStatus.offline || LiveStatus.error => '',
    LiveStatus.connecting => 'Connecting…',
    LiveStatus.live => switch (_director.phase) {
      ConversationPhase.speaking => 'Tap to interrupt',
      ConversationPhase.thinking => _tutor.isThinking,
      ConversationPhase.listening => 'Listening…',
      ConversationPhase.idle => 'Your turn: just speak',
    },
  };

  @override
  void dispose() {
    _startTimer?.cancel();
    _carryTimer?.cancel();
    _comfortTimer?.cancel();
    _toast?.dismiss();
    _glanceTimer?.cancel();
    _answerTimer?.cancel();
    _ripples.close();
    _session.removeListener(_onSession);
    _director.removeListener(_onDirector);
    _session.dispose();
    _director.dispose();
    if (widget.presence == null) _nico.dispose();
    _enter.dispose();
    _wordsRoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = _session.status == LiveStatus.live;
    return Listener(
      onPointerDown: (_) => _touched(),
      child: IgnorePointer(
        ignoring: _exiting,
        child: TutorStage(
          top: Rise(
            progress: _barIn,
            child: _TopBar(
              live: live,
              muted: _session.muted,
              onMute: () => _session.setMuted(!_session.muted),
              onStop: _session.stop,
              onSignOut: widget.onSignOut == null ? null : _signOut,
              signingOut: _signingOut,
              onTour: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LessonScreen(figure: _tutor.figure),
                ),
              ),
              onNotebook: _notebookOffered ? _leaveForNotebook : null,
              onSwitchTutor: _notebookOffered && widget.onSwitchTutor != null
                  ? () => unawaited(_leaveFor(widget.onSwitchTutor!))
                  : null,
            ),
          ),
          nico: AmbientGlow(
            level: _session.glow,
            drift: _nico.glowDrift,
            child: TutorCharacter(
              key: _nico.face,
              figure: _tutor.figure,
              talking: _director.talking,
              mood: _mood,
              gestures: _director.gestures,
              lipSync: _nico.lipSync,
              look: _look,
              followTouch: true,
              onTapReact: true,
              // Leaving for the notebook: calm, and no blink on the switch.
              calm: _exiting,
              handingOver: _exiting,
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
                    child: _Dimmed(
                      dim: _signingOut,
                      child: TutorOrb(
                        key: _orbKey,
                        state: _signingOut ? OrbState.idle : _orb,
                        label: !_signingOut && _orb == OrbState.inviting
                            ? _tutor.tapToTalk
                            : null,
                        onTap: _signingOut ? null : _onOrb,
                        level: _session.micLevel,
                        ripples: _ripples.stream,
                        glow: _signingOut ? OrbLight.besideWords : _orbGlow,
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  if (_signingOut)
                    const _Hint('Signing out…', error: false)
                  else
                    _Hint(
                      _wordsGone ? '' : _shownError ?? _hint,
                      error: !_wordsGone && _shownError != null,
                      fading: _wordsFading,
                      room: _wordsRoom,
                    ),
                  const SizedBox(height: Space.md),
                ],
              ),
              if (live) _LessonButtons(onEvent: _session.lessonEvent),
              _Captions(
                tutor: _wordsGone ? '' : _session.tutorCaption,
                student: _wordsGone ? '' : _session.studentCaption,
                fading: _wordsFading,
                room: _wordsRoom,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The line under the orb. Empty, it keeps its height; its words fade in and
/// out, in the room of the ones showing now.
class _Hint extends StatelessWidget {
  const _Hint(
    this.text, {
    required this.error,
    this.fading = false,
    this.room = kAlwaysCompleteAnimation,
  });

  final String text;
  final bool error;

  /// Leaving for the notebook: the words fade ([fading]), then the room
  /// they took closes ([room] runs 1 → 0) instead of snapping shut.
  final bool fading;
  final Animation<double> room;

  @override
  Widget build(BuildContext context) =>
      _Closing(fading: fading, room: room, child: _words(context));

  Widget _words(BuildContext context) {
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
    this.signingOut = false,
    this.onNotebook,
    this.onSwitchTutor,
  });

  final bool live, muted, signingOut;
  final VoidCallback onMute, onStop, onTour;
  final VoidCallback? onSignOut;

  /// The notebook's button; null hides it (during a conversation).
  final VoidCallback? onNotebook;

  /// "Tutor wechseln"; null hides it (during a conversation, or with one
  /// tutor to have).
  final VoidCallback? onSwitchTutor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
      child: Row(
        children: [
          _Dimmed(
            dim: signingOut,
            child: IconButton(
              tooltip: 'Expression tour',
              onPressed: onTour,
              icon: const Icon(Icons.theater_comedy_outlined),
            ),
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
          if (onSwitchTutor case final open?)
            _Dimmed(
              dim: signingOut,
              child: IconButton(
                tooltip: 'Tutor wechseln',
                onPressed: open,
                icon: const Icon(Icons.people_alt_outlined),
              ),
            ),
          if (onNotebook case final open?)
            _Dimmed(
              dim: signingOut,
              child: IconButton(
                tooltip: 'Notizbuch',
                onPressed: open,
                icon: const Icon(Icons.menu_book_rounded),
              ),
            ),
          _Dimmed(dim: signingOut, child: const ThemeToggleButton()),
          if (!live && onSignOut != null)
            _SignOutButton(busy: signingOut, onPressed: onSignOut!),
        ],
      ),
    );
  }
}

/// Signing out, in the place it was asked for: the icon gives way to a
/// small spinning ring until it's done, and further taps do nothing.
class _SignOutButton extends StatelessWidget {
  const _SignOutButton({required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback onPressed;

  static const _ring = 18.0;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: busy ? 'Signing out…' : 'Sign out',
      // Disabled while busy; the ring keeps its own color.
      onPressed: busy ? null : onPressed,
      icon: AnimatedSwitcher(
        duration: context.motion(AppMotion.standard),
        switchInCurve: AppMotion.curveEnter,
        switchOutCurve: AppMotion.curve,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(begin: 0.6, end: 1.0).animate(animation),
            child: child,
          ),
        ),
        child: busy
            ? SizedBox.square(
                key: const ValueKey('signing-out'),
                dimension: _ring,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  strokeCap: StrokeCap.round,
                  color: context.colors.primary,
                ),
              )
            : const Icon(Icons.logout_rounded, key: ValueKey('sign-out')),
      ),
    );
  }
}

/// A control that steps back while the page is busy (signing out): it
/// fades down and stops taking taps, and screen readers skip it.
class _Dimmed extends StatelessWidget {
  const _Dimmed({required this.dim, required this.child});

  final bool dim;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: dim ? 0.38 : 1,
      duration: context.motion(AppMotion.standard),
      curve: AppMotion.curve,
      child: IgnorePointer(
        ignoring: dim,
        child: ExcludeSemantics(excluding: dim, child: child),
      ),
    );
  }
}

class _Captions extends StatelessWidget {
  const _Captions({
    required this.tutor,
    required this.student,
    this.fading = false,
    this.room = kAlwaysCompleteAnimation,
  });

  final String tutor, student;

  /// Leaving for the notebook: the words fade ([fading]), then the room
  /// they took closes ([room] runs 1 → 0), so Nico grows back into his
  /// place before the switch. During a conversation they change size at
  /// once, as before.
  final bool fading;
  final Animation<double> room;

  @override
  Widget build(BuildContext context) =>
      _Closing(fading: fading, room: room, child: _lines(context));

  Widget _lines(BuildContext context) {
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

/// Words under Nico on their way out for the notebook: they fade, then the
/// room they take closes from the bottom up ([room] 1 → 0). At rest (1) it
/// sizes exactly as its child, so nothing changes during a conversation.
class _Closing extends StatelessWidget {
  const _Closing({
    required this.fading,
    required this.room,
    required this.child,
  });

  final bool fading;
  final Animation<double> room;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: fading ? 0 : 1,
      duration: context.motion(_LiveTutorScreenState._wordsFade),
      child: ClipRect(
        child: AnimatedBuilder(
          animation: room,
          child: child,
          builder: (context, child) => Align(
            alignment: Alignment.topCenter,
            widthFactor: 1,
            heightFactor: room.value,
            child: child,
          ),
        ),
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
