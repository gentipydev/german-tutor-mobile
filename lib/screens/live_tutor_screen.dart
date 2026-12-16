import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../learner/learner_profile.dart';
import '../live/expression_director.dart';
import '../live/live_tutor_session.dart';
import '../live/mic_access.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../tutors/tutor.dart';
import '../tutors/tutor_texts.dart';
import '../warmup/warm_up_setup.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/answer_chip.dart';
import '../widgets/app_toast.dart';
import '../widgets/hub/hub_button.dart';
import '../widgets/hub/hub_card.dart';
import '../widgets/hub/hub_entries.dart';
import '../widgets/hub/hub_view.dart';
import '../widgets/orb_waves.dart';
import '../widgets/rise.dart';
import '../widgets/spoken_language.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_orb.dart';
import '../widgets/tutor_placement.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';
import '../widgets/voice_glow.dart';
import '../widgets/warmup/cheat_sheet.dart';
import '../widgets/warmup/warm_up_view.dart';
import 'lesson_screen.dart';
import 'line_player.dart';
import 'onboarding_lines.dart';
import 'topics_screen.dart';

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
/// While no conversation runs, one glass button at the top right opens the
/// menu (2026-12-15), and so does a swipe up: Nico makes room. The page's
/// words clear first (the last conversation's captions, a line under the
/// orb), so the room they took closes and he is back in his place; the orb
/// sinks away, and he glides up into his round portrait at the top left
/// ([TutorPlacement]), the same face all the way; beside him his name, and
/// under him the places the page leads to come in as cards ([HubView]).
/// The button's dots have turned into a ×; it, a swipe down or Android's
/// back closes the menu the same way back.
///
/// From the menu, the notebook ([onNotebook]) and the settings
/// ([onSettings]) take him on in the portrait as he is: the menu's own
/// things leave, then the page switches, and he doesn't move. Back from
/// them, the page opens with the menu open, his portrait where it was
/// ([TutorPresence.handedOverPlace]). "Themen" ([onTopics]) has no tutor:
/// its card grows into the page, and the topics take over from it.
///
/// With a warm-up ([warmUp], 2026-12-16) that is on for the learner, a tap
/// on the orb (the mic allowed) doesn't start the conversation at once: the
/// warm-up rises in the room under Nico, who stays where he is. The last
/// conversation's words clear first; then its heading and tiles come
/// ([WarmUpView]), the menu's button turns into its ×, the orb's line says
/// "Los geht's", and Nico says his opening line. He reacts quietly, by the
/// calm rules: a look at a tile that's tapped, a nod once every tile is seen
/// (the orb a little brighter then: ready), and for A0–A1 a warm look until
/// the learner starts. The orb ("Los geht's") or "Direkt starten" starts the
/// conversation as ever: he says one of two start lines, in turn, the
/// conversation connects while he says it and its own sound waits for the
/// line (`LiveTutorSession.audioAfter`), and the tiles fold down and go into
/// the orb. The ×, a swipe down or Android's back closes the warm-up and
/// starts nothing. While a call runs, a learner up to B1 has the warm-up's
/// help as a Spickzettel: a chip under the orb, and a sheet over the lower
/// half of the page that never covers Nico's face or touches the call
/// ([CheatSheet]).
class LiveTutorScreen extends StatefulWidget {
  const LiveTutorScreen({
    super.key,
    this.presence,
    this.beforeConnect,
    this.onNotebook,
    this.onSettings,
    this.onTopics,
    this.onMicNeeded,
    this.micAccess,
    this.startOnOpen = false,
    this.topic,
    this.onTopicTaken,
    this.help = false,
    this.warmUp,
    this.voice,
    this.session,
  });

  /// Runs before each conversation connects (`LiveTutorSession`), e.g. to
  /// finish saving the onboarding answers it's personalised from.
  final Future<void> Function()? beforeConnect;

  /// Nico, shared with the page that handed him over; null gives the page
  /// its own. The same one for the page's whole life.
  final TutorPresence? presence;

  /// Opens the notebook from the menu, once the menu's own things have
  /// gone and Nico is handed over in his portrait
  /// ([TutorPresence.handedOverMood], [TutorPresence.handedOverPlace]);
  /// false if it couldn't, and the menu comes back. Null: not in the menu.
  final bool Function()? onNotebook;

  /// Opens the settings ("Einstellungen") from the menu, as the notebook.
  final bool Function()? onSettings;

  /// Opens the topic trainings ("Themen") from the menu, once its card has
  /// grown into the page: the topics page takes over from that at once,
  /// with no fade (`TopicsArrival.fromCard`). False if it couldn't, and the
  /// menu comes back. Null: not in the menu.
  final bool Function()? onTopics;

  /// Opens the mic page, once this page has cleared itself away and handed
  /// Nico over, as for the notebook; false if it couldn't, and the page
  /// comes back. Null: a tap on the orb starts the conversation whatever the
  /// mic's permission, and the session asks for it.
  final bool Function()? onMicNeeded;

  /// The microphone's permission, read when the orb is tapped (with
  /// [onMicNeeded]); null is the device's ([MicAccess.platform]).
  final MicAccess? micAccess;

  /// English under the menu's German (A0–A1).
  final bool help;

  /// Start the conversation by itself, once the page is in and Nico's face
  /// has let go of the one he came with ([_carryTime]): the learner tapped
  /// the orb to talk, went to the mic page, and the mic is allowed now.
  final bool startOnOpen;

  /// The topic the learner comes from in Themen ("Diskutier es live"): the
  /// conversation the page starts by itself is about it ([startOnOpen]).
  final String? topic;

  /// That conversation has started with [topic]: it isn't the next one's.
  final VoidCallback? onTopicTaken;

  /// The warm-up before a call (2026-12-16): its items, who it is for and
  /// what the device keeps about it. Null: none, and the orb starts the
  /// conversation at once.
  final WarmUpSetup? warmUp;

  /// Makes the clips of the warm-up's lines; null plays the recordings
  /// (tests pass silent ones).
  final VoiceMaker? voice;

  /// The orb's line while the warm-up shows.
  static const letsGo = "Los geht's";

  /// The room the orb takes at the bottom of the page, with the line under
  /// it, at the learner's text size: what the warm-up keeps clear of.
  static double orbRoom(BuildContext context) =>
      Space.sm +
      OrbSize.diameter +
      Space.sm +
      (MediaQuery.textScalerOf(context).scale(16) * 1.5).ceilToDouble() +
      Space.md;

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

  /// The orb: in with the page, away with the menu.
  late final Animation<double> _orbShown = AnimationMin<double>(
    _orbIn,
    _orbStays,
  );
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

  /// The menu (2026-12-15): 0 closed, Nico on the stage and the orb under
  /// him; 1 open, Nico in his portrait and the menu's places under him. It
  /// runs on [AppMotion.settle] itself, so every part of the way eases.
  late final _hub = AnimationController(vsync: this);

  /// Where Nico is: he has arrived in his portrait a little before the menu
  /// has finished opening.
  late final Animation<double> _place = _hub.drive(
    CurveTween(curve: const Interval(0, _placeShare)),
  );
  static const _placeShare = 0.85;

  /// The orb sinks away over the first part of the way.
  late final Animation<double> _orbStays = ReverseAnimation(
    _hub.drive(CurveTween(curve: const Interval(0, 0.3))),
  );

  /// The menu's own things, shown (1): they leave before the menu hands Nico
  /// on, and come in when the page opens with the menu open.
  late final _hubItems = AnimationController(
    vsync: this,
    value: 1,
    duration: AppMotion.enter,
  );
  late final Animation<double> _headIn = AnimationMin<double>(
    _hub.drive(CurveTween(curve: const Interval(0.45, 1))),
    _hubItems,
  );
  late final Animation<double> _cardsIn = AnimationMin<double>(
    _hub.drive(CurveTween(curve: const Interval(0.3, 1))),
    _hubItems,
  );

  /// The cards' drawings, drawing themselves as the menu opens.
  late final _drawn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  Timer? _drawTimer;

  /// A finger pulling the menu's cards down past their top closes it, as
  /// a drag on the page does.
  bool _overscrolling = false;
  double _dragTotal = 0;

  /// Whether the menu is open or opening (or following a finger).
  bool _hubWanted = false;
  bool _dragging = false;

  /// A drag that started while words still showed: they clear first, and
  /// the drag only says which way to go.
  bool _dragQuiet = false;

  /// The menu's cards, to measure.
  final _hubCards = <String, GlobalKey>{};
  GlobalKey _hubCard(String id) =>
      _hubCards.putIfAbsent(id, () => GlobalKey(debugLabel: 'menu $id'));

  /// The card growing into its page ("Themen"), and from where.
  late final _grow = AnimationController(
    vsync: this,
    duration: TopicsScreen.grow,
  );
  String? _growing;
  Rect? _growFrom;

  static const _hubOpenTime = Duration(milliseconds: 760);
  static const _hubCloseTime = Duration(milliseconds: 620);
  static const _hubItemsLeave = Duration(milliseconds: 300);

  /// How far a finger moves the menu all the way open, as a share of the
  /// screen's height.
  static const _dragShare = 0.4;

  /// Faster than this (menu lengths a second) and a drag's direction
  /// decides, whatever its distance.
  static const _flingSpeed = 1.2;

  /// Nico looks at the cards once as they come, for this long.
  static const _cardsLook = Duration(milliseconds: 900);

  /// The cards' drawings start once the first card is on its way.
  static const _drawAfter = Duration(milliseconds: 220);

  bool get _inHub => _hubWanted || _hub.value > 0;

  /// A start that failed: its toast, and Nico's reassuring look for
  /// [_comfortTime] ([_comfort]).
  static const _comfortTime = Duration(seconds: 3);
  ToastHandle? _toast;
  TutorMood? _comfort;
  Timer? _comfortTimer;
  LiveStatus _lastStatus = LiveStatus.offline;

  // ---- The warm-up (2026-12-16) ------------------------------------------------

  /// The warm-up shows: from the tap that asks for it until it has sunk
  /// away or gone into the orb. [_warmShown] once the last conversation's
  /// words have cleared and its own things are up; [_warmLeaving] while it
  /// sinks or folds, when nothing of it takes a tap.
  bool _warmUp = false, _warmShown = false, _warmLeaving = false;

  /// Its own things about the page: the × in the bar and the orb's line
  /// (0 away, 1 there).
  late final _warm = AnimationController(
    vsync: this,
    duration: AppMotion.enter,
  );

  /// What it shows; kept for the Spickzettel of the call that follows, with
  /// the level it was made for.
  WarmUpPlan? _plan;
  CefrLevel? _planLevel;

  /// Every tile is seen: the orb is a little brighter.
  bool _ready = false;

  /// His warm look stays until the learner starts (A0–A1).
  bool _warmHold = false;

  /// The mood a line of his sets, or his warm look, while the warm-up shows.
  TutorMood? _warmMood;

  final _warmView = GlobalKey<WarmUpViewState>();

  /// The warm-up's lines, said with his mouth; made afresh each time it
  /// opens (never while a call has the phone's sound).
  LinePlayer? _lines;

  /// His light following his recorded voice, while those lines can sound.
  VoiceGlowFollower? _voiceGlow;
  Timer? _voiceGlowTimer;
  static const _voiceGlowFade = Duration(milliseconds: 800);

  /// The start line being said: done when it has ended, which the call's
  /// own sound waits for.
  Completer<void>? _startLine;

  /// His own gestures and the director's, to his face.
  final _gestures = StreamController<TutorGesture>.broadcast();
  StreamSubscription<TutorGesture>? _directed;

  /// He looks at a tile that is tapped at most this often, for this long.
  static const _tileLookGap = Duration(milliseconds: 2500);
  static const _tileLook = Duration(milliseconds: 900);
  Timer? _lookWait;

  /// A finger dragging the page down while the warm-up shows closes it:
  /// this far, or this fast (px a second).
  static const _warmDismiss = 48.0;
  static const _warmFling = 500.0;
  double _warmDrag = 0;

  /// The Spickzettel is open.
  bool _sheet = false;

  /// The light under him: the conversation's, and (with a warm-up) his
  /// recorded voice's while its follower runs.
  late final ValueListenable<double> _glow = widget.warmUp == null
      ? _session.glow
      : _Louder(_session.glow, _nico.voiceGlow, () => _voiceGlow != null);

  bool get _inviting =>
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

  TutorMood get _mood => _carried ?? _comfort ?? _warmMood ?? _director.mood;

  @override
  void initState() {
    super.initState();
    _session.topic = widget.topic;
    _director.addListener(_onDirector);
    _session.addListener(_onSession);
    if (widget.warmUp != null) {
      _directed = _director.gestures.listen(_gestures.add);
    }
    _carried = _nico.handedOverMood;
    _nico.handedOverMood = null;
    // Back from a page the menu led to: the menu is open, Nico in his
    // portrait as that page left him; only the menu's own things come in.
    final inPortrait = _nico.handedOverPlace == TutorPlace.portrait;
    _nico.handedOverPlace = null;
    if (inPortrait) {
      _hubWanted = true;
      _hub.value = 1;
      _hubItems.value = 0;
      _drawn.value = 1;
    }
    _hub.addStatusListener(_onHubStatus);
    // The sign-in and onboarding pages move his look as the Lesson demo
    // does; this page keeps the motion it has (2026-12-08), but the menu is
    // a calm page's.
    _look.natural = inPortrait;
    if (inPortrait || _carried != null) {
      // Eyes on the learner while he smiles; idle glances once he lets go
      // (none in the menu).
      _look.autoGlances = false;
    } else {
      _look.autoGlances = true;
    }
    if (_carried != null) {
      _carryTimer = Timer(
        _carried == TutorMood.proud ? _proudCarry : _carryTime,
        _letGo,
      );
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
          if (widget.topic != null && widget.onMicNeeded != null) {
            // From Themen: the mic may not be allowed yet; the mic page
            // first, then.
            unawaited(_startIfMic());
            return;
          }
          if (widget.topic == null && widget.warmUp != null) {
            // Back from the mic page, the mic allowed: the warm-up first,
            // if it's on.
            unawaited(_startOrWarmUp());
            return;
          }
          _session.start();
          _topicTaken();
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
      if (_hubWanted && _hubItems.value == 0) {
        _hubItems.animateTo(
          1,
          duration: AppMotion.enter,
          curve: AppMotion.settle,
        );
      }
    }
    if (context.reduceMotion && !_exiting) {
      _enter.value = 1;
      if (_hubWanted) _hubItems.value = 1;
    }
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
    // The menu cleared the last conversation's words; a new one has its own.
    if (status == LiveStatus.connecting && _wordsGone && !_exiting) {
      _wordsGone = _wordsFading = false;
      _wordsRoom.value = 1;
    }
    if (status != _lastStatus) {
      _lastStatus = status;
      final problem = _session.problem;
      if (status == LiveStatus.error && problem != null) {
        _couldNotStart(problem);
      }
      // A call that went live counts ("So geht's" shows in the first few).
      if (status == LiveStatus.live) {
        unawaited(widget.warmUp?.prefs.countCall());
      }
      // The Spickzettel belongs to a running call.
      if (status != LiveStatus.live) _sheet = false;
    }
    _syncInviting();
    setState(() {});
  }

  /// A conversation couldn't start: a toast says why, in words for the
  /// learner (the details go to the debug log), and Nico looks reassuring.
  void _couldNotStart(LiveProblem problem) {
    // (He doesn't go on saying "Dann los!".)
    _cutStartLine();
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
    if (!_inviting || _inHub || _warmUp || _glances >= _glanceWaits.length) {
      return;
    }
    _glanceTimer = Timer(_glanceWaits[_glances], _glanceAtOrb);
  }

  /// A touch anywhere has his attention: a glance lets go, and the wait for
  /// the next one starts over.
  void _touched(Offset position) {
    if (_inHub) {
      _pointAt(position);
      return;
    }
    // (In the warm-up he looks at the tile that is tapped, [_lookAtTile].)
    if (!_inviting || _warmUp) return;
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
    if (_inHub || _warmUp) return;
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
    if (_inHub || _warmUp) {
      // The menu is a calm page: eyes on the learner, no idle glances. The
      // warm-up too.
      _look
        ..autoGlances = false
        ..interestIn(null);
      return;
    }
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
        if (_warmUp) {
          // "Los geht's".
          unawaited(_startFromWarmUp());
        } else if (widget.onMicNeeded == null) {
          if (widget.warmUp == null) {
            _session.start();
          } else {
            unawaited(_startOrWarmUp(checkMic: true));
          }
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
      if (widget.warmUp != null) {
        if (_session.topic == null) {
          // The warm-up rises instead, if it's on for this learner.
          if (await _warmUpFirst()) return;
          if (!mounted || !_inviting) return;
        } else {
          // From Themen: straight into the call, its Spickzettel all the
          // same.
          unawaited(_planForSheet());
        }
      }
      _session.start();
      _topicTaken();
    } else {
      await _leaveFor(widget.onMicNeeded!);
    }
  }

  /// A conversation started: the topic it came with is used.
  void _topicTaken() {
    if (widget.topic != null) widget.onTopicTaken?.call();
  }

  /// Whether the topics', the notebook's and the settings' buttons show: no
  /// conversation running or starting.
  bool get _pagesOffered =>
      _session.status == LiveStatus.offline ||
      _session.status == LiveStatus.error;

  /// Whether the page shows words under or over the orb: the last
  /// conversation's captions, or an error line.
  bool get _hasWords =>
      !_wordsGone &&
      (_session.tutorCaption.isNotEmpty ||
          _session.studentCaption.isNotEmpty ||
          _shownError != null);

  /// The page's words fade, then the room they took under Nico closes, so
  /// he is back in his place. False if the page went away meanwhile.
  Future<bool> _clearWords() async {
    if (!_hasWords) return true;
    setState(() => _wordsFading = true);
    if (context.reduceMotion) {
      _wordsRoom.value = 0;
    } else {
      await Future<void>.delayed(_wordsFade);
      if (!mounted) return false;
      try {
        await _wordsRoom.animateTo(0, curve: AppMotion.curve).orCancel;
      } on TickerCanceled {
        return false;
      }
    }
    if (!mounted) return false;
    setState(() => _wordsGone = true);
    return true;
  }

  /// The page clears itself away and [open] switches pages with Nico as he
  /// is, on the stage: the mic page. Nothing on it moves him: his face turns
  /// calm and holds its blinks for the switch (`TutorCharacter.handingOver`),
  /// his eyes come back to the learner, and the room the page's words took
  /// under him closes before the switch, so he is in his place on both
  /// pages.
  Future<void> _leaveFor(bool Function() open) async {
    if (_exiting || !_inviting) return;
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
    if (!await _clearWords() || !mounted) return;
    // A call the server ended is still being torn down for a moment: its
    // light under him fades out before the switch, as on the next page.
    for (var i = 0; i < 20 && _session.glow.value > 0.001; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (!mounted) return;
    }
    if (context.reduceMotion) {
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

  // ---- The warm-up ------------------------------------------------------------

  /// What the warm-up would show this learner now, and whether it is on
  /// for them (their choice, else what the source says of their level); null
  /// if that can't be known.
  Future<({WarmUpPlan plan, WarmUpLearner learner, bool on})?>
  _warmUpNow() async {
    final warm = widget.warmUp;
    if (warm == null) return null;
    try {
      await warm.prefs.load();
      final known = await warm.learner();
      final learner = known.copyWith(
        callsBefore: warm.prefs.calls,
        pickedFirstLine: warm.prefs.firstLineAt(known.level),
      );
      return (
        plan: await warm.source.itemsFor(learner),
        learner: learner,
        on: warm.prefs.isOn(byDefault: warm.source.onByDefault(learner)),
      );
    } catch (e) {
      debugPrint('LiveTutorScreen: the warm-up: $e');
      return null;
    }
  }

  /// Whether the warm-up rises instead of the conversation starting: it is
  /// on for this learner. False: the conversation starts at once, as ever.
  Future<bool> _warmUpFirst() async {
    if (_warmUp) return true;
    _checkingMic = true;
    final ({WarmUpPlan plan, WarmUpLearner learner, bool on})? now;
    try {
      now = await _warmUpNow();
    } finally {
      _checkingMic = false;
    }
    if (!mounted) return true;
    if (now == null || !now.on) {
      _plan = null;
      return false;
    }
    if (!_inviting || _inHub) return true;
    unawaited(_openWarmUp(now.plan, now.learner));
    return true;
  }

  /// A start with no mic page in between (back from it, or a page without
  /// one, which reads the mic itself, [checkMic]): the warm-up if it's on
  /// and the mic is allowed, else the conversation.
  Future<void> _startOrWarmUp({bool checkMic = false}) async {
    if (checkMic) {
      _checkingMic = true;
      MicPermission? permission;
      try {
        permission = await _mic.status();
      } catch (_) {
        permission = null;
      } finally {
        _checkingMic = false;
      }
      if (!mounted || !_inviting) return;
      if (permission != MicPermission.granted) {
        // The session asks for it, as before.
        _session.start();
        return;
      }
    }
    if (await _warmUpFirst()) return;
    if (!mounted || !_inviting) return;
    _session.start();
    _topicTaken();
  }

  /// A call that starts without the warm-up showing (from Themen) has its
  /// Spickzettel all the same, if the warm-up is on.
  Future<void> _planForSheet() async {
    final now = await _warmUpNow();
    if (!mounted) return;
    setState(() {
      _plan = now != null && now.on ? now.plan : null;
      _planLevel = now?.learner.level;
    });
  }

  /// The warm-up rises under him: the last conversation's words clear
  /// first, then its heading and tiles come and he says his opening line.
  Future<void> _openWarmUp(WarmUpPlan plan, WarmUpLearner learner) async {
    setState(() {
      _warmUp = true;
      _warmShown = _warmLeaving = _ready = false;
      _plan = plan;
      _planLevel = learner.level;
      _warmHold = learner.level.index <= CefrLevel.a1.index;
      _warmMood = _warmHold ? TutorMood.encouraging : null;
    });
    // A calm page while it shows: no glances at the orb, no idle glances,
    // eyes on the learner.
    _glanceTimer?.cancel();
    _answerTimer?.cancel();
    _toast?.dismiss();
    _toast = null;
    _look
      ..autoGlances = false
      ..natural = true
      ..interestIn(null)
      ..release();
    if (!await _clearWords() || !mounted || !_warmUp) return;
    setState(() => _warmShown = true);
    if (context.reduceMotion) {
      _warm.value = 1;
    } else {
      unawaited(_warm.animateTo(1, curve: AppMotion.settle));
    }
    unawaited(_sayOpening());
  }

  /// The warm-up's lines, each time afresh: a clip that loads sets the
  /// phone's sound, which a running call must keep.
  LinePlayer _freshLines() {
    _lines?.dispose();
    final script = _tutor.lines.warmUp;
    _voiceGlowTimer?.cancel();
    _voiceGlow ??= VoiceGlowFollower(
      vsync: this,
      lipSync: _nico.lipSync,
      into: _nico.voiceGlow,
    );
    return _lines = LinePlayer(
      lines: script.all,
      lipSync: _nico.lipSync,
      alive: () => mounted,
      onFace: _warmFace,
      voice: widget.voice,
    )..prefetch(script.all);
  }

  /// "Bevor wir anfangen: ein paar Dinge für heute.", every time it opens.
  Future<void> _sayOpening() async {
    final lines = _freshLines();
    final line = _tutor.lines.warmUp.opening;
    final voiced = await lines.ready(line);
    if (!mounted || !_warmUp || _warmLeaving || !identical(_lines, lines)) {
      return;
    }
    lines.next();
    lines.say(line, voiced, [
      (
        at: line.end,
        run: () {
          // His warm look stays for A0–A1; otherwise his face is his own.
          if (mounted && !_warmHold) setState(() => _warmMood = null);
        },
        sure: true,
      ),
    ]);
  }

  /// What his face does as he says one of the warm-up's lines.
  void _warmFace(FaceCue cue) {
    if (!mounted) return;
    if (cue.mood case final mood?) setState(() => _warmMood = mood);
    if (cue.gesture case final gesture? when !context.reduceMotion) {
      _gestures.add(gesture);
    }
  }

  /// A tile was tapped: he looks at it (at most every [_tileLookGap]).
  void _lookAtTile(GlobalKey tile) {
    if (context.reduceMotion || _warmLeaving) return;
    if (_lookWait?.isActive == true) return;
    _lookWait = Timer(_tileLookGap, () {});
    _look.presentToward(
      tile,
      faceKey: _nico.face,
      dwell: _tileLook,
      browLift: false,
      headShare: 0.75,
    );
  }

  /// Every tile is seen: he nods, and the orb is a little brighter. Ready.
  void _allSeen() {
    if (!mounted || !_warmUp || _warmLeaving) return;
    setState(() => _ready = true);
    if (!context.reduceMotion) _gestures.add(TutorGesture.nod);
  }

  /// The learner picked their first sentence: it is theirs from now on.
  void _pickFirstLine(int index) {
    final plan = _plan, level = _planLevel;
    if (plan == null) return;
    setState(() => _plan = plan.withFirstLine(index));
    if (level != null) {
      unawaited(widget.warmUp?.prefs.pickFirstLine(level, index));
    }
  }

  /// "×", a swipe down or back: the warm-up sinks away, and nothing starts.
  Future<void> _closeWarmUp() async {
    if (!_warmUp || _warmLeaving) return;
    setState(() => _warmLeaving = true);
    _lines
      ?..next()
      ..stopVoice(fade: true);
    if (context.reduceMotion) {
      _warm.value = 0;
    } else {
      unawaited(
        _warm.animateBack(0, duration: WarmUpView.sink, curve: AppMotion.curve),
      );
    }
    await _warmView.currentState?.close();
    if (mounted) _warmGone();
  }

  /// "Los geht's" or "Direkt starten": he says one of the start lines, the
  /// conversation connects while he says it (its own sound waits for the
  /// line), and the tiles fold down and go into the orb.
  Future<void> _startFromWarmUp() async {
    final warm = widget.warmUp, plan = _plan;
    if (!_warmUp || _warmLeaving || warm == null || plan == null) return;
    setState(() => _warmLeaving = true);
    final view = _warmView.currentState;
    // (Where the items shown will go with the call; nowhere yet.)
    warm.carry.withCall(plan, seen: view?.seen ?? const {});
    final done = _startLine = Completer<void>();
    unawaited(_sayStartLine(done));
    _session.audioAfter = done.future;
    _session.start();
    _topicTaken();
    if (context.reduceMotion) {
      _warm.value = 0;
    } else {
      unawaited(
        _warm.animateBack(
          0,
          duration: AppMotion.standard,
          curve: AppMotion.curve,
        ),
      );
    }
    await view?.intoOrb();
    if (!mounted) return;
    // They have arrived: they go with the learner into the conversation.
    unawaited(HapticFeedback.mediumImpact());
    _warmGone();
  }

  /// "Bereit? Dann los!" or "Gut, fangen wir an!", in turn; [done] once it
  /// has ended (or can't be said, or is cut short).
  Future<void> _sayStartLine(Completer<void> done) async {
    final warm = widget.warmUp!;
    final lines = _lines ?? _freshLines();
    final go = _tutor.lines.warmUp.go;
    final line = go[warm.prefs.nextStart(go.length)];
    void end() {
      if (!done.isCompleted) done.complete();
      if (!mounted || !identical(_startLine, done)) return;
      _startLine = null;
      setState(() => _warmMood = null);
      _dropVoiceGlowSoon();
    }

    // The opening line, if he is still in it, makes way.
    lines
      ..next()
      ..stopVoice(fade: true);
    final voiced = await lines.ready(line);
    if (!mounted || done.isCompleted || !voiced) {
      end();
      return;
    }
    lines.next();
    lines.say(line, true, [(at: line.end, run: end, sure: true)]);
  }

  /// The start didn't work out, or the page is going: the start line stops,
  /// and nothing waits for it any more.
  void _cutStartLine() {
    final done = _startLine;
    if (done == null) return;
    _startLine = null;
    _lines
      ?..next()
      ..stopVoice(fade: true);
    if (!done.isCompleted) done.complete();
    _warmMood = null;
    _dropVoiceGlowSoon();
  }

  /// The warm-up has gone: the page as it was, the line under the orb free.
  void _warmGone() {
    setState(() {
      _warmUp = _warmShown = _warmLeaving = _ready = false;
      if (_startLine == null) _warmMood = null;
      // (The words it cleared stay gone; their line keeps its room.)
      _wordsFading = false;
    });
    _wordsRoom.value = 1;
    _warm.value = 0;
    _lookWait?.cancel();
    if (_startLine == null) _dropVoiceGlowSoon();
    if (_inviting) {
      // Closed without starting: the page's own motion and glances again.
      _look
        ..natural = false
        ..interestIn(null)
        ..release();
      _glances = 0;
      _syncGlances();
      _awaitGlance();
    }
  }

  /// His light lets go of his recorded voice once it has faded.
  void _dropVoiceGlowSoon() {
    _voiceGlowTimer?.cancel();
    _voiceGlowTimer = Timer(_voiceGlowFade, () {
      if (_lines?.voicing ?? false) return;
      _voiceGlow?.dispose();
      _voiceGlow = null;
      _nico.voiceGlow.value = 0;
      if (mounted) setState(() {});
    });
  }

  void _warmDragUpdate(DragUpdateDetails details) =>
      _warmDrag += details.primaryDelta ?? 0;

  void _warmDragEnd([DragEndDetails? details]) {
    final down =
        _warmDrag > _warmDismiss ||
        (details?.primaryVelocity ?? 0) > _warmFling;
    _warmDrag = 0;
    if (down) unawaited(_closeWarmUp());
  }

  /// Whether the Spickzettel is offered: a call runs, the warm-up is on for
  /// this learner, and they are at B1 or under.
  bool get _sheetOffered =>
      widget.warmUp != null &&
      _session.status == LiveStatus.live &&
      _plan != null &&
      (_planLevel?.index ?? CefrLevel.values.length) <= CefrLevel.b1.index;

  void _openSheet() {
    if (!_sheetOffered || _sheet) return;
    setState(() => _sheet = true);
  }

  /// Where his face ends on the page (under the circle about it, as his
  /// portrait has it): the Spickzettel never starts above it.
  double _faceEnd() {
    final rect = TutorStage.drawnRect(_nico.face);
    if (rect == null) return MediaQuery.sizeOf(context).height / 2;
    return rect.top + TutorPlacement.faceIn(rect.size).bottom + Space.sm;
  }

  // ---- The menu ---------------------------------------------------------------

  /// The places the menu leads to, as this page has them.
  List<HubEntry> get _entries => [
    if (widget.onTopics != null)
      HubEntry.topics(() => unawaited(_growTopics())),
    if (widget.onNotebook case final open?)
      HubEntry.notebook(() => unawaited(_leaveHubFor(open))),
    if (widget.onSettings case final open?)
      HubEntry.settings(() => unawaited(_leaveHubFor(open))),
  ];

  /// Whether the menu can open now: no conversation running or starting,
  /// and the page not on its way out.
  bool get _hubOffered => _pagesOffered && !_exiting && !_warmUp;

  void _toggleHub() => _hubWanted ? _closeHub() : unawaited(_openHub());

  /// The menu opens: the words clear, then the orb sinks away and Nico goes
  /// up into his portrait as the cards come.
  Future<void> _openHub() async {
    if (_hubWanted || !_hubOffered) return;
    setState(() => _hubWanted = true);
    _calmForHub();
    if (!await _clearWords() || !mounted || !_hubWanted) return;
    _toHub(open: true);
  }

  /// Back: the cards go, the orb comes back, Nico comes down to his place.
  void _closeHub() {
    if (!_hubWanted || _exiting) return;
    setState(() => _hubWanted = false);
    _look
      ..interestIn(null)
      ..release();
    _toHub(open: false);
  }

  /// The menu is a calm page: no glances at the orb, no idle glances, eyes
  /// on the learner (natural motion, as the settings have).
  void _calmForHub() {
    _glanceTimer?.cancel();
    _answerTimer?.cancel();
    _toast?.dismiss();
    _toast = null;
    _look
      ..autoGlances = false
      ..natural = true
      ..interestIn(null)
      ..release();
  }

  /// The menu settles open or closed from where it is (a finger may have
  /// left it anywhere), on [AppMotion.settle].
  void _toHub({required bool open}) {
    final target = open ? 1.0 : 0.0;
    if (open && _drawn.value == 0 && !(_drawTimer?.isActive ?? false)) {
      // The drawings draw themselves the first time the menu opens.
      if (context.reduceMotion) {
        _drawn.value = 1;
      } else {
        _drawTimer = Timer(_drawAfter, () {
          if (mounted) _drawn.forward();
        });
      }
    }
    final left = (target - _hub.value).abs();
    if (context.reduceMotion || left == 0) {
      _hub.value = target;
      if (left == 0) _onHubStatus(_hub.status);
      return;
    }
    final time = (open ? _hubOpenTime : _hubCloseTime) * (0.4 + 0.6 * left);
    if (open) {
      _hub.animateTo(1, duration: time, curve: AppMotion.settle);
    } else {
      _hub.animateBack(0, duration: time, curve: AppMotion.settle);
    }
  }

  void _onHubStatus(AnimationStatus status) {
    if (!mounted) return;
    if (!_dragging && !_overscrolling && !status.isAnimating) {
      if (_hub.value == 1 && _hubWanted) _hubOpened();
      if (_hub.value == 0 && !_hubWanted) _leftHub();
    }
    // He's drawn at the size he's laid out at only while he moves.
    setState(() {});
  }

  /// Open: he looks at the cards once.
  void _hubOpened() {
    if (context.reduceMotion || _exiting) return;
    final first = _entries.firstOrNull;
    if (first == null) return;
    _look.presentToward(
      _hubCard(first.id),
      faceKey: _nico.face,
      dwell: _cardsLook,
      browLift: false,
      headShare: 0.75,
    );
  }

  /// Closed: the tutor page's own motion and glances again.
  void _leftHub() {
    if (_exiting) return;
    _look.natural = false;
    _glances = 0;
    _syncGlances();
    _awaitGlance();
  }

  /// Any touch in the menu aims his eyes, as on the calm pages.
  void _pointAt(Offset position) {
    if (_exiting || context.reduceMotion) return;
    final box = _nico.face.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return;
    _look.pointAt(
      position,
      TutorLook.drawnRect(box),
      MediaQuery.sizeOf(context),
    );
  }

  double get _dragSpan => MediaQuery.sizeOf(context).height * _dragShare;

  /// A finger on the page moves the menu: up opens it, down closes it.
  void _dragStart(DragStartDetails details) {
    if (!_hubOffered) return;
    _dragging = true;
    _dragTotal = 0;
    _hub.stop();
    if (!_hubWanted) {
      _hubWanted = true;
      _calmForHub();
      // Words still showing clear first; this drag only says which way.
      _dragQuiet = _hasWords;
      if (_dragQuiet) unawaited(_clearWords());
    }
    setState(() {});
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (!_dragging) return;
    final dy = details.primaryDelta ?? 0;
    _dragTotal += dy;
    if (_dragQuiet) return;
    _hub.value = (_hub.value - dy / _dragSpan).clamp(0.0, 1.0);
  }

  void _dragEnd([DragEndDetails? details]) {
    if (!_dragging) return;
    final speed = -(details?.primaryVelocity ?? 0) / _dragSpan;
    final bool open;
    if (_dragQuiet) {
      open = _dragTotal < -_dragSpan * 0.08 || speed > _flingSpeed;
    } else if (speed.abs() > _flingSpeed) {
      open = speed > 0;
    } else {
      open = _hub.value > 0.5;
    }
    _settleDrag(open);
  }

  void _settleDrag(bool open) {
    _dragging = _dragQuiet = _overscrolling = false;
    if (open != _hubWanted || (open ? _hub.value < 1 : _hub.value > 0)) {
      unawaited(HapticFeedback.selectionClick());
    }
    setState(() => _hubWanted = open);
    if (!open) {
      _look
        ..interestIn(null)
        ..release();
    }
    _toHub(open: open);
  }

  /// Pulling the menu's cards down past their top closes the menu, as a
  /// drag on the page does.
  bool _onHubScroll(ScrollNotification n) {
    if (!_hubWanted || _exiting || _dragging) return false;
    if (n is OverscrollNotification &&
        n.dragDetails != null &&
        n.overscroll < 0) {
      if (!_overscrolling) {
        _overscrolling = true;
        _hub.stop();
        setState(() {});
      }
      _hub.value = (_hub.value + n.overscroll / _dragSpan).clamp(0.0, 1.0);
    } else if (n is ScrollEndNotification && _overscrolling) {
      final speed = (n.dragDetails?.primaryVelocity ?? 0) / _dragSpan;
      _settleDrag(!(speed > _flingSpeed || _hub.value < 0.8));
    }
    return false;
  }

  /// From the menu to a page that takes Nico on as he is, in his portrait
  /// (the notebook, the settings): the menu's own things and the toolbar
  /// leave, then [open] switches pages. If it can't, the menu comes back.
  Future<void> _leaveHubFor(bool Function() open) async {
    if (_exiting || !_hubWanted) return;
    setState(() => _exiting = true);
    _drawTimer?.cancel();
    _carryTimer?.cancel();
    _look
      ..tapped(duration: Duration.zero)
      ..interestIn(null)
      ..release();
    if (context.reduceMotion) {
      _hubItems.value = 0;
      _enter.value = 0;
    } else {
      try {
        await Future.wait([
          _hubItems
              .animateBack(0, duration: _hubItemsLeave, curve: AppMotion.curve)
              .orCancel,
          _enter
              .animateBack(0, duration: _controlsLeave, curve: AppMotion.curve)
              .orCancel,
        ]);
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    _nico
      ..handedOverMood = _mood
      ..handedOverPlace = TutorPlace.portrait;
    if (open()) return;
    _nico
      ..handedOverMood = null
      ..handedOverPlace = null;
    setState(() => _exiting = false);
    if (context.reduceMotion) {
      _hubItems.value = 1;
      _enter.value = 1;
    } else {
      unawaited(_hubItems.forward());
      unawaited(_enter.forward());
    }
  }

  /// "Themen": no tutor there. Its card grows into the page, solid, and the
  /// topics take over from that at once (`TopicsArrival.fromCard`).
  Future<void> _growTopics() async {
    final open = widget.onTopics;
    if (open == null || _exiting || !_hubWanted) return;
    final from = TutorStage.drawnRect(_hubCard('topics'));
    setState(() {
      _exiting = true;
      _growing = 'topics';
      _growFrom = from;
    });
    _drawTimer?.cancel();
    _look
      ..tapped(duration: Duration.zero)
      ..interestIn(null)
      ..release();
    if (context.reduceMotion || from == null) {
      _grow.value = 1;
    } else {
      try {
        await _grow.forward(from: 0).orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    if (open()) return;
    setState(() {
      _exiting = false;
      _growing = null;
      _growFrom = null;
    });
    _grow.value = 0;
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
    // Beside the warm-up's words; a little brighter once all is seen.
    if (_warmUp) return _ready ? OrbLight.ready : OrbLight.besideWords;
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
    _drawTimer?.cancel();
    _hub.dispose();
    _hubItems.dispose();
    _drawn.dispose();
    _grow.dispose();
    _startTimer?.cancel();
    _carryTimer?.cancel();
    _comfortTimer?.cancel();
    _toast?.dismiss();
    _glanceTimer?.cancel();
    _answerTimer?.cancel();
    _ripples.close();
    _lookWait?.cancel();
    _voiceGlowTimer?.cancel();
    final line = _startLine;
    _startLine = null;
    if (line != null && !line.isCompleted) line.complete();
    _lines?.dispose();
    _voiceGlow?.dispose();
    _warm.dispose();
    unawaited(_directed?.cancel());
    unawaited(_gestures.close());
    if (_glow case final _Louder louder) louder.dispose();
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
    final entries = _entries;
    final drags = _hubOffered && !_overscrolling;
    final warmDrags = _warmUp && !_warmLeaving;
    final warmLabel = _warmShown && !_warmLeaving;
    final page = Listener(
      onPointerDown: (e) => _touched(e.position),
      child: IgnorePointer(
        ignoring: _exiting,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          excludeFromSemantics: true,
          onVerticalDragStart: drags
              ? _dragStart
              : warmDrags
              ? (_) => _warmDrag = 0
              : null,
          onVerticalDragUpdate: drags
              ? _dragUpdate
              : warmDrags
              ? _warmDragUpdate
              : null,
          onVerticalDragEnd: drags
              ? _dragEnd
              : warmDrags
              ? _warmDragEnd
              : null,
          onVerticalDragCancel: drags
              ? _dragEnd
              : warmDrags
              ? _warmDragEnd
              : null,
          child: TutorStage(
            place: _place,
            top: Rise(
              progress: _barIn,
              child: _TopBar(
                live: live,
                muted: _session.muted,
                onMute: () => _session.setMuted(!_session.muted),
                onStop: _session.stop,
                // The menu's button is the warm-up's × while that shows.
                hub: _warmUp ? _warm : _hub,
                onHub: _warmUp
                    ? (_warmLeaving ? null : () => unawaited(_closeWarmUp()))
                    : _hubOffered || (_hubWanted && !_exiting)
                    ? _toggleHub
                    : null,
                showsHub: _pagesOffered,
                // The warm-up's quiet way straight into the conversation.
                start: _warmShown ? _warm : null,
                onStart: _warmShown && !_warmLeaving
                    ? () => unawaited(_startFromWarmUp())
                    : null,
                startHelp: _plan?.help ?? false,
              ),
            ),
            nico: AmbientGlow(
              level: _glow,
              drift: _nico.glowDrift,
              reveal: TutorPlacement.glowFor(_place),
              child: TutorCharacter(
                key: _nico.face,
                figure: _tutor.figure,
                talking: _director.talking,
                mood: _mood,
                gestures: widget.warmUp == null
                    ? _director.gestures
                    : _gestures.stream,
                lipSync: _nico.lipSync,
                look: _look,
                followTouch: true,
                onTapReact: true,
                // Leaving, in the menu and with the warm-up: calm, and no
                // blink on a switch.
                calm: _exiting || _inHub || _warmUp,
                handingOver: _exiting,
                // Drawn at the size he's laid out at while he moves; at
                // rest, at the size he's shown (crisp in the portrait).
                travels: _hub.isAnimating || _dragging || _overscrolling,
              ),
            ),
            portraitContent: (context, geometry) => Stack(
              fit: StackFit.expand,
              children: [
                IgnorePointer(
                  ignoring: !_inHub || _exiting,
                  child: ExcludeSemantics(
                    excluding: !_inHub,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: _onHubScroll,
                      child: HubView(
                        geometry: geometry,
                        tutor: _tutor,
                        entries: entries,
                        help: widget.help,
                        headIn: _headIn,
                        cardsIn: _cardsIn,
                        drawn: _drawn,
                        cardKey: _hubCard,
                        growing: _growing,
                        onTour: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => LessonScreen(figure: _tutor.figure),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // The warm-up, in the room under him: from where his figure
                // ends down to the page's end (the orb's room kept clear).
                if (_plan case final plan? when _warmShown)
                  LayoutBuilder(
                    builder: (context, box) => Padding(
                      padding: EdgeInsets.only(
                        top: StageGeometry.of(
                          box.biggest,
                          TutorStage.bandExtent(context),
                        ).bandTop,
                      ),
                      child: WarmUpView(
                        key: _warmView,
                        plan: plan,
                        tutorName: _tutor.name,
                        bottomInset: LiveTutorScreen.orbRoom(context),
                        orb: _orbKey,
                        onTile: _lookAtTile,
                        onAllSeen: _allSeen,
                        onPicked: _pickFirstLine,
                        onDismiss: () => unawaited(_closeWarmUp()),
                      ),
                    ),
                  ),
              ],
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
                    IgnorePointer(
                      ignoring: _inHub,
                      child: Rise(
                        progress: _orbShown,
                        rise: 12,
                        fromScale: 0.85,
                        child: TutorOrb(
                          key: _orbKey,
                          state: _orb,
                          label: warmLabel
                              ? LiveTutorScreen.letsGo
                              : _orb == OrbState.inviting
                              ? _tutor.tapToTalk
                              : null,
                          onTap: _onOrb,
                          level: _session.micLevel,
                          ripples: _ripples.stream,
                          glow: _orbGlow,
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    // With the warm-up the line says "Los geht's", and keeps
                    // its room whatever else clears: the orb doesn't move.
                    _Hint(
                      warmLabel
                          ? LiveTutorScreen.letsGo
                          : _wordsGone
                          ? ''
                          : _shownError ?? _hint,
                      error: !warmLabel && !_wordsGone && _shownError != null,
                      strong: warmLabel,
                      fading: !_warmUp && _wordsFading,
                      room: _warmUp ? kAlwaysCompleteAnimation : _wordsRoom,
                    ),
                    if (_sheetOffered) ...[
                      CheatSheetChip(onPressed: _openSheet, help: widget.help),
                      const SizedBox(height: Space.xs),
                    ] else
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
      ),
    );
    return PopScope(
      canPop: !_inHub && !_warmUp && !_sheet,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_sheet) {
          setState(() => _sheet = false);
        } else if (_warmUp) {
          unawaited(_closeWarmUp());
        } else {
          _closeHub();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          page,
          if (_growing case final id?)
            if (_growFrom case final from?)
              Positioned.fill(
                child: IgnorePointer(
                  child: _GrowingCard(
                    grow: _grow,
                    from: from,
                    entry: entries.firstWhere((e) => e.id == id),
                    help: widget.help,
                  ),
                ),
              ),
          // The Spickzettel, over the lower half of a running call.
          if (_plan case final plan? when _sheet && _sheetOffered)
            Positioned.fill(
              child: CheatSheet(
                plan: plan,
                tutorName: _tutor.name,
                top: _faceEnd(),
                // The call's own buttons along the top stay within reach.
                clear:
                    MediaQuery.paddingOf(context).top +
                    OrbSize.minTapTarget +
                    Space.sm,
                onClosed: () {
                  if (mounted) setState(() => _sheet = false);
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// The louder of two lights: the conversation's and, while [second] says
/// so, his recorded voice's.
class _Louder extends ChangeNotifier implements ValueListenable<double> {
  _Louder(this._first, this._second, this._withSecond) {
    _first.addListener(notifyListeners);
    _second.addListener(notifyListeners);
  }

  final ValueListenable<double> _first, _second;
  final bool Function() _withSecond;

  @override
  double get value =>
      _withSecond() ? math.max(_first.value, _second.value) : _first.value;

  @override
  void dispose() {
    _first.removeListener(notifyListeners);
    _second.removeListener(notifyListeners);
    super.dispose();
  }
}

/// A menu card on its way to fill the page ("Themen"): the card's glass,
/// made solid over the wash, grows to the whole screen; its words fade over
/// the first part of the way, its corners straighten. It ends as the topics
/// page's own cover (`TopicsScreen.coverOf`), which takes over from it.
class _GrowingCard extends StatelessWidget {
  const _GrowingCard({
    required this.grow,
    required this.from,
    required this.entry,
    required this.help,
  });

  final Animation<double> grow;
  final Rect from;
  final HubEntry entry;
  final bool help;

  @override
  Widget build(BuildContext context) {
    final grown = CurvedAnimation(parent: grow, curve: AppMotion.settle);
    return AnimatedBuilder(
      animation: grown,
      builder: (context, _) {
        final t = grown.value;
        final page = Offset.zero & MediaQuery.sizeOf(context);
        final glass = AnswerChip.colorsFor(
          selected: false,
          scheme: context.colors,
        );
        final radius = BorderRadius.circular(HubCard.radius * (1 - t));
        final words = (1 - t / 0.3).clamp(0.0, 1.0);
        return Stack(
          children: [
            Positioned.fromRect(
              rect: Rect.lerp(from, page, t)!,
              child: ClipRRect(
                borderRadius: radius,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: TopicsScreen.coverOf(context),
                    borderRadius: radius,
                    border: Border.all(
                      color: glass.edge.withValues(
                        alpha: glass.edge.a * (1 - t),
                      ),
                      width: glass.edgeWidth,
                    ),
                  ),
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned(
                        left: 0,
                        top: 0,
                        width: from.width,
                        height: from.height,
                        child: Opacity(
                          opacity: words,
                          child: ExcludeSemantics(
                            child: HubCard(
                              entry: entry,
                              help: help,
                              onTap: () {},
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The line under the orb. Empty, it keeps its height; its words fade in and
/// out, in the room of the ones showing now.
class _Hint extends StatelessWidget {
  const _Hint(
    this.text, {
    required this.error,
    this.strong = false,
    this.fading = false,
    this.room = kAlwaysCompleteAnimation,
  });

  final String text;
  final bool error;

  /// The orb's own line ("Los geht's"): in full ink and bold, at the same
  /// size and line height, so nothing moves as it comes.
  final bool strong;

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
                : strong
                ? context.colors.onSurface
                : context.colors.onSurfaceVariant,
            fontWeight: strong ? FontWeight.w700 : null,
          ),
        ),
      ),
    );
  }
}

/// The top row: during a conversation, the mic and the way to end it;
/// otherwise the menu's one button ([HubButton]), its dots a × while the
/// menu is open, or the warm-up shows: then a quiet "Direkt starten" stands
/// at the row's other end.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.live,
    required this.muted,
    required this.onMute,
    required this.onStop,
    required this.hub,
    required this.onHub,
    required this.showsHub,
    this.start,
    this.onStart,
    this.startHelp = false,
  });

  final bool live, muted;
  final VoidCallback onMute, onStop;

  /// How far the menu is open.
  final Animation<double> hub;

  /// The menu's button; null: it takes no tap now.
  final VoidCallback? onHub;

  /// Whether the button shows (not during a conversation).
  final bool showsHub;

  /// "Direkt starten", while the warm-up shows: how far that is in (null:
  /// no warm-up now), what a tap does (null: it takes none now), and
  /// whether its English stands under it (A0–A1).
  final Animation<double>? start;
  final VoidCallback? onStart;
  final bool startHelp;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
      child: SizedBox(
        height: OrbSize.minTapTarget,
        child: Row(
          children: [
            if (start case final shown?)
              FadeTransition(
                opacity: shown,
                child: _DirectStart(onPressed: onStart, help: startHelp),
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
            if (showsHub) HubButton(open: hub, onPressed: onHub),
          ],
        ),
      ),
    );
  }
}

/// The warm-up's quiet way straight into the conversation: "Direkt
/// starten", words only, with its English under it for A0–A1.
class _DirectStart extends StatelessWidget {
  const _DirectStart({required this.onPressed, required this.help});

  final VoidCallback? onPressed;
  final bool help;

  @override
  Widget build(BuildContext context) {
    final quiet = context.colors.onSurfaceVariant;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      attributedLabel: german(WarmUpView.start),
      attributedHint: help ? english(WarmUpView.startEn) : null,
      excludeSemantics: true,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(OrbSize.minTapTarget / 2),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: OrbSize.minTapTarget,
            minWidth: OrbSize.minTapTarget,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.sm + 4),
            // (With large text the words grow as far as the row lets them.)
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    WarmUpView.start,
                    style: context.text.labelLarge?.copyWith(color: quiet),
                  ),
                  if (help)
                    Text(
                      WarmUpView.startEn,
                      style: context.text.bodySmall?.copyWith(
                        color: quiet,
                        fontSize: 12,
                        height: 1.2,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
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
