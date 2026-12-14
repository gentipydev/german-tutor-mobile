import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../learner/learner_profile.dart';
import '../live/mic_access.dart';
import '../live/mic_check.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../tutors/tutor_lines.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/rise.dart';
import '../widgets/speech_bubble.dart';
import '../widgets/spoken_language.dart';
import '../widgets/spoken_text.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_life.dart';
import '../widgets/tutor_orb.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';
import '../widgets/voice_glow.dart';
import 'line_player.dart';
import 'onboarding_lines.dart';

/// How the learner came to the mic page.
enum MicVisit {
  /// Straight after onboarding, before the first conversation.
  afterOnboarding,

  /// They tapped the orb to talk, and the mic wasn't allowed.
  fromOrb,
}

/// How the mic page ended ([MicScreen.onDone]).
enum MicOutcome {
  /// Nico heard them.
  heard,

  /// The mic is allowed, but he didn't hear them, and they went on anyway.
  wentOn,

  /// "Später": not asked for now.
  later,

  /// The mic isn't allowed, and they went on.
  denied;

  /// The mic is allowed: a conversation can start.
  bool get allowed => this == heard || this == wentOn;
}

/// Before the first conversation, Nico asks for the microphone himself, so
/// the system's one-time question never comes cold, and checks that he can
/// hear the learner: "Sag mal: „Hallo, Nico!“". It shows after onboarding
/// and whenever the orb is tapped while the mic isn't allowed (a learner
/// who reinstalled, said "Später" or said no).
///
/// He stays exactly where and as the page before left him ([TutorPresence],
/// [TutorStage]); only his words, in his speech bubble under him, and the
/// page's buttons or the orb come and go, as on the onboarding page, his
/// face the Lesson screen's moods and gestures, calm.
///
/// After a breath ([_breathMs]), by what the permission is ([MicAccess]):
/// - never asked: he asks ([MicScript.ask]) and two buttons come in on
///   "Mikrofon": "Mikrofon erlauben" (the system's question) and "Später"
///   (on without it);
/// - allowed: he asks for a hello ([MicScript.say]), and the orb under his
///   words listens, on the device only ([MicListener]); his voice moves it.
///   Heard ([HelloCheck]): "Super… ich höre dich gut!" ([MicScript.heard]),
///   and the page hands him on. Not heard in [_listenMs]: he says so
///   ([MicScript.quiet]): "Nochmal" listens again, "Weiter" goes on;
/// - turned down: he's fine with it ([MicScript.denied], or [MicScript.off] if
///   it was already off), with "Einstellungen öffnen" (the app's Settings
///   page) and "Weiter". Back from Settings with the mic allowed, he asks
///   for the hello.
///
/// His voice and the mic never overlap: every line loads before the mic
/// first opens, and none plays until it has closed (on iOS, loading a clip
/// sets the sound for the whole app; [RecordMicListener.close] sets it back).
///
/// Android's back goes on, as the page's own "go on" does. With reduce
/// motion the pauses stay, everything is in place at once, and he doesn't
/// look down or gesture.
class MicScreen extends StatefulWidget {
  const MicScreen({
    super.key,
    required this.visit,
    required this.onDone,
    this.presence,
    this.level,
    this.access,
    this.listener,
    this.voice,
  });

  final MicVisit visit;

  /// Called once the page has cleared its words away, leaving only Nico: the
  /// moment for the next page to take him over, in the same frame.
  final void Function(MicOutcome outcome) onDone;

  /// Nico, shared with the pages before and after; null keeps him to this
  /// page.
  final TutorPresence? presence;

  /// The learner's level, for English under his words (A0, A1, or unknown).
  final CefrLevel? level;

  /// The microphone permission; null is the device's ([MicAccess.platform]).
  final MicAccess? access;

  /// Makes the mic the page listens with; null opens the device's
  /// ([RecordMicListener]).
  final MicListener Function()? listener;

  /// Makes the clips he speaks with; null plays the recordings.
  final VoiceMaker? voice;

  @override
  State<MicScreen> createState() => _MicScreenState();
}

enum _Phase { opening, ask, requesting, listen, heard, quiet, denied }

class _MicScreenState extends State<MicScreen> with TickerProviderStateMixin {
  /// The breath: nothing new comes for this long after the page takes him
  /// over (the page before has just cleared its own words).
  static const _breathMs = 600;

  /// A line's words come in, then he says it this long after.
  static const _speakAtMs = 300;

  /// His bubble comes in over this long; the words leave over [_clearTime].
  static const _bubbleInMs = 200;
  static const _clearTime = Duration(milliseconds: 400);

  /// The buttons: in this long before the word they come in on, one after
  /// the other, taking taps once [_readyShare] of the way in.
  static const _buttonsLeadMs = 100;
  static const _readyShare = 0.6;

  /// He has asked: a moment later encouraging, and looking down at the
  /// buttons and back now and then, as onboarding's questions.
  static const _askHoldMs = 500;
  static const _lookDownGap = (
    Duration(milliseconds: 4000),
    Duration(milliseconds: 6000),
  );
  static const _lookDownDwell = Duration(milliseconds: 900);
  static const _lookDownHead = 0.75;

  /// A tap: his eyes go to it, and come back to the learner this soon.
  static const _eyesUpMs = 260;
  static const _eyeContact = Duration(seconds: 2);

  /// Something happened (he heard them, or didn't): he takes it in this
  /// long before he speaks.
  static const _takeInMs = 420;

  /// "Später": on this long after the tap (its nod lands first).
  static const _nextAfterMs = 600;

  /// After his last line: he settles to attentive this soon after his
  /// voice ends, and the page goes on this soon after it ends.
  static const _settleAfterMs = 200;
  static const _afterLastMs = 650;

  /// His last line can be tapped ahead of once its words have been up this
  /// long.
  static const _aheadAfterMs = 600;

  /// The orb comes in this long before the end of his "Sag mal…", and the
  /// mic opens this long after it (past the clip's tail).
  static const _orbLeadMs = 300;
  static const _micAfterMs = 250;
  static const _orbInMs = 450;

  /// How long the mic listens for a hello; a little longer if they're
  /// speaking when it's up.
  static const _listenMs = 7000;
  static const _overtimeMs = 1200;

  late final TutorPresence _nico = widget.presence ?? TutorPresence();

  /// What he says here.
  MicScript get _script => _nico.tutor.lines.mic;
  TutorLook get _look => _nico.look;
  late final MicAccess _access = widget.access ?? MicAccess.platform;
  late final LinePlayer _player = LinePlayer(
    lines: _script.all,
    lipSync: _nico.lipSync,
    voice: widget.voice,
    alive: () => mounted,
    onFace: _act,
  );

  final _gestures = StreamController<TutorGesture>.broadcast();
  final _ripples = StreamController<void>.broadcast();
  final _faceKey = GlobalKey();
  final _buttonsKey = GlobalKey();

  _Phase _phase = _Phase.opening;
  bool _begun = false;

  /// The words in his bubble; null before the first.
  OnboardingLine? _words;

  /// His light following his voice, as on the tutor page.
  late final VoiceGlowFollower _glow;

  /// The buttons under them, and the orb.
  _Buttons? _buttons;
  bool _orbShown = false;

  bool _said = false; // he has said the line that waits for a tap
  bool _leaving = false; // the words are on their way out
  bool _movedOn = false; // the page is handing him on
  VoidCallback? _ahead; // what a tap anywhere does
  int _quiets = 0; // the times he didn't hear them
  Timer? _nextTimer;

  TutorMood? _carried;
  TutorMood _base = TutorMood.attentive;
  Timer? _gestureWait;
  Timer? _lookDownTimer;
  Timer? _lookingDown;
  final _random = math.Random();

  // The mic.
  MicListener? _listener;
  StreamSubscription<MicChunk>? _mic;
  bool _opening = false; // the mic is opening
  bool _hearing = false; // it's open, and listened to
  bool _overtime = false;
  bool _paused = false; // closed while the app is hidden
  Timer? _window;
  Future<void> _closing = Future.value();
  final _check = HelloCheck();
  final _level = ValueNotifier<double>(0);
  double _target = 0;
  late final Ticker _levelTicker = createTicker(_tickLevel);
  Duration _lastTick = Duration.zero;
  late final AppLifecycleListener _lifecycle;
  bool _checkingBack = false; // reading the permission on the way back

  late final _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _bubbleInMs),
  );
  late final _clear = AnimationController(vsync: this, duration: _clearTime);
  late final _wordsStay = ReverseAnimation(
    CurvedAnimation(parent: _clear, curve: AppMotion.curve),
  );
  late final _bubbleShown = AnimationMin<double>(
    CurvedAnimation(parent: _reveal, curve: AppMotion.curveEnter),
    _wordsStay,
  );
  late final _buttonsIn = AnimationController(
    vsync: this,
    duration: AppMotion.enter + AppMotion.enterStep,
  );
  late final List<Animation<double>> _buttonIn = [
    for (var i = 0; i < 2; i++)
      CurvedAnimation(
        parent: _buttonsIn,
        curve: Interval(
          (AppMotion.enterStep * i).inMilliseconds /
              _buttonsIn.duration!.inMilliseconds,
          (AppMotion.enterStep * i + AppMotion.enter).inMilliseconds /
              _buttonsIn.duration!.inMilliseconds,
          curve: AppMotion.settle,
        ),
      ),
  ];
  late final _orbIn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _orbInMs),
  );

  TutorMood get _mood => _carried ?? _base;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: _resumed,
      onHide: _hidden,
      onShow: _shown,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_begun) {
      _begun = true;
      _start();
    } else if (context.reduceMotion) {
      if (_words != null) _reveal.value = 1;
      if (_buttons != null && _buttonsIn.value > 0) _buttonsIn.value = 1;
      if (_orbShown) _orbIn.value = 1;
      _stopLookingDown();
      _look.release();
    }
  }

  void _start() {
    // His light follows his voice, as on every page before (2026-12-12).
    _glow = VoiceGlowFollower(
      vsync: this,
      lipSync: _nico.lipSync,
      into: _nico.voiceGlow,
    );
    final carried = _nico.handedOverMood;
    _nico.handedOverMood = null;
    _look.natural = true;
    _look.autoGlances = false;
    if (carried != null) {
      // Taken over as the page before left him: nothing on him changes.
      _carried = carried;
    } else {
      _look.reset();
      _nico.lipSync.stop();
    }
    _player.prefetch(_script.all);
    final status = _access.status();
    // The breath, with reduce motion too: it's a pause, not motion.
    _player.at(_breathMs, () async {
      final known = await status;
      if (!mounted || _phase != _Phase.opening) return;
      _enter(known);
    });
  }

  /// The first thing he says, by what the permission is.
  void _enter(MicPermission permission) {
    switch (permission) {
      case MicPermission.granted:
        _toListen(voiced: true);
      case MicPermission.denied:
        _toDenied(_script.off);
      case MicPermission.unknown when _access.deniedThisRun:
        _toDenied(_script.off);
      case MicPermission.undetermined || MicPermission.unknown:
        _toAsk();
    }
  }

  // ---- What he says ---------------------------------------------------

  /// [line]'s words come in, in his bubble, with the [buttons] they bring
  /// (they come in with his voice).
  void _show(OnboardingLine line, {_Buttons? buttons, bool orb = false}) {
    _player.next();
    _player.spoken.start(line);
    _stopLookingDown();
    setState(() {
      _words = line;
      _buttons = buttons;
      _orbShown = orb;
      _leaving = false;
      _said = false;
      _ahead = null;
    });
    _clear.value = 0;
    _buttonsIn.value = 0;
    _orbIn.value = 0;
    _look
      ..autoGlances = false
      ..interestIn(null);
    if (context.reduceMotion) {
      _reveal.value = 1;
    } else {
      _reveal.forward(from: 0);
    }
  }

  /// He says [line], [_speakAtMs] after its words started coming in (at
  /// once with reduce motion, or with [now]), with [moments].
  void _speak(
    OnboardingLine line, {
    bool voiced = true,
    bool now = false,
    List<LineMoment> moments = const [],
  }) {
    Future<void> go() async {
      final run = _player.run;
      // Never over the mic: it closes first.
      await _closing;
      final loaded = voiced && await _player.ready(line);
      if (!mounted || run != _player.run) return;
      _setFace(() => _carried = null);
      _player.say(line, loaded, moments);
    }

    if (now || context.reduceMotion) {
      unawaited(go());
    } else {
      _player.lineAt(_speakAtMs, () => unawaited(go()));
    }
  }

  LineMoment _sure(int ms, VoidCallback run) => (at: ms, run: run, sure: true);

  /// A moment of his face as he speaks.
  void _act(FaceCue cue) {
    if (cue.mood case final mood?) _setFace(() => _base = mood);
    if (cue.gesture case final gesture?) _perform(gesture);
    if (cue.glance case final point? when !context.reduceMotion) {
      _look.lookAt(point, duration: const Duration(milliseconds: 850));
    }
  }

  /// The words on screen leave, up and out, then [then], unless something
  /// else has started by then.
  void _leaveTo(VoidCallback then) {
    _player.next();
    _player.stopVoice();
    _stopLookingDown();
    setState(() {
      _leaving = true;
      _ahead = null;
    });
    final run = _player.run;
    _clear.animateTo(1, duration: context.motion(_clearTime)).whenComplete(() {
      if (mounted && run == _player.run && !_movedOn) then();
    });
  }

  // ---- Asking for the mic ---------------------------------------------

  void _toAsk() {
    _phase = _Phase.ask;
    final line = _script.ask;
    _show(line, buttons: _Buttons.ask);
    _speak(
      line,
      moments: [
        _sure(line.chipsAt! - _buttonsLeadMs, _buttonsUp),
        _sure(line.end, _saidIt),
      ],
    );
  }

  /// "Mikrofon erlauben": the system's question.
  Future<void> _allow() async {
    if (_phase != _Phase.ask || _leaving) return;
    setState(() => _phase = _Phase.requesting);
    _tapped(TutorGesture.nod);
    final allowed = await _access.request();
    if (!mounted || _phase != _Phase.requesting || _movedOn) return;
    if (allowed) {
      _leaveTo(() => _toListen(voiced: true));
    } else {
      _leaveTo(() => _toDenied(_script.denied));
    }
  }

  /// "Später": on without the mic.
  void _later() {
    if (_phase != _Phase.ask || _leaving) return;
    _tapped(TutorGesture.nod);
    _nextTimer?.cancel();
    _nextTimer = Timer(const Duration(milliseconds: _nextAfterMs), () {
      if (mounted) _moveOn(MicOutcome.later);
    });
  }

  /// A button was tapped: he stops speaking, nods (or not), glances at it
  /// and looks back at the learner.
  void _tapped(TutorGesture? gesture) {
    _player.hush();
    _player.stopVoice();
    _stopLookingDown();
    _setFace(() {
      _carried = null;
      _base = TutorMood.encouraging;
    });
    if (gesture != null) _react(gesture);
    _look.tapped();
    _player.lineAt(_eyesUpMs, _eyesOnLearner);
  }

  // ---- Listening for a hello ------------------------------------------

  /// He asks for a hello (voiced: says it; else the words come back as they
  /// were), and the orb under them listens.
  void _toListen({required bool voiced}) {
    _phase = _Phase.listen;
    _check.reset();
    _overtime = false;
    final line = _script.say;
    _show(line, orb: !voiced);
    _eyesOnLearner();
    if (voiced) {
      _speak(
        line,
        moments: [
          _sure(math.max(0, line.end - _orbLeadMs), _orbUp),
          _sure(line.end, () {
            _said = true;
            _player.lineAt(_micAfterMs, () => unawaited(_openMic()));
          }),
        ],
      );
    } else {
      _said = true;
      _orbUp();
      unawaited(_openMic());
    }
  }

  void _orbUp() {
    if (!_orbShown) setState(() => _orbShown = true);
    if (_orbIn.value > 0 || _orbIn.isAnimating) return;
    if (context.reduceMotion) {
      _orbIn.value = 1;
    } else {
      _orbIn.forward(from: 0);
    }
  }

  /// Opens the mic, once every line has loaded and the last close is done.
  Future<void> _openMic() async {
    if (_phase != _Phase.listen || _opening || _mic != null || _paused) {
      return;
    }
    _opening = true;
    final run = _player.run;
    final MicListener listener;
    final Stream<MicChunk> stream;
    try {
      await _player.settled;
      await _closing;
      if (!_stillListening(run)) return;
      listener = _listener ??= (widget.listener ?? RecordMicListener.new)();
      stream = await listener.open();
    } catch (e) {
      debugPrint('MicScreen: the mic could not open: $e');
      _opening = false;
      if (!_stillListening(run)) return;
      await _micFailed();
      return;
    } finally {
      _opening = false;
    }
    if (!_stillListening(run)) {
      _closing = listener.close();
      return;
    }
    setState(() => _hearing = true);
    _mic = stream.listen(_onChunk, onDone: _micEnded);
    _window = Timer(const Duration(milliseconds: _listenMs), _windowOver);
    _lastTick = Duration.zero;
    if (!_levelTicker.isActive) unawaited(_levelTicker.start());
  }

  bool _stillListening(int run) =>
      mounted && run == _player.run && _phase == _Phase.listen && !_paused;

  void _onChunk(MicChunk chunk) {
    if (_phase != _Phase.listen) return;
    final heard = _check.add(chunk);
    _target = _check.voice;
    if (heard) _heardThem();
  }

  /// The mic stopped by itself (another app took it, a call came in): as if
  /// he didn't hear them.
  void _micEnded() {
    if (_mic == null || _phase != _Phase.listen || _paused) return;
    _notHeard();
  }

  /// The mic didn't open: turned off meanwhile, or taken by something else.
  Future<void> _micFailed() async {
    final permission = await _access.status();
    if (!mounted || _phase != _Phase.listen) return;
    if (permission == MicPermission.granted) {
      _notHeard();
    } else {
      _phase = _Phase.denied;
      _leaveTo(() => _toDenied(_script.off));
    }
  }

  void _windowOver() {
    if (_phase != _Phase.listen) return;
    if (_check.speaking && !_overtime) {
      _overtime = true;
      _window = Timer(const Duration(milliseconds: _overtimeMs), _windowOver);
      return;
    }
    _notHeard();
  }

  /// Closes the mic (if open), and puts the sound back for his voice.
  void _closeMic() {
    _window?.cancel();
    final mic = _mic;
    _mic = null;
    final wasOpen = mic != null || _opening;
    if (_hearing) setState(() => _hearing = false);
    _target = 0;
    final listener = _listener;
    if (listener == null || !wasOpen) return;
    // The page stops listening at once; the listener lets go of the mic.
    unawaited(mic?.cancel());
    _closing = listener.close();
  }

  void _tickLevel(Duration elapsed) {
    final dt = elapsed - _lastTick;
    _lastTick = elapsed;
    final current = _level.value;
    final tau = _target > current ? 0.12 : 0.45;
    final k = 1 - math.exp(-dt.inMicroseconds / 1e6 / tau);
    _level.value = (current + (_target - current) * k).clamp(0.0, 1.0);
    if (!_hearing && _level.value < 0.001) {
      _level.value = 0;
      _levelTicker.stop();
    }
  }

  /// He heard them: the orb answers, the mic closes, and he says so.
  void _heardThem() {
    _phase = _Phase.heard;
    _closeMic();
    _ripples.add(null);
    _react(TutorGesture.browFlash);
    _setFace(() => _base = TutorMood.encouraging);
    _said = false;
    _takeIn(_script.heard, () {
      final line = _script.heard;
      _speak(line, now: true, moments: [_sure(line.end, _lastSaid)]);
      _player.lineAt(
        _aheadAfterMs,
        () => setState(() => _ahead = () => _moveOn(MicOutcome.heard)),
      );
    });
  }

  /// He didn't hear them: the mic closes, and he says so (the first time;
  /// after that the words are enough), with "Nochmal" and "Weiter".
  void _notHeard() {
    _phase = _Phase.quiet;
    _closeMic();
    _quiets++;
    final voiced = _quiets == 1;
    _setFace(() => _base = TutorMood.attentive);
    _said = false;
    _takeIn(_script.quiet, buttons: _Buttons.quiet, () {
      final line = _script.quiet;
      if (voiced) {
        _speak(
          line,
          now: true,
          moments: [
            _sure(line.chipsAt! - _buttonsLeadMs, _buttonsUp),
            _sure(line.end, _saidIt),
          ],
        );
      } else {
        _buttonsUp();
        _saidIt();
      }
    });
  }

  /// Something happened: the words there leave while he takes it in
  /// ([_takeInMs], silent), then [line]'s come in, and [speak] has him say
  /// it.
  void _takeIn(OnboardingLine line, VoidCallback speak, {_Buttons? buttons}) {
    _player.spoken.start(line);
    _leaveTo(() => _swap(line, buttons));
    _player.lineAt(_takeInMs, speak);
  }

  /// [line]'s words take the place of the ones that just left, with their
  /// [buttons], for the line already under way.
  void _swap(OnboardingLine line, _Buttons? buttons) {
    setState(() {
      _words = line;
      _buttons = buttons;
      _orbShown = false;
      _leaving = false;
    });
    _clear.value = 0;
    _buttonsIn.value = 0;
    _orbIn.value = 0;
    if (context.reduceMotion) {
      _reveal.value = 1;
    } else {
      _reveal.forward(from: 0);
    }
  }

  /// "Nochmal": the mic listens again, his words as they were, silent.
  void _again() {
    if (_phase != _Phase.quiet || _leaving) return;
    _tapped(null);
    _leaveTo(() => _toListen(voiced: false));
  }

  /// "Weiter" after he didn't hear them: on, the mic allowed.
  void _goOnAllowed() {
    if (_phase != _Phase.quiet || _leaving) return;
    _tapped(null);
    _moveOn(MicOutcome.wentOn);
  }

  // ---- Turned down ----------------------------------------------------

  /// The mic isn't allowed: he's fine with it ([MicScript.denied] just now,
  /// [MicScript.off] before), with the way to Settings.
  void _toDenied(OnboardingLine line) {
    _phase = _Phase.denied;
    _show(line, buttons: _Buttons.denied);
    _speak(
      line,
      moments: [
        _sure(line.chipsAt! - _buttonsLeadMs, _buttonsUp),
        _sure(line.end, _saidIt),
      ],
    );
  }

  Future<void> _openSettings() async {
    if (_phase != _Phase.denied || _leaving) return;
    _tapped(TutorGesture.nod);
    await _access.openSettings();
  }

  void _goOnDenied() {
    if (_phase != _Phase.denied || _leaving) return;
    _tapped(null);
    _moveOn(MicOutcome.denied);
  }

  // ---- The app in the background ---------------------------------------

  /// Back in the app (from Settings, or the system's question): if the mic
  /// is allowed now, he asks for the hello.
  Future<void> _resumed() async {
    if (_phase != _Phase.ask && _phase != _Phase.denied) return;
    if (_checkingBack || _leaving || _movedOn) return;
    _checkingBack = true;
    final permission = await _access.status();
    _checkingBack = false;
    if (!mounted || _leaving || _movedOn) return;
    if (_phase != _Phase.ask && _phase != _Phase.denied) return;
    if (permission != MicPermission.granted) return;
    _tapped(TutorGesture.nod);
    _leaveTo(() => _toListen(voiced: true));
  }

  /// Hidden while listening: the mic closes, and opens again when shown.
  void _hidden() {
    if (_phase != _Phase.listen) return;
    _paused = true;
    _check.reset();
    _overtime = false;
    _closeMic();
  }

  void _shown() {
    if (!_paused) return;
    _paused = false;
    if (_phase == _Phase.listen && _said) unawaited(_openMic());
  }

  // ---- His face --------------------------------------------------------

  /// The buttons come in (once: his voice and its stall timer may both ask).
  void _buttonsUp() {
    if (_buttonsIn.isAnimating || _buttonsIn.value > 0) return;
    if (context.reduceMotion) {
      _buttonsIn.value = 1;
    } else {
      _buttonsIn.forward(from: 0);
    }
  }

  /// He has said what waits for a tap: a moment later encouraging, and
  /// looking down at the buttons now and then.
  void _saidIt() {
    if (_said) return;
    _said = true;
    _player.lineAt(_askHoldMs, () {
      if (_leaving || _movedOn) return;
      _setFace(() => _base = TutorMood.encouraging);
      _lookDown();
    });
  }

  /// His last line is through: he settles, then the page goes on.
  void _lastSaid() {
    if (_said) return;
    _said = true;
    _player.lineAt(
      _settleAfterMs,
      () => _setFace(() => _base = TutorMood.attentive),
    );
    _player.lineAt(_afterLastMs, () => _moveOn(MicOutcome.heard));
  }

  bool get _waitsForTap =>
      !_leaving &&
      !_movedOn &&
      (_phase == _Phase.ask ||
          _phase == _Phase.quiet ||
          _phase == _Phase.denied);

  void _lookDown() {
    _lookDownTimer?.cancel();
    if (!mounted || context.reduceMotion || !_waitsForTap) return;
    if (_look.activeSource != TutorLookSource.touch) {
      _look.presentToward(
        _buttonsKey,
        faceKey: _faceKey,
        dwell: _lookDownDwell,
        browLift: false,
        headShare: _lookDownHead,
      );
      _lookingDown?.cancel();
      _lookingDown = Timer(
        TutorLook.presentNudge + _lookDownDwell + TutorLook.presentEyesBack,
        () {},
      );
    }
    final (least, most) = _lookDownGap;
    _lookDownTimer = Timer(
      least + (most - least) * _random.nextDouble(),
      _lookDown,
    );
  }

  void _stopLookingDown() {
    _lookDownTimer?.cancel();
    if (_lookingDown?.isActive == true) _look.release();
    _lookingDown?.cancel();
  }

  void _eyesOnLearner() {
    if (context.reduceMotion) return;
    _look.lookAt(Offset.zero, duration: _eyeContact);
  }

  void _setFace(VoidCallback change) => setState(change);

  void _perform(TutorGesture gesture) {
    if (context.reduceMotion) return;
    if (GestureTurns.moves(gesture)) {
      _gestureWait?.cancel();
      _gestureWait = Timer(GestureTurns.reactionGap, () {});
    }
    _gestures.add(gesture);
  }

  /// A reaction, at once, unless his last gesture began too recently.
  void _react(TutorGesture gesture) {
    if (_gestureWait?.isActive == true) return;
    _perform(gesture);
  }

  // ---- Going on --------------------------------------------------------

  /// The page is done: the words leave, the mic is closed, and the next page
  /// takes him over (once).
  void _moveOn(MicOutcome outcome) {
    if (_movedOn) return;
    _movedOn = true;
    _nextTimer?.cancel();
    _player.next();
    _player.stopVoice();
    _stopLookingDown();
    _closeMic();
    setState(() {
      _leaving = true;
      _ahead = null;
    });
    final closing = _closing;
    unawaited(
      Future.wait([
        _clear
            .animateTo(1, duration: context.motion(_clearTime))
            .orCancel
            .catchError((Object _) {}),
        closing,
      ]).whenComplete(() => _handOver(outcome)),
    );
  }

  void _handOver(MicOutcome outcome) {
    if (!mounted) return;
    _nico.lipSync.stop();
    _look
      ..interestIn(null)
      ..release();
    _nico.handedOverMood = _mood;
    widget.onDone(outcome);
  }

  /// Android's back: the page's own way on from where it is.
  void _back() {
    switch (_phase) {
      case _Phase.opening || _Phase.ask:
        _moveOn(MicOutcome.later);
      case _Phase.listen || _Phase.quiet:
        _moveOn(MicOutcome.wentOn);
      case _Phase.heard:
        _moveOn(MicOutcome.heard);
      case _Phase.denied:
        _moveOn(MicOutcome.denied);
      case _Phase.requesting:
        break; // the system's question is up
    }
  }

  void _pointAt(Offset position) {
    if (_lookingDown?.isActive == true) {
      _lookingDown?.cancel();
      _look.release();
    }
    final box = _faceKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final face = box.localToGlobal(Offset.zero) & box.size;
    _look.pointAt(position, face, MediaQuery.sizeOf(context));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _nextTimer?.cancel();
    _gestureWait?.cancel();
    _lookDownTimer?.cancel();
    _lookingDown?.cancel();
    _window?.cancel();
    unawaited(_mic?.cancel());
    final listener = _listener;
    if (listener != null) unawaited(listener.close());
    _player.dispose();
    _glow.dispose();
    _gestures.close();
    _ripples.close();
    _levelTicker.dispose();
    _level.dispose();
    if (widget.presence == null) {
      _nico.dispose();
    } else {
      _nico.lipSync.stop();
    }
    _reveal.dispose();
    _clear.dispose();
    _buttonsIn.dispose();
    _orbIn.dispose();
    super.dispose();
  }

  // ---- The page ----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final words = _words;
    final hints = words?.hintFor(widget.level) != null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => _pointAt(e.position),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          excludeFromSemantics: true,
          onTap: () => _ahead?.call(),
          child: TutorStage(
            faceKey: _faceKey,
            bandRises: true,
            nico: AmbientGlow(
              drift: _nico.glowDrift,
              level: _nico.voiceGlow,
              child: TutorCharacter(
                key: _nico.face,
                figure: _nico.tutor.figure,
                talking: false,
                mood: _mood,
                gestures: _gestures.stream,
                look: _look,
                lipSync: _nico.lipSync,
                onTapReact: !_movedOn && _phase != _Phase.heard,
                calm: true,
                handingOver: _movedOn,
              ),
            ),
            band: IgnorePointer(
              ignoring: _leaving || _movedOn,
              child: words == null
                  ? const SizedBox.shrink()
                  : Rise(
                      progress: _wordsStay,
                      rise: -6,
                      child: _MicBand(
                        key: ValueKey(words),
                        text: words.text,
                        said: _player.spoken.of(words),
                        hint: words.hintFor(widget.level),
                        shown: _bubbleShown,
                        onAhead: _ahead,
                        controls: _controls(context, hints),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget? _controls(BuildContext context, bool hints) {
    if (_orbShown) {
      return _Listening(
        progress: _orbIn,
        hearing: _hearing,
        speaking: _hearing && _check.speaking,
        level: _level,
        ripples: _ripples.stream,
      );
    }
    final buttons = _buttons;
    if (buttons == null) return null;
    final (first, second) = switch (buttons) {
      _Buttons.ask => (
        _MicButton(
          text: 'Mikrofon erlauben',
          hint: hints ? 'Allow the microphone' : null,
          primary: true,
          icon: Icons.mic_rounded,
          onPressed: () => unawaited(_allow()),
        ),
        _MicButton(
          text: 'Später',
          hint: hints ? 'Later' : null,
          onPressed: _later,
        ),
      ),
      _Buttons.quiet => (
        _MicButton(
          text: 'Nochmal',
          hint: hints ? 'Try again' : null,
          primary: true,
          icon: Icons.refresh_rounded,
          onPressed: _again,
        ),
        _MicButton(
          text: 'Weiter',
          hint: hints ? 'Go on' : null,
          onPressed: _goOnAllowed,
        ),
      ),
      _Buttons.denied => (
        _MicButton(
          text: 'Einstellungen öffnen',
          hint: hints ? 'Open Settings' : null,
          primary: true,
          icon: Icons.settings_rounded,
          onPressed: () => unawaited(_openSettings()),
        ),
        _MicButton(
          text: 'Weiter',
          hint: hints ? 'Go on' : null,
          onPressed: _goOnDenied,
        ),
      ),
    };
    return Column(
      key: _buttonsKey,
      mainAxisSize: MainAxisSize.min,
      children: [
        _ButtonIn(progress: _buttonIn[0], ready: _readyShare, child: first),
        const SizedBox(height: Space.xs),
        _ButtonIn(progress: _buttonIn[1], ready: _readyShare, child: second),
      ],
    );
  }
}

/// The page's two choices at a time.
enum _Buttons { ask, quiet, denied }

/// His words in a bubble right under him, with their English for whoever
/// needs it, and under them the page's buttons or the listening orb. If it's
/// taller than the room under him (a small phone, big text), it shrinks to
/// fit rather than move him.
class _MicBand extends StatelessWidget {
  const _MicBand({
    super.key,
    required this.text,
    required this.said,
    required this.shown,
    this.hint,
    this.onAhead,
    this.controls,
  });

  final String text;

  /// How many of its words he has said ([SpokenText]).
  final ValueListenable<int> said;
  final String? hint;
  final Animation<double> shown;
  final VoidCallback? onAhead;
  final Widget? controls;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: Alignment.topCenter,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: constraints.maxWidth,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.lg,
                Space.sm,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SpeechBubble(
                    shown: shown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(
                          container: true,
                          attributedLabel: german(text),
                          liveRegion: true,
                          onTap: onAhead,
                          excludeSemantics: true,
                          child: SpokenText(
                            text,
                            said: said,
                            textAlign: TextAlign.center,
                            textWidthBasis: TextWidthBasis.longestLine,
                            style: context.text.bodyLarge?.copyWith(
                              color: context.colors.onSurface,
                            ),
                          ),
                        ),
                        if (hint case final hint?) ...[
                          const SizedBox(height: 4),
                          Semantics(
                            container: true,
                            attributedLabel: english(hint),
                            excludeSemantics: true,
                            child: Text(
                              hint,
                              textAlign: TextAlign.center,
                              textWidthBasis: TextWidthBasis.longestLine,
                              style: context.text.bodySmall?.copyWith(
                                color: context.colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (controls case final controls?) ...[
                    const SizedBox(height: Space.md),
                    controls,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A button coming in: it settles up into place, as onboarding's answers
/// do, and takes taps (and shows to screen readers) once it's
/// [ready] of the way in.
class _ButtonIn extends StatelessWidget {
  const _ButtonIn({
    required this.progress,
    required this.ready,
    required this.child,
  });

  final Animation<double> progress;
  final double ready;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) => IgnorePointer(
        ignoring: progress.value < ready,
        child: ExcludeSemantics(
          excluding: progress.value < ready,
          child: child,
        ),
      ),
      child: Rise(
        progress: progress,
        rise: AppMotion.enterRise,
        fromScale: AppMotion.enterScale,
        child: child,
      ),
    );
  }
}

/// One of the page's choices: German, with its English under it for a
/// learner who may need it. The first is a soft filled pill in the orb's
/// resting colour (onboarding's "Weiter"), the second a quiet text button.
class _MicButton extends StatelessWidget {
  const _MicButton({
    required this.text,
    required this.onPressed,
    this.hint,
    this.primary = false,
    this.icon,
  });

  final String text;
  final String? hint;
  final bool primary;
  final IconData? icon;
  final VoidCallback onPressed;

  static const minHeight = 48.0;

  @override
  Widget build(BuildContext context) {
    final label = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.sm,
          children: [
            if (icon case final icon?) Icon(icon, size: 20),
            // Large text wraps rather than overflow a narrow phone.
            Flexible(child: Text(text, textAlign: TextAlign.center)),
          ],
        ),
        if (hint case final hint?)
          Text(
            hint,
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(
              color: primary
                  ? context.colors.onPrimaryContainer.withValues(alpha: 0.75)
                  : context.colors.onSurfaceVariant,
            ),
          ),
      ],
    );
    final semantic = Semantics(
      attributedLabel: german(text),
      attributedHint: hint == null ? null : english(hint!),
      excludeSemantics: true,
      child: label,
    );
    const padding = EdgeInsets.symmetric(
      horizontal: Space.lg,
      vertical: Space.sm,
    );
    if (primary) {
      return FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: context.colors.primaryContainer,
          foregroundColor: context.colors.onPrimaryContainer,
          elevation: 0,
          minimumSize: const Size(0, minHeight),
          padding: padding,
        ),
        child: semantic,
      );
    }
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: context.colors.onSurfaceVariant,
        minimumSize: const Size(0, minHeight),
        padding: padding,
      ),
      child: semantic,
    );
  }
}

/// The orb listening for the learner's hello, with a word under it for
/// what it hears. It rises in ([progress]); it listens once the mic is open
/// ([hearing]), its light following their voice ([level]), and answers
/// with a wave when he has heard them ([ripples]).
class _Listening extends StatelessWidget {
  const _Listening({
    required this.progress,
    required this.hearing,
    required this.speaking,
    required this.level,
    required this.ripples,
  });

  final Animation<double> progress;
  final bool hearing, speaking;
  final ValueListenable<double> level;
  final Stream<void> ripples;

  /// Room for the orb's light around it.
  static const _room = OrbSize.diameter + 2 * OrbSize.waveReach;

  @override
  Widget build(BuildContext context) {
    final caption = !hearing
        ? ''
        : speaking
        ? 'Ich höre dich…'
        : 'Ich höre zu…';
    return Rise(
      progress: progress,
      rise: 12,
      fromScale: 0.85,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: _room,
            child: Center(
              child: ExcludeSemantics(
                child: TutorOrb(
                  state: hearing ? OrbState.listening : OrbState.idle,
                  level: level,
                  ripples: ripples,
                ),
              ),
            ),
          ),
          SizedBox(
            height: 20,
            child: Semantics(
              liveRegion: true,
              attributedLabel: caption.isEmpty ? null : german(caption),
              excludeSemantics: true,
              child: Text(
                caption,
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
