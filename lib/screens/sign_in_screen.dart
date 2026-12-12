import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../auth/sign_in_provider.dart';
import '../live/viseme_track.dart';
import '../live/voice_clip.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/app_toast.dart';
import '../widgets/rise.dart';
import '../widgets/sign_in_button.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';
import '../widgets/tutor_tilt.dart';
import '../widgets/voice_glow.dart';
import 'greetings.dart';

/// The first thing a new learner sees: Nico notices you, says hello and
/// invites you in, and the two ways in, round Google and Facebook buttons,
/// come in as he names them.
///
/// The intro plays once, at the pace of his speech:
/// - the warm glow blooms, and Nico fades in busy, glancing up and aside as
///   if reading;
/// - he looks around the room the other way, blinking as his eyes travel;
/// - he suddenly sees you: his eyes snap over and his head follows, a beat,
///   then the `hello` mood: a quick eyebrow flash and a smile that grows;
/// - he says the greeting out loud in his live voice, then "Ich bin Nico."
///   and "Melde dich mit Google oder Facebook an, dann können wir
///   sprechen.", his mouth shaping each sound (timed by hand: see
///   greetings.dart). The greeting and "Ich bin Nico." arrive as he says
///   them, like captions;
/// - just before "Google" he looks down to where the buttons come in, and
///   the round "G" pops in under his gaze as he says it. As he says
///   "Facebook" the row opens: the "f" slides out from behind the "G", the
///   pair staying centred. After "an," his eyes come back to you, then his
///   head, for "dann können wir sprechen".
///
/// Everything his words time runs off the recording's own position, so it
/// stays with his voice. Without his voice the page keeps fixed times and
/// is in place after about 4 s. The intro starts once his face can be seen:
/// on a cold start his face takes a moment to load and be drawn, and the
/// intro waits for it (at most 1.5 s), so he fades in as above rather than
/// popping in.
///
/// Then a finger anywhere aims him (his glow drifts the same way), a tap on
/// his face gets a gesture, and tilting the phone gives a subtle parallax.
/// The greeting follows the time of day. With reduce motion everything is in
/// place at once, and he says it straight away.
///
/// Since 2026-12-12 (first contact): his words sit right under him, where
/// every later page puts his words, not at the foot of the screen; his glow
/// warms and swells a little with his voice, as on the tutor page
/// ([TutorPresence.voiceGlow]); the one-time nudge sends a soft ring of light
/// out of each button; and a tap on one is felt.
///
/// Once the learner has signed in, the greeting rolls over to "Herzlich
/// willkommen!" as he says it ([Welcome]), his mouth following his voice as
/// before; "Ich bin Nico." and the buttons fade as it rolls in, so the
/// welcome stands alone. The moment is felt (a firm tap) and celebrated:
/// confetti bursts where the buttons were, over every page
/// ([WelcomeConfetti]), so it lands on the next one rather than being cut
/// off. A beat after he's said it, the words leave too, and the page hands
/// Nico, still smiling, to the next one ([onWelcomed]): he stays exactly
/// where and as he is ([TutorPresence], [TutorStage]).
class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    required this.onSignIn,
    this.onWelcomed,
    this.presence,
    this.clock,
    this.tiltEvents,
    this.voice,
  });

  /// Signs in with the provider tapped; resolves to false if the learner
  /// backed out.
  final Future<bool> Function(SignInProvider provider) onSignIn;

  /// Called once Nico has welcomed a learner who just signed in and the
  /// page has cleared its words away, leaving only him: the moment for the
  /// next page to take him over, in the same frame.
  final VoidCallback? onWelcomed;

  /// Nico, shared with the page he's handed to; null keeps him to this page.
  /// The same one for the page's whole life.
  final TutorPresence? presence;

  /// The time that picks the first greeting; null uses the device clock.
  final DateTime Function()? clock;

  /// Device tilt for the parallax; null uses the accelerometer. Tests pass
  /// an empty stream, so no sensor plugin starts.
  final Stream<AccelerometerEvent>? tiltEvents;

  /// Makes the clips Nico speaks with (the greeting, then the [Welcome]),
  /// from the asset path, his mouth and the clip's mouth track; null plays
  /// the recordings ([VoiceClip]). Tests pass silent ones.
  final VoiceClip Function(
    String asset,
    TutorLipSync lipSync, {
    VisemeTrack? track,
  })?
  voice;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

enum _Phase { ready, busy, welcome }

class _SignInScreenState extends State<SignInScreen>
    with TickerProviderStateMixin {
  // The intro's timeline, in ms after the screen opens.
  static const _introMs = 2500; // the glow, Nico and the greeting word
  static const _noticeMs = 1550; // after a look around, he sees you
  static const _expectMs = 1670; // his voice is about to come

  /// He starts talking a beat after he has seen you.
  static const _speakMs = 1970;

  /// His look around as he fades in: the Lesson demo's calm look around
  /// ([TutorLook.lookAround]), two moves, up and aside as if reading, then
  /// across the room the other way, until he sees you.
  static const _lookAroundMoves = 2;

  // His face on his first words (the user's brief, 2026-12-08): a brow
  // flash as the greeting word starts, a slow nod on "Nico" (no bounce: it
  // couldn't end before "Nico", the user's choice). The flash rises over
  // 117 ms, so it comes just before the word; the nod comes down onto the
  // stressed "Ni".
  static const _browLeadMs = 50;
  static const _nodLeadMs = 30;

  /// His one blink in the invitation comes this long into the pause of
  /// "an,", so his eyes shut and open again (150 ms) in its quiet.
  static const _pauseBlinkMs = 50;

  // How far ahead of his words their moments come. Captions and buttons
  // lead his voice a little, as captions do. The row opens a little
  // earlier, so the "f" is out as he says "Facebook". His eyes go to the
  // buttons before he names them, as people look at what they're about to
  // name.
  static const _captionLeadMs = 100;
  static const _rowLeadMs = 150;
  static const _lookLeadMs = 350;

  /// If his voice stalls, what it times comes anyway, this much late.
  static const _stallMs = 500;

  /// Without his voice (not loaded in time, or it can't play), the page
  /// keeps these times: "Ich bin Nico.", the "G", the row, and where he'd
  /// have finished.
  static const _wordsMs = 2400;

  /// The greeting word starts to rise (as he says it).
  static const _greetingRiseMs = 2050;
  static const _leadMs = 3150;
  static const _rowMs = 3600;
  static const _quietEndMs = 5300;

  /// The others take taps once they're mostly out from behind the first.
  static const _othersReadyMs = 300;

  /// Once he's finished: the device's tilt a moment later, so he keeps his
  /// eyes on you until then; later his first look down at the buttons,
  /// with the nudge if nobody has touched anything.
  static const _settleMs = 1000;
  static const _nudgeMs = 4000;

  /// While he waits for a sign-in (the user's brief, 2026-12-08): attentive,
  /// looking down at the buttons now and then, every 4 to 6 s at random,
  /// and back to the learner: the Lesson demo's Look down (eyes first, the
  /// lids with them, the head 75 % of the way, held 0.9 s).
  static const _lookDownGap = (
    Duration(milliseconds: 4000),
    Duration(milliseconds: 6000),
  );
  static const _lookDownDwell = Duration(milliseconds: 900);
  static const _lookDownHead = 0.75;

  /// How long he holds his look at the buttons while he names them: from
  /// his look down to the end of "an,", less the nudge [TutorLook.present]
  /// starts with.
  static final _namingDwell =
      Duration(
        milliseconds: Invitation.lookBack - Invitation.google + _lookLeadMs,
      ) -
      TutorLook.presentNudge;

  /// The intro waits for his face to show, at most this long. On a cold
  /// start it loads in 0.25 to 0.7 s and then takes up to 0.35 s more to be
  /// drawn (iPhone 17 Pro Max simulator, debug, 2026-12-02); started without
  /// it, the intro's fade had run before he could be seen, and he popped in
  /// just before its blink.
  static const _faceWaitMs = 1500;

  /// How long Nico welcomes a learner who just signed in, when his voice
  /// can't say it.
  static const _welcomeTime = Duration(milliseconds: 1600);

  /// A beat after he has said "Herzlich willkommen!", smiling, before the
  /// page moves on.
  static const _afterWelcomeMs = 500;

  /// Moving on, the welcome's words drift up and fade this long; then only
  /// Nico is left, to hand over.
  static const _clearTime = Duration(milliseconds: 400);

  /// How long Nico stays reassuring after a failed sign-in.
  static const _comfortTime = Duration(seconds: 3);

  /// The nudge's rings: each takes [_pingRingMs], the next setting off
  /// [_pingStepMs] after the one before.
  static const _pingRingMs = 1000;
  static const _pingStepMs = 140;
  static const _pingMs = _pingRingMs + _pingStepMs;

  static const _failedTitle = 'Hoppla!';
  static const _failed = "Sign-in didn't work. Please try again.";

  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _introMs),
  );
  late final _glowIn = _span(0, 900);
  // His fade starts just above 0, unseen, so his face is drawn from the
  // moment it loads: its first drawing takes a moment, which passes before
  // the intro starts ([_start]).
  late final _nicoIn = _span(150, 850).drive(Tween(begin: 1 / 255, end: 1.0));
  // The greeting rises as he says it ("Ha-" starts 0.45 s into the hello).
  late final _greetingIn = _span(_greetingRiseMs, 2500);

  /// "Ich bin Nico.", a word every 0.1 s. Started when he gets to it, so
  /// it has its own clock (see [_speak]).
  late final _captions = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );
  late final _wordsIn = [
    for (var i = 0; i < 3; i++)
      CurvedAnimation(
        parent: _captions,
        curve: Interval(
          i * 100 / 600,
          (i * 100 + 400) / 600,
          curve: AppMotion.curveEnter,
        ),
      ),
  ];

  /// The first button pops in as he says its name.
  late final _lead = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );
  late final _leadIn = CurvedAnimation(
    parent: _lead,
    curve: AppMotion.curveEnter,
  );

  /// The row opens as he says the second: on the curve the label pill used
  /// to grow on, the others fading in as they come out from behind the
  /// first.
  late final _row = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  late final _rowOpen = CurvedAnimation(parent: _row, curve: AppMotion.curve);
  late final _othersIn = CurvedAnimation(
    parent: _row,
    curve: const Interval(0, 350 / 450, curve: AppMotion.curveEnter),
  );

  /// The one-time "go on" nudge: the buttons breathe once, and a soft ring
  /// of light goes out from each, one after the other ([_ping]).
  late final _nudge = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );
  late final _ping = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _pingMs),
  );
  late final _nudgeScale = _nudge.drive(
    TweenSequence([
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 1.03,
        ).chain(CurveTween(curve: AppMotion.curve)),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.03,
          end: 1.0,
        ).chain(CurveTween(curve: AppMotion.curve)),
        weight: 1,
      ),
    ]),
  );

  /// The page's words leaving once the welcome is over (see [_moveOn]).
  late final _clear = AnimationController(vsync: this, duration: _clearTime);
  late final _wordsStay = ReverseAnimation(
    CurvedAnimation(parent: _clear, curve: AppMotion.curve),
  );

  /// Nico: his face, gaze, mouth and glow, handed on to the next page.
  late final TutorPresence _nico = widget.presence ?? TutorPresence();
  TutorLook get _look => _nico.look;

  /// Nico's mouth, while his voice has it.
  TutorLipSync get _lipSync => _nico.lipSync;

  late final _tilt = TutorTilt(_look, events: widget.tiltEvents);

  /// His light following his voice, as on the tutor page.
  late final _glow = VoiceGlowFollower(
    vsync: this,
    lipSync: _lipSync,
    into: _nico.voiceGlow,
  );
  final _gestures = StreamController<TutorGesture>.broadcast();
  final _faceKey = GlobalKey();
  final _rowKey = GlobalKey();
  final _timers = <Timer>[];

  late final _greeting = greetingFor((widget.clock ?? DateTime.now)());

  /// Nico saying [_greeting], "Ich bin Nico." and the [Invitation], and
  /// whether it loaded (null while loading).
  late final VoiceClip _voice = (widget.voice ?? VoiceClip.new)(
    _greeting.clip,
    _lipSync,
    track: _greeting.mouth,
  );
  bool? _voiceLoaded;
  late final Future<bool> _voiceLoading;

  /// Nico saying "Herzlich willkommen!", ready before anyone has signed in,
  /// and whether it loaded (null while loading).
  late final VoiceClip _welcomeVoice = (widget.voice ?? VoiceClip.new)(
    Welcome.clip,
    _lipSync,
    track: Welcome.mouth,
  );
  bool? _welcomeLoaded;

  _Phase _phase = _Phase.ready;
  bool _started = false;
  bool _introBegun = false; // his face can be seen: the intro has started
  final _ready = <SignInProvider>{}; // it's there: taps sign in
  SignInProvider? _busyWith; // the sign-in running
  bool _rowOpening = false; // the row has started to open
  bool _said = false; // he has said it all, or stopped
  bool _settled = false; // the intro is over
  bool _touched = false; // the learner has touched the screen
  bool _movedOn = false; // the welcome is over

  /// A mood over the resting one: comfort, after a failed sign-in.
  TutorMood? _beat;
  Timer? _beatTimer;

  /// His looks down at the buttons while he waits: the next one, and the
  /// one running (a finger lets go of it).
  Timer? _lookDownTimer;
  Timer? _lookingDown;
  final _random = math.Random();

  /// The "sign-in didn't work" toast, while it shows.
  ToastHandle? _toast;

  Animation<double> _span(
    int fromMs,
    int toMs, {
    Curve curve = AppMotion.curveEnter,
  }) => CurvedAnimation(
    parent: _intro,
    curve: Interval(fromMs / _introMs, toMs / _introMs, curve: curve),
  );

  /// The Lesson demo's moods (the user's brief, 2026-12-08): neutral until
  /// he has said it all, then attentive while he waits, also while a
  /// sign-in runs (calm: the sheet is open); reassuring for a moment after
  /// one fails; welcome when it works, its closed smile and small bounce,
  /// settling into encouraging as its words leave.
  TutorMood get _mood => switch (_phase) {
    _Phase.busy => TutorMood.attentive,
    _Phase.welcome => _movedOn ? TutorMood.encouraging : TutorMood.welcome,
    _Phase.ready => _beat ?? (_said ? TutorMood.attentive : TutorMood.neutral),
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A build always follows, so these set fields without setState.
    if (!_started) {
      _started = true;
      _start();
    } else if (context.reduceMotion) {
      _finishIntro();
    } else if (_settled) {
      _tilt.start();
    }
  }

  void _start() {
    _glow; // (made now, so it follows his voice from the first word)
    // A Nico handed back by another page (after signing out) starts afresh,
    // still out of sight: looking ahead, quiet, and without idle glances.
    // His look moves as on the Lesson screen's demo: the eyes lead, the
    // head follows them, eased.
    _look
      ..reset()
      ..autoGlances = false
      ..natural = true;
    _lipSync.stop();
    _nico.handedOverMood = null;
    _welcomeVoice.load().then((loaded) {
      if (mounted) _welcomeLoaded = loaded;
    });
    _voiceLoading = _voice.load()
      ..then((loaded) {
        if (mounted) _voiceLoaded = loaded;
      });
    if (context.reduceMotion) {
      _finishIntro();
      _sayAtOnce();
      return;
    }
    if (!TutorCharacter.loads || TutorCharacter.shownAt(_nico.face)) {
      _beginIntro();
      return;
    }
    // His face isn't shown yet (a cold start: it's loading, then drawn unseen
    // for a moment, see [_nicoIn]): the intro waits for it ([_faceShown]),
    // so he fades in glancing up and aside as it was made to, rather than
    // popping in late, just before its blink. A face handed over as it is
    // counts once this page has it; and the intro doesn't wait for longer
    // than [_faceWaitMs].
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && TutorCharacter.shownAt(_nico.face)) _beginIntro();
    });
    _at(_faceWaitMs, _beginIntro);
  }

  /// His face shows: the intro starts, if it was waiting for it.
  void _faceShown() {
    if (mounted) _beginIntro();
  }

  /// With reduce motion there's no intro to wait for: he says it as soon as
  /// he can, and waits attentive once he has.
  void _sayAtOnce() {
    _voiceLoading.then((loaded) {
      if (!mounted || _phase != _Phase.ready) return;
      if (!loaded) {
        _saidIt();
        return;
      }
      _voice.play(
        cues: [ClipCue(_greeting.invitationAt(Invitation.end), _saidIt)],
      );
    });
  }

  /// The intro, from the moment his face can be seen (once).
  void _beginIntro() {
    if (_introBegun || !mounted) return;
    _introBegun = true;
    if (context.reduceMotion) {
      // Reduce motion came on while his face loaded: everything is in place
      // already ([didChangeDependencies]).
      _finishIntro();
      _sayAtOnce();
      return;
    }
    // Busy as he fades in, neutral: a calm look around (the Lesson demo's),
    // up and aside as if reading, then across the room the other way,
    // which brings a blink of its own (people blink with a large gaze
    // shift)...
    _look.lookAround(
      moves: _lookAroundMoves,
      hold: const Duration(milliseconds: _noticeMs ~/ _lookAroundMoves),
      firstSide: 1,
    );
    _intro.forward();
    // ...and suddenly sees you: his eyes snap over, his head follows.
    _at(_noticeMs, _look.notice);
    // A beat later his voice is about to come: the mouth is its from here.
    _at(_expectMs, () {
      if (_voiceLoaded == true && _phase == _Phase.ready) _lipSync.expect();
    });
    _at(_speakMs, _speak);
  }

  /// A brow flash as the greeting word starts.
  void _browFlash() => _gesture(TutorGesture.browFlash);

  /// One slow nod on "Nico".
  void _nod() => _gesture(TutorGesture.nod);

  /// One blink in a pause of his line (the face drops it if it's too soon
  /// after another, `TutorCharacter.calm`).
  void _blinkInPause() => _gesture(TutorGesture.blink);

  void _gesture(TutorGesture gesture) {
    if (!mounted || _phase != _Phase.ready || context.reduceMotion) return;
    _gestures.add(gesture);
  }

  /// He says it all, and what his words time comes as he gets to it, read
  /// off the player: "Ich bin Nico.", his look down at the buttons, the "G"
  /// with "Google", the row with "Facebook". Without his voice (not loaded
  /// yet, or it can't play) the page keeps its own times.
  void _speak() {
    if (_voiceLoaded != true || _phase != _Phase.ready) {
      _lipSync.stop();
      _keepTime();
      return;
    }
    final greeting = _greeting;
    final timed = [
      (
        Duration(milliseconds: greeting.introAt - _captionLeadMs),
        _showIntroduction,
      ),
      (greeting.invitationAt(Invitation.google - _captionLeadMs), _showLead),
      (greeting.invitationAt(Invitation.facebook - _rowLeadMs), _openRow),
      (greeting.invitationAt(Invitation.end), _saidIt),
    ];
    _voice.play(
      cues: [
        for (final (at, run) in timed) ClipCue(at, run),
        ClipCue(
          greeting.invitationAt(Invitation.google - _lookLeadMs),
          () => _lookAtButtons(_namingDwell),
        ),
        // His face with his words (no stall timers: not for words unsaid).
        ClipCue(
          Duration(milliseconds: greeting.wordAt - _browLeadMs),
          _browFlash,
        ),
        ClipCue(Duration(milliseconds: greeting.nameAt - _nodLeadMs), _nod),
        // A long pause in the greeting take gets its one blink.
        if (greeting.pauseAt case final at?)
          ClipCue(Duration(milliseconds: at), _blinkInPause),
        // The invitation's one blink: in the pause of "an,", as his eyes
        // come back from the buttons.
        ClipCue(
          greeting.invitationAt(Invitation.lookBack + _pauseBlinkMs),
          _blinkInPause,
        ),
      ],
    );
    // If his voice stalls, the page doesn't wait for it.
    for (final (at, run) in timed) {
      _at(at.inMilliseconds + _stallMs, run);
    }
  }

  /// The page's own times, when his voice can't set them: the brow flash as
  /// the greeting word rises, the nod as "Nico." comes in.
  void _keepTime() {
    int fromNow(int ms) => ms - _speakMs;
    _at(fromNow(_greetingRiseMs - _browLeadMs), _browFlash);
    _at(fromNow(_wordsMs + 200 - _nodLeadMs), _nod);
    _at(fromNow(_wordsMs), _showIntroduction);
    _at(
      fromNow(_leadMs - _lookLeadMs),
      () => _lookAtButtons(TutorLook.presentDwell),
    );
    _at(fromNow(_leadMs), _showLead);
    _at(fromNow(_rowMs), _openRow);
    _at(fromNow(_quietEndMs), _saidIt);
  }

  /// "Ich bin Nico." comes in (once: a cue and its stall timer may both
  /// ask, and a second start would re-time it).
  void _showIntroduction() {
    if (_captions.status == AnimationStatus.dismissed) _captions.forward();
  }

  /// The first button pops in and takes taps (once: a cue and its stall
  /// timer may both ask).
  void _showLead() {
    final first = SignInProvider.values.first;
    if (_ready.contains(first)) return;
    setState(() => _ready.add(first));
    _lead.forward();
  }

  /// The row opens, the others sliding out from behind the first; they
  /// take taps once they're mostly out.
  void _openRow() {
    if (_rowOpening) return;
    _rowOpening = true;
    _showLead();
    _row.forward();
    _at(
      _othersReadyMs,
      () => setState(() => _ready.addAll(SignInProvider.values)),
    );
  }

  /// He looks down at the buttons and holds it for [dwell], then his eyes
  /// come back to you, then his head ([TutorLook.present]). No brow lift:
  /// brows lower when looking down.
  void _lookAtButtons(Duration dwell) {
    if (_phase != _Phase.ready || context.reduceMotion) return;
    _look.presentToward(
      _rowKey,
      faceKey: _faceKey,
      dwell: dwell,
      browLift: false,
      headShare: _lookDownHead,
    );
  }

  /// He has said it all, or stopped: attentive from now on (300 ms blend),
  /// the device's tilt a little later, then his first look down at the
  /// buttons, with the nudge.
  void _saidIt() {
    if (_said) return;
    if (mounted) setState(() => _said = true);
    _at(_settleMs, _settle);
    _at(_nudgeMs, _firstLookDown);
  }

  /// Everything in place at once (reduce motion, also if turned on mid-way).
  void _finishIntro() {
    _intro.value = 1;
    _captions.value = 1;
    _lead.value = 1;
    _row.value = 1;
    _rowOpening = true;
    _tilt.stop();
    _ready.addAll(SignInProvider.values);
    _settled = true;
  }

  /// The device's tilt starts once he has finished, so he keeps his eyes on
  /// you until then. No idle glances and no eye shifts toward the buttons
  /// (looking down lowers his lids): he waits with his eyes on you, looking
  /// down at the buttons now and then ([_lookDown]).
  void _settle() {
    setState(() => _settled = true);
    if (!context.reduceMotion) _tilt.start();
  }

  /// His first look down at the buttons once he has finished. If nobody has
  /// touched anything, they breathe once as he does: one gentle "go on".
  void _firstLookDown() {
    if (_phase != _Phase.ready || context.reduceMotion) return;
    if (!_touched) {
      _nudge.forward(from: 0);
      _ping.forward(from: 0);
    }
    _lookDown();
  }

  /// While he waits for a sign-in: a look down at the buttons and back to
  /// the learner, again 4 to 6 s later ([_lookDownGap]). Not while a finger
  /// aims him.
  void _lookDown() {
    _lookDownTimer?.cancel();
    if (!mounted || _phase != _Phase.ready || context.reduceMotion) return;
    if (_look.activeSource != TutorLookSource.touch) {
      _look.presentToward(
        _rowKey,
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
    _nextLookDown();
  }

  /// The next look down, 4 to 6 s from now.
  void _nextLookDown() {
    _lookDownTimer?.cancel();
    final (least, most) = _lookDownGap;
    _lookDownTimer = Timer(
      least + (most - least) * _random.nextDouble(),
      _lookDown,
    );
  }

  /// No more looks down (a sign-in has started).
  void _stopLookingDown() {
    _lookDownTimer?.cancel();
    _lookingDown?.cancel();
  }

  /// Runs [action] [ms] from now (from the intro's start, when called by
  /// [_beginIntro]).
  void _at(int ms, VoidCallback action) => _timers.add(
    Timer(Duration(milliseconds: ms), () {
      if (mounted) action();
    }),
  );

  /// Call inside setState.
  void _setBeat(TutorMood mood, Duration hold) {
    _beatTimer?.cancel();
    _beat = mood;
    _beatTimer = Timer(hold, () {
      if (mounted) setState(() => _beat = null);
    });
  }

  /// Any touch on the screen aims him, measured from his face, so the top
  /// corners mean "up-left" / "up-right".
  void _pointAt(Offset position) {
    _touched = true;
    // A finger takes his eyes from a look down at the buttons.
    if (_lookingDown?.isActive == true) {
      _lookingDown?.cancel();
      _look.release();
    }
    final box = _faceKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final face = box.localToGlobal(Offset.zero) & box.size;
    _look.pointAt(position, face, MediaQuery.sizeOf(context));
  }

  Future<void> _signIn(SignInProvider provider) async {
    if (_phase != _Phase.ready) return;
    _touched = true;
    setState(() {
      _phase = _Phase.busy;
      _busyWith = provider;
      _beatTimer?.cancel();
      _beat = null;
    });
    _toast?.dismiss();
    // He stops mid-sentence. What his words were still to bring comes now,
    // and his look at the buttons ends: attentive and calm while the
    // sign-in runs (its sheet open), his eyes on you, no gestures.
    unawaited(_voice.stop());
    _openRow();
    _saidIt();
    _stopLookingDown();
    _look
      ..release()
      ..autoGlances = false
      ..interestIn(null);
    try {
      final signedIn = await widget.onSignIn(provider);
      if (!mounted) return;
      if (signedIn) {
        _welcomeIn();
      } else {
        setState(() => _phase = _Phase.ready);
        _nextLookDown();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.ready;
        _setBeat(TutorMood.reassuring, _comfortTime);
      });
      _nextLookDown();
      _toast = showToast(
        context,
        tone: ToastTone.error,
        title: _failedTitle,
        message: kDebugMode ? '$_failed\n$e' : _failed,
      );
    }
  }

  /// "Herzlich willkommen!" rolls in as he says it; a beat after he has
  /// said it, the page moves on. Without his voice it's a silent welcome of
  /// [_welcomeTime].
  void _welcomeIn() {
    final voiced = _welcomeLoaded == true;
    setState(() => _phase = _Phase.welcome);
    // The moment they're in: felt, and celebrated with confetti that plays
    // to its end over whatever page comes next.
    HapticFeedback.mediumImpact();
    if (!context.reduceMotion) _celebrate();
    if (!voiced) {
      _at(_welcomeTime.inMilliseconds, _moveOn);
      return;
    }
    _welcomeVoice.play(
      cues: [
        ClipCue(
          const Duration(milliseconds: Welcome.end),
          () => _at(_afterWelcomeMs, _moveOn),
        ),
      ],
    );
    // If his voice stalls, the page doesn't wait for it.
    _at(Welcome.end + _stallMs + _afterWelcomeMs, _moveOn);
  }

  /// Confetti bursts from where the buttons were, under the welcome, over
  /// everything: it isn't the page's, so the page handing Nico on doesn't
  /// cut it off mid-air (until 2026-12-12 it faded out with the words, 1.8 s
  /// into its 5 s); it lands, fades at its very end and is gone.
  void _celebrate() {
    final row = _rowKey.currentContext?.findRenderObject() as RenderBox?;
    if (row == null || !row.hasSize) return;
    final centre = row.localToGlobal(row.size.center(Offset.zero));
    WelcomeConfetti.burst(context, centre: centre);
  }

  /// The welcome is over (once: his voice and its stall timer may both ask):
  /// he settles into a friendly, encouraging face as the words drift up and
  /// fade, then the page hands Nico over.
  void _moveOn() {
    if (_movedOn) return;
    setState(() => _movedOn = true);
    _clear
        .animateTo(1, duration: context.motion(_clearTime))
        .whenComplete(_handOver);
  }

  /// Only Nico is left: the next page takes him over as he is, in the mood
  /// the welcome left him in, so his face doesn't change as it does. His
  /// mouth goes over at rest (it is, unless his voice stalled mid-word).
  void _handOver() {
    if (!mounted) return;
    unawaited(_welcomeVoice.stop());
    _lipSync.stop();
    _nico.handedOverMood = _mood;
    widget.onWelcomed?.call();
  }

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _beatTimer?.cancel();
    _stopLookingDown();
    _toast?.dismiss();
    _tilt.dispose();
    _glow.dispose();
    _gestures.close();
    unawaited(_voice.dispose());
    unawaited(_welcomeVoice.dispose());
    if (widget.presence == null) {
      _nico.dispose();
    } else {
      // He lives on on the next page: not with his mouth stuck mid-word.
      _lipSync.stop();
    }
    _intro.dispose();
    _captions.dispose();
    _lead.dispose();
    _row.dispose();
    _nudge.dispose();
    _ping.dispose();
    _clear.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final welcome = _phase == _Phase.welcome;
    // The welcome stands alone: the introduction and the buttons fade as it
    // rolls in, keeping their space so nothing shifts.
    Widget fadeForWelcome(Widget child) => AnimatedOpacity(
      opacity: welcome ? 0 : 1,
      duration: context.motion(_GreetingWord._roll),
      curve: AppMotion.curve,
      child: child,
    );
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _pointAt(e.position),
      onPointerMove: (e) => _pointAt(e.position),
      child: TutorStage(
        faceKey: _faceKey,
        // His words come in right under him, as every later page's do, not at
        // the foot of the screen (since he was made smaller, 2026-12-10, that
        // left an empty stretch between him and what he says).
        bandRises: true,
        nico: AmbientGlow(
          drift: _nico.glowDrift,
          reveal: _glowIn,
          level: _nico.voiceGlow,
          child: Rise(
            progress: _nicoIn,
            rise: 20,
            child: TutorCharacter(
              key: _nico.face,
              talking: false,
              mood: _mood,
              gestures: _gestures.stream,
              look: _look,
              lipSync: _lipSync,
              // The whole screen tracks touches (above), so the face itself
              // only reacts to taps; not while a sign-in runs (no gestures).
              onTapReact: _phase == _Phase.ready,
              onShown: _faceShown,
              // Login's manner: calm blinks, one gesture at a time, only the
              // Lesson demo's.
              calm: true,
            ),
          ),
        ),
        // Moving on, the words leave the way the greeting's old word does
        // when the welcome rolls in: up and out.
        band: Rise(
          progress: _wordsStay,
          rise: -6,
          child: SizedBox.expand(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.sm,
                  Space.lg,
                  0,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Rise(
                      progress: _greetingIn,
                      rise: 8,
                      fromScale: 0.96,
                      child: _GreetingWord(
                        text: welcome ? Welcome.text : _greeting.text,
                      ),
                    ),
                    const SizedBox(height: Space.xs),
                    fadeForWelcome(_Introduction(words: _wordsIn)),
                    const SizedBox(height: Space.xl),
                    // The buttons give way to confetti under the welcome
                    // ([_celebrate]).
                    fadeForWelcome(
                      _SignInRow(
                        key: _rowKey,
                        open: _rowOpen,
                        children: [
                          for (final (i, provider)
                              in SignInProvider.values.indexed)
                            ScaleTransition(
                              scale: _nudgeScale,
                              child: Rise(
                                progress: i == 0 ? _leadIn : _othersIn,
                                fromScale: i == 0 ? 0.6 : 0.8,
                                child: IgnorePointer(
                                  ignoring: !_ready.contains(provider),
                                  child: _Ping(
                                    progress: _ping,
                                    from: i * _pingStepMs / _pingMs,
                                    to:
                                        (i * _pingStepMs + _pingRingMs) /
                                        _pingMs,
                                    child: SignInButton(
                                      provider: provider,
                                      // One sign-in at a time: the other
                                      // dims.
                                      onPressed: _phase == _Phase.ready
                                          ? () => _signIn(provider)
                                          : null,
                                      busy:
                                          _phase == _Phase.busy &&
                                          _busyWith == provider,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A soft burst of confetti where the sign-in buttons were, under
/// "Herzlich willkommen!" ([burst]). It plays once, over everything (the
/// root overlay), so the page handing Nico on to the next doesn't cut it off
/// mid-air: it lands, fades over its last moments, and takes itself away.
/// The colours are the app's soft palette, baked into the asset (see
/// pubspec.yaml).
class WelcomeConfetti extends StatefulWidget {
  const WelcomeConfetti._({required this.centre, required this.onDone});

  static const asset = 'assets/lottie/welcome_confetti.json';

  /// The burst's width as a share of the screen's; its height follows the
  /// animation's 16:9 frame.
  static const widthFactor = 0.8;

  /// It fades over this last share of its run.
  static const _fadeShare = 0.18;

  /// If it can't load or play, it's taken away after this long anyway.
  static const _atMost = Duration(seconds: 8);

  /// Bursts once around [centre] (in global coordinates), over every page.
  static void burst(BuildContext context, {required Offset centre}) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    late final OverlayEntry entry;
    var gone = false;
    entry = OverlayEntry(
      builder: (_) => WelcomeConfetti._(
        centre: centre,
        onDone: () {
          if (gone) return;
          gone = true;
          entry.remove();
        },
      ),
    );
    overlay.insert(entry);
  }

  final Offset centre;
  final VoidCallback onDone;

  @override
  State<WelcomeConfetti> createState() => _WelcomeConfettiState();
}

class _WelcomeConfettiState extends State<WelcomeConfetti>
    with SingleTickerProviderStateMixin {
  late final _run = AnimationController(vsync: this);
  late final Timer _atMost = Timer(WelcomeConfetti._atMost, widget.onDone);

  @override
  void initState() {
    super.initState();
    _atMost; // (started now)
  }

  @override
  void dispose() {
    _atMost.cancel();
    _run.dispose();
    super.dispose();
  }

  void _loaded(LottieComposition composition) {
    if (!mounted) return;
    _run
      ..duration = composition.duration
      ..forward().whenComplete(() {
        if (mounted) widget.onDone();
      });
  }

  @override
  Widget build(BuildContext context) {
    final width =
        MediaQuery.sizeOf(context).width * WelcomeConfetti.widthFactor;
    final height = width * 9 / 16;
    return Positioned(
      left: widget.centre.dx - width / 2,
      top: widget.centre.dy - height / 2,
      width: width,
      height: height,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _run,
              builder: (context, child) => Opacity(
                opacity: ((1 - _run.value) / WelcomeConfetti._fadeShare).clamp(
                  0.0,
                  1.0,
                ),
                child: child,
              ),
              child: Lottie.asset(
                WelcomeConfetti.asset,
                controller: _run,
                onLoaded: _loaded,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A sign-in button's "tap me" ring: a soft ring of light that goes out
/// from its edge and fades, once, as [progress] runs from [from] to [to]
/// (shares of its run). It paints outside the button and takes no room.
class _Ping extends StatelessWidget {
  const _Ping({
    required this.progress,
    required this.from,
    required this.to,
    required this.child,
  });

  final Animation<double> progress;
  final double from, to;
  final Widget child;

  /// How far past the button's edge the ring travels: less than half the
  /// gap between two buttons, so two rings never cross.
  static const _reach = 10.0;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.primary;
    return CustomPaint(
      painter: _PingPainter(
        progress: CurvedAnimation(
          parent: progress,
          curve: Interval(from, to.clamp(0.0, 1.0)),
        ),
        color: color,
      ),
      child: child,
    );
  }
}

class _PingPainter extends CustomPainter {
  _PingPainter({required this.progress, required this.color})
    : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0 || t >= 1) return;
    final out = Curves.easeOutCubic.transform(t);
    // A soft ring of light rather than a drawn line.
    canvas.drawCircle(
      size.center(Offset.zero),
      size.shortestSide / 2 + _Ping._reach * out,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * (1 - 0.4 * t)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2)
        ..color = color.withValues(alpha: 0.38 * (1 - t)),
    );
  }

  @override
  bool shouldRepaint(_PingPainter old) =>
      old.progress != progress || old.color != color;
}

/// German text for screen readers, so it's read with a German voice.
AttributedString _german(String text) => AttributedString(
  text,
  attributes: [
    LocaleStringAttribute(
      range: TextRange(start: 0, end: text.length),
      locale: const Locale('de'),
    ),
  ],
);

/// The greeting, big and in the accent colour. When it changes to the
/// welcome, the new words roll in like an odometer: the old word up and out,
/// the new one up from below.
class _GreetingWord extends StatelessWidget {
  const _GreetingWord({required this.text});

  final String text;

  static const _roll = Duration(milliseconds: 380);

  @override
  Widget build(BuildContext context) {
    final style = context.text.displaySmall?.copyWith(
      color: context.colors.primary,
    );
    return Semantics(
      attributedLabel: _german(text),
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: double.infinity,
          minHeight: OrbSize.minTapTarget,
        ),
        child: ClipRect(
          child: AnimatedSwitcher(
            duration: context.motion(_roll),
            switchInCurve: AppMotion.curve,
            switchOutCurve: AppMotion.curve,
            // A new builder each build, so the outgoing word is rebuilt with
            // it and leaves upward.
            transitionBuilder: (child, animation) {
              final incoming = child.key == ValueKey(text);
              return SlideTransition(
                position: animation.drive(
                  Tween(
                    begin: Offset(0, incoming ? 0.7 : -0.7),
                    end: Offset.zero,
                  ),
                ),
                child: FadeTransition(opacity: animation, child: child),
              );
            },
            child: FittedBox(
              key: ValueKey(text),
              fit: BoxFit.scaleDown,
              child: Text(text, maxLines: 1, softWrap: false, style: style),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Ich bin Nico.", arriving word by word like a caption.
class _Introduction extends StatelessWidget {
  const _Introduction({required this.words});

  final List<Animation<double>> words;

  static const _text = ['Ich', 'bin', 'Nico.'];

  @override
  Widget build(BuildContext context) {
    final style = context.text.headlineMedium;
    final space =
        MediaQuery.textScalerOf(context).scale(style?.fontSize ?? 28) * 0.27;
    return Semantics(
      attributedLabel: _german(_text.join(' ')),
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: space,
          children: [
            for (var i = 0; i < _text.length; i++)
              Rise(
                progress: words[i],
                rise: 6,
                child: Text(_text[i], style: style),
              ),
          ],
        ),
      ),
    );
  }
}

/// The sign-in buttons side by side. The first appears in the middle on its
/// own; as [open] runs 0 → 1 the others slide out from behind it, and the
/// row stays centred the whole time.
class _SignInRow extends StatelessWidget {
  const _SignInRow({super.key, required this.open, required this.children});

  final Animation<double> open;

  /// The buttons, each [SignInButton.size] square; the first leads.
  final List<Widget> children;

  static const _gap = Space.lg;
  static const _step = SignInButton.size + _gap;

  /// Two buttons closer than this overlap.
  static const _overlap = SignInButton.size;

  @override
  Widget build(BuildContext context) {
    final count = children.length;
    // As wide as the open row, so every button takes taps where it ends up.
    return SizedBox(
      width: count * SignInButton.size + (count - 1) * _gap,
      height: SignInButton.size,
      child: AnimatedBuilder(
        animation: open,
        builder: (context, _) => Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // Last to first, so the first is on top and the others come out
            // from behind it.
            for (var i = count - 1; i >= 0; i--)
              Transform.translate(
                offset: Offset((i - (count - 1) / 2) * _step * open.value, 0),
                // The first's glass is see-through, so while another is
                // still partly behind it, only the part that's out shows.
                // (The first gets no clipper: one limits taps even when it
                // doesn't clip.)
                child: ClipPath(
                  clipper: i > 0 ? _OutsideOf(-i * _step * open.value) : null,
                  clipBehavior: i > 0 && i * _step * open.value < _overlap
                      ? Clip.antiAlias
                      : Clip.none,
                  child: children[i],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Everything except a sign-in button's circle [dx] to the side: the part of
/// a button that's out from behind its neighbour.
class _OutsideOf extends CustomClipper<Path> {
  const _OutsideOf(this.dx);

  final double dx;

  @override
  Path getClip(Size size) => Path.combine(
    PathOperation.difference,
    Path()..addRect((Offset.zero & size).inflate(size.width)),
    Path()..addOval(
      Rect.fromCircle(
        center: size.center(Offset(dx, 0)),
        radius: SignInButton.size / 2,
      ),
    ),
  );

  @override
  bool shouldReclip(_OutsideOf oldClipper) => oldClipper.dx != dx;
}
