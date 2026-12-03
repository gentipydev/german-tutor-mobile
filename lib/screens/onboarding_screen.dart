import 'dart:async';

import 'package:flutter/material.dart';

import '../learner/learner_profile.dart';
import '../live/viseme_track.dart';
import '../live/voice_clip.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/answer_chip.dart';
import '../widgets/rise.dart';
import '../widgets/speech_bubble.dart';
import '../widgets/spoken_language.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_life.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';
import 'onboarding_lines.dart';

/// After the welcome, Nico gets to know the learner: first a breath, then
/// he asks whether he may, then the questions in his own voice, each
/// answered with a tap and met with a few words of his. His answer to the last
/// one also wraps up, and the page hands him on to the conversation.
///
/// He stays exactly where and as the welcome left him ([TutorPresence],
/// [TutorStage]): only his words and their answers come and go, under him,
/// where the mic will be.
///
/// The breath: for [_breathMs] after the welcome nothing new comes. He
/// holds his warm smile, his eyes on the learner, and blinks once.
///
/// The bridge: "Bevor wir loslegen: Darf ich dich kurz kennenlernen?", with
/// an English hint under it (he doesn't know their level yet). He looks down
/// in its pause, two answers come in on "Darf", and his eyes are back on the
/// learner for "kennenlernen?":
/// - "Klar, gerne!": all three questions;
/// - "Nur kurz mein Niveau": only the first; the level is all the tutor
///   needs to pitch his German, and the last thing he asks here
///   ([OnboardingLine.levelClosings]).
///
/// Each question (German only) comes in the way the sign-in page's words
/// and buttons do; he glances down at it as it appears, asks it (his mouth
/// shaping each sound: see onboarding_lines.dart), and looks back up at the
/// learner for the end of it:
/// 1. "Auf welchem Niveau bist du gerade in Deutsch?": one answer;
/// 2. "Wofür möchtest du Deutsch vor allem nutzen?": any number, then
///    "Weiter";
/// 3. "Wie lernst du am liebsten?": any number, then "Weiter".
///
/// Picking among several, he reacts to each tap without a word (a closed
/// smile, a nod, a brow flash), over whatever he's saying: it doesn't stop
/// him. Once a question is answered (a level, or "Weiter"), nobody is in a
/// hurry:
/// - he takes it in, silent, for [_takeInMs]: a nod and a warm smile, or a
///   tilt and a blink, his eyes coming up from what was tapped;
/// - he replies ([OnboardingLine.levelReplies] and so on; to the goals, in
///   words for their level, [OnboardingLine.goalsReplies], with English under
///   them for A0 and A1), his face scored to the words; they take the
///   question's place, in his speech bubble right under him ([SpeechBubble]),
///   after his first word for a level (until then another level can be
///   picked), else at once;
/// - he holds his smile for [_afterReplyMs], blinking, before his words leave
///   and the next question comes.
///
/// The reply to the last answer ([OnboardingLine.closings]: to the styles, or
/// to just the level) is the closing line too, one line on one screen: what he
/// takes from the answer, that he has what he needs, and that they can start.
/// It ends in his warm smile; he holds it for [_afterClosingMs], his words
/// leave, and [onDone] hands him over, still smiling, with the
/// [LearnerProfile].
///
/// While he replies, a tap anywhere goes on ([_tapAhead]): he stops, and
/// everything still to come of the line with him. The closing line takes one
/// a moment later than the others ([_aheadAfterMs]): there's nothing after it
/// to catch a tap too many.
///
/// Everything his words time runs off the recording's own position, so it
/// stays with his voice. The lines load one after another, in the order
/// they may be needed; one that isn't ready in time, or can't play, keeps the
/// same times on the page's clock. With reduce motion the pauses stay
/// (they're not motion), everything is in place at once, he doesn't look or
/// gesture, and he says each question straight away.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onDone,
    this.presence,
    this.voice,
    this.taps,
  });

  /// Called once Nico has wrapped up and the page has cleared its words
  /// away, leaving only him: the moment for the next page to take him over,
  /// in the same frame. With what the learner answered.
  final void Function(LearnerProfile profile) onDone;

  /// Nico, shared with the pages before and after; null keeps him to this
  /// page. The same one for the page's whole life.
  final TutorPresence? presence;

  /// Makes the clips Nico speaks with, from the asset path, his mouth and
  /// the clip's mouth track; null plays the recordings ([VoiceClip]). Tests
  /// pass silent ones.
  final VoiceClip Function(
    String asset,
    TutorLipSync lipSync, {
    VisemeTrack? track,
  })?
  voice;

  /// Picks his gestures as answers are tapped; null varies them at random
  /// ([TapReactions]). Tests pass their own.
  final TapReactions? taps;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

/// The bridge's answers: may he get to know the learner?
enum _Offer {
  /// All three questions.
  full('Klar, gerne!'),

  /// Only the level.
  brief('Nur kurz mein Niveau');

  const _Offer(this.label);

  final String label;
}

/// The page's steps: the bridge, then the three questions.
enum _Step {
  bridge(OnboardingLine.bridge),
  level(OnboardingLine.level),
  goals(OnboardingLine.goals),
  style(OnboardingLine.style);

  const _Step(this.question);

  /// What he asks.
  final OnboardingLine question;

  /// Any number of answers, then "Weiter".
  bool get multi => this == goals || this == style;

  List<Enum> get answers => switch (this) {
    bridge => _Offer.values,
    level => CefrLevel.values,
    goals => LearningGoal.values,
    style => LearningStyle.values,
  };
}

/// Something to do [at] ms into a line. [sure]: the page depends on it, so a
/// stall timer backs it up.
typedef _Moment = ({int at, VoidCallback run, bool sure});

class _OnboardingScreenState extends State<OnboardingScreen>
    with TickerProviderStateMixin {
  // A step's timeline, in ms after it starts. The question rises, its hint
  // follows and the answers pop in one after another; he looks down at them
  // as they come, and starts asking a moment later.
  static const _lookAtMs = 100;
  static const _speakAtMs = 450;

  /// The breath: the bridge comes this long after the page takes Nico
  /// over, while he still smiles the welcome's smile, and he blinks once in
  /// it; or this long after the page has faded in, when it opened on its
  /// own.
  static const _breathMs = 900;
  static const _breathBlinkMs = 350;
  static const _firstAfterFadeInMs = 900;

  /// The bridge: he starts it this long after its words start rising (he
  /// doesn't look down first: its answers come with his voice). He looks
  /// down in its pause, the answers come in just before "Darf"
  /// ([OnboardingLine.chipsAt]), one after the other, as on the sign-in
  /// page.
  static const _bridgeSpeakAtMs = 300;
  static const _bridgeLookLeadMs = 350;
  static const _offersLeadMs = 100;
  static const _offerInMs = 350;
  static const _offerStepMs = 60;

  // The reveal, within [_reveal]: the question, its hint, then each answer.
  static const _revealMs = 800;
  static const _questionInMs = (0, 450);
  static const _hintInMs = (100, 500);
  static const _answersFromMs = 150;
  static const _answerStepMs = 60;
  static const _answerInMs = 350;

  /// His reply comes in, in its bubble, over this long, within [_reveal];
  /// it leaves with the words ([_clear]).
  static const _replyInMs = 200;

  /// An answer takes taps once it's this far in.
  static const _readyShare = 0.6;

  /// If his voice stalls, what it times comes anyway, this much late.
  static const _stallMs = 500;

  /// Stopped mid-word, his lips get this long to close.
  static const _lipsCloseMs = 150;

  /// How long the page waits for a line to finish loading before going on
  /// without his voice, and how long loading one may keep the next waiting.
  static const _loadPatience = Duration(milliseconds: 600);
  static const _prefetchPatience = Duration(seconds: 2);

  /// After a question, idle glances a moment later, so he keeps his eyes on
  /// the learner first.
  static const _settleMs = 1000;

  /// Asking's eyes can't look down, so it waits for his to be back up.
  static const _askingAfterEyesMs = 120;

  /// After the third question, a happy beat (his warm smile).
  static const _happyBeat = Duration(milliseconds: 1500);

  /// A question is answered: he takes it in for this long, without a word,
  /// before he replies.
  static const _takeInMs = 420;

  /// His eyes go to what was tapped (any touch aims them); they come up to
  /// the learner this long after the tap, behind a blink, and stay.
  static const _eyesUpMs = 260;
  static const _eyeContact = Duration(seconds: 2);

  /// A glance away as he speaks ([FaceCue.glance]).
  static const _glance = Duration(milliseconds: 850);

  /// He has replied: he blinks, and holds his smile this long before the
  /// page goes on; a little longer after the closing line, before it ends.
  static const _afterBlinkMs = 150;
  static const _afterReplyMs = 550;
  static const _afterClosingMs = 650;

  /// The closing line can't be tapped ahead of sooner than this after its
  /// words start coming in: the tap may have been meant for the answer.
  static const _aheadAfterMs = 600;

  /// Answering the bridge: the next step comes this long after the tap.
  static const _nextAfterMs = 600;

  /// How long a reaction to a tap shows before he settles.
  static const _reactionHold = Duration(milliseconds: 1600);

  /// The same for the bridge's: until its words have left, so he looks down
  /// at the first question without a nod of encouraging's own in it.
  static final _offerHold =
      const Duration(milliseconds: _nextAfterMs) + _clearTime;

  /// The longest his look at a question can last; his words bring him back
  /// sooner.
  static const _longestLook = Duration(seconds: 3);

  // Reactions to taps: at most one head gesture (a nod, tilt or bounce) every
  // [_gestureGap], the same gesture not again for [_sameGestureGap] (another
  // plays instead). The Rive file plays head gestures one at a time (its
  // Head gesture layer); a brow flash has a layer of its own (Face gesture)
  // and a blink is only the lids, so neither holds a head gesture up or waits
  // for one: a tap right after a nod still gets a brow flash. What's scored
  // to his words isn't held back ([_perform]).
  static const _gestureGap = Duration(milliseconds: 800);
  static const _sameGestureGap = Duration(milliseconds: 1600);
  static const _headGestures = {
    TutorGesture.nod,
    TutorGesture.tilt,
    TutorGesture.bounce,
  };

  /// `welcome` blinks twice as he takes it on, `proud` once, slowly; no other
  /// blink is added to theirs for this long.
  static const _ownBlinkTime = Duration(milliseconds: 1300);

  /// A step's words leaving: up and out, as the welcome's do.
  static const _clearTime = Duration(milliseconds: 400);

  /// The smile he reacts with, without a word, as an answer is picked (the
  /// bridge's, and each of several): closed, warm or encouraging; no grin
  /// while he's silent. "Klar, gerne!" gets delighted's eyes and brows with
  /// closed lips (welcome), "only my level" a soft, easy "sure"
  /// (encouraging). His gestures with it vary from tap to tap ([_taps]). A
  /// level gets his reply instead ([OnboardingLine.takesIn]).
  static const _reactions = <Enum, TutorMood>{
    _Offer.full: TutorMood.welcome,
    _Offer.brief: TutorMood.encouraging,
    LearningGoal.dailyLife: TutorMood.welcome,
    LearningGoal.work: TutorMood.encouraging,
    LearningGoal.exam: TutorMood.encouraging,
    LearningGoal.travel: TutorMood.welcome,
    LearningGoal.curiosity: TutorMood.welcome,
    LearningStyle.freeSpeaking: TutorMood.welcome,
    LearningStyle.everydaySituations: TutorMood.welcome,
    LearningStyle.gentleCorrections: TutorMood.encouraging,
    LearningStyle.clearExplanations: TutorMood.encouraging,
    LearningStyle.vocabInContext: TutorMood.welcome,
  };

  /// His nostrils widen a touch as he breathes in before a line, and on a
  /// word he stresses with his head; never twice close together.
  final _flares = TutorFlares();

  /// What each tap gets besides his glance at it: a nod, a brow flash, both
  /// or, now and then, only the glance; never the same twice running.
  late final TapReactions _taps = widget.taps ?? TapReactions();

  /// Nico: his face, gaze, mouth and glow, from the page before and on to
  /// the next.
  late final TutorPresence _nico = widget.presence ?? TutorPresence();
  TutorLook get _look => _nico.look;
  TutorLipSync get _lipSync => _nico.lipSync;

  final _gestures = StreamController<TutorGesture>.broadcast();
  final _faceKey = GlobalKey();
  final _answersKey = GlobalKey();

  /// Each line, its load once started, and whether it loaded (null until
  /// then).
  late final Map<OnboardingLine, VoiceClip> _clips = {
    for (final line in OnboardingLine.all)
      line: (widget.voice ?? VoiceClip.new)(
        line.clip,
        _lipSync,
        track: line.mouth,
      ),
  };
  final _loading = <OnboardingLine, Future<bool>>{};
  final _loaded = <OnboardingLine, bool>{};

  /// The page's timers, and those of the line being said (dropped if the
  /// learner cuts it short).
  final _timers = <Timer>[];
  final _lineTimers = <Timer>[];

  /// Bumped as each step starts and as he takes each answer in; what a step
  /// or a reply left behind checks it.
  int _run = 0;

  _Step _step = _Step.bridge;
  bool _begun = false;
  OnboardingLine? _voiced; // the line his voice is in, until it's through it
  bool _said = false; // he has said what the step says, or stopped
  bool _eyesUp = false; // his look at the question is over
  bool _answered = false; // the learner has picked something here
  bool _leaving = false; // the words are on their way out
  bool _movedOn = false; // he has wrapped up

  /// His reply to the step's answer, from the moment he takes it in.
  OnboardingLine? _reply;

  /// The words on screen: the step's line, until his reply takes its place.
  OnboardingLine _words = OnboardingLine.bridge;

  /// What a tap anywhere does: goes on from where he is. Null while the
  /// learner has an answer to give.
  VoidCallback? _ahead;

  _Offer? _offer;
  CefrLevel? _level;
  final _goals = <LearningGoal>[];
  final _styles = <LearningStyle>[];
  Timer? _nextTimer;

  /// The mood the welcome handed him over in, until he starts to speak.
  TutorMood? _carried;

  /// What the step, or what he's saying, has him look like.
  TutorMood _base = TutorMood.attentive;

  /// A reaction to a tap over [_base], for a moment.
  TutorMood? _beat;
  Timer? _beatTimer;

  Timer? _gestureWait;
  final _sameGestureWait = <TutorGesture, Timer>{};

  /// Running while the mood he has just taken on blinks by itself.
  Timer? _ownBlink;

  /// The words' reveal: the question, its hint and its answers, or a reply.
  late final _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _revealMs),
  );
  late final _questionIn = _span(_questionInMs);
  late final _hintIn = _span(_hintInMs);
  late final _replyIn = _span((0, _replyInMs));
  late final List<Animation<double>> _answerIn = [
    for (var i = 0; i < CefrLevel.values.length; i++) _span(_answerSpan(i)),
  ];

  /// The bridge's answers, coming in with his voice.
  late final _offersIn = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: _offerInMs + (_Offer.values.length - 1) * _offerStepMs,
    ),
  );

  late final List<Animation<double>> _offerIn = [
    for (var i = 0; i < _Offer.values.length; i++)
      CurvedAnimation(
        parent: _offersIn,
        curve: Interval(
          i * _offerStepMs / _offersIn.duration!.inMilliseconds,
          (i * _offerStepMs + _offerInMs) / _offersIn.duration!.inMilliseconds,
          curve: AppMotion.curveEnter,
        ),
      ),
  ];

  /// "Weiter", once something is picked.
  late final _continue = AnimationController(
    vsync: this,
    duration: AppMotion.standard,
  );
  late final _continueIn = CurvedAnimation(
    parent: _continue,
    curve: AppMotion.curveEnter,
    reverseCurve: AppMotion.curve,
  );

  /// The words leaving (see [_leave], [_showReply]).
  late final _clear = AnimationController(vsync: this, duration: _clearTime);
  late final _wordsStay = ReverseAnimation(
    CurvedAnimation(parent: _clear, curve: AppMotion.curve),
  );

  /// His reply's bubble: in over [_replyInMs], out with the words, whichever
  /// is further along (a tap ahead can catch it coming in).
  late final _replyShown = AnimationMin<double>(_replyIn, _wordsStay);

  static (int, int) _answerSpan(int i) {
    final from = _answersFromMs + i * _answerStepMs;
    return (from, from + _answerInMs);
  }

  Animation<double> _span((int, int) ms) => CurvedAnimation(
    parent: _reveal,
    curve: Interval(
      ms.$1 / _revealMs,
      ms.$2 / _revealMs,
      curve: AppMotion.curveEnter,
    ),
  );

  TutorMood get _mood => _carried ?? _beat ?? _base;

  LearnerProfile get _profile => LearnerProfile(
    cefrLevel: _level!,
    goals: _goals,
    learningStyles: _styles,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A build always follows, so these set fields without setState.
    if (!_begun) {
      _begun = true;
      _start();
    } else if (context.reduceMotion) {
      if (_run > 0) {
        _reveal.value = 1;
        if (_step == _Step.bridge) _offersIn.value = 1;
      }
      _look.release();
      _look.autoGlances = false;
    }
  }

  void _start() {
    final carried = _nico.handedOverMood;
    _nico.handedOverMood = null;
    if (carried != null) {
      // Taken over mid-smile: nothing on him changes. His eyes stay on the
      // learner through the breath.
      _carried = carried;
      _look.autoGlances = false;
    } else {
      // Opened on its own (a saved session that never finished this):
      // he starts afresh.
      _look
        ..reset()
        ..autoGlances = false;
      _lipSync.stop();
      _base = TutorMood.neutral;
    }
    unawaited(_prefetch());
    // The breath, with reduce motion too: it's a pause, not motion.
    if (carried != null) {
      _at(_breathBlinkMs, () => _gesture(TutorGesture.blink));
    }
    _at(
      carried != null ? _breathMs : _firstAfterFadeInMs,
      () => _begin(_Step.bridge),
    );
  }

  /// Loads the lines one after another, in the order they may be needed, so
  /// the first ones are ready first and it never all happens at once. One
  /// that takes too long doesn't hold up the rest.
  Future<void> _prefetch() async {
    for (final line in OnboardingLine.all) {
      await _load(line).timeout(_prefetchPatience, onTimeout: () => false);
      if (!mounted) return;
    }
  }

  /// Loads [line], unless it's already loading or loaded.
  Future<bool> _load(OnboardingLine line) =>
      _loading[line] ??= _clips[line]!.load()
        ..then((loaded) {
          if (mounted) _loaded[line] = loaded;
        });

  /// Runs [action] [ms] from now, if the page is still up.
  void _at(int ms, VoidCallback action) => _timers.add(
    Timer(Duration(milliseconds: ms), () {
      if (mounted) action();
    }),
  );

  /// Runs [action] [ms] from now for the step running now, unless its line
  /// is cut short.
  void _lineAt(int ms, VoidCallback action) {
    final run = _run;
    _lineTimers.add(
      Timer(Duration(milliseconds: ms), () {
        if (mounted && run == _run) action();
      }),
    );
  }

  /// [action], only while the step that asked for it is still running.
  VoidCallback _now(VoidCallback action) {
    final run = _run;
    return () {
      if (mounted && run == _run) action();
    };
  }

  /// The step after the one that's running: the bridge leads to the level,
  /// and the level to the goals, unless the learner only wanted to give their
  /// level. Null: it's the last, and his reply to it wraps up.
  _Step? get _next => switch (_step) {
    _Step.bridge => _Step.level,
    _Step.level => _offer == _Offer.brief ? null : _Step.goals,
    _Step.goals => _Step.style,
    _Step.style => null,
  };

  /// What he says to the step's answer. (The bridge's only gets a nod.)
  OnboardingLine get _replyToAnswer => switch (_step) {
    _Step.bridge => throw StateError('no spoken reply to the bridge'),
    _Step.level =>
      (_next == null
          ? OnboardingLine.levelClosings
          : OnboardingLine.levelReplies)[_level!]!,
    _Step.goals => OnboardingLine.goalsReplies[_level!]!,
    _Step.style => OnboardingLine.closing,
  };

  /// A step starts: its words come in, he looks down at them, then says
  /// his line.
  void _begin(_Step step) {
    _run++;
    _hushTimers();
    _nextTimer?.cancel();
    setState(() {
      _step = step;
      _words = step.question;
      _reply = null;
      _ahead = null;
      _leaving = false;
      _said = false;
      _eyesUp = false;
      _answered = false;
      if (_carried == null) _base = TutorMood.attentive;
    });
    _clear.value = 0;
    _continue.value = 0;
    _offersIn.value = 0;
    _look
      ..autoGlances = false
      ..interestIn(null);
    final calm = context.reduceMotion;
    if (calm) {
      _reveal.value = 1;
      if (step == _Step.bridge) _offersIn.value = 1;
    } else {
      _reveal.forward(from: 0);
    }
    // The questions' answers come with their words, and he looks down at
    // them at once; the bridge's come with his voice ([_speak]).
    if (step != _Step.bridge && !calm) _lineAt(_lookAtMs, _lookDown);
    final speakAt = step == _Step.bridge ? _bridgeSpeakAtMs : _speakAtMs;
    if (calm) {
      unawaited(_speak(step));
    } else {
      _lineAt(speakAt - TutorFlares.inhaleLead.inMilliseconds, _flare);
      _lineAt(speakAt, () => unawaited(_speak(step)));
    }
  }

  /// He glances down at the question and its answers as they come in, the
  /// way he looks at the sign-in buttons: his eyes first, the head
  /// following, the lids with the eyes, no brow lift. His words bring him
  /// back up ([_eyesBack]).
  void _lookDown() {
    // Not once his look is over or the learner has answered (a late cue
    // from a voice that stalled and went on).
    if (context.reduceMotion || _eyesUp || _answered) return;
    _look.presentToward(
      _answersKey,
      faceKey: _faceKey,
      dwell: _longestLook,
      browLift: false,
    );
  }

  /// His eyes come back to the learner, then his head.
  void _eyesBack() {
    if (_eyesUp) return;
    _eyesUp = true;
    _look.release();
  }

  /// He asks the step's question.
  Future<void> _speak(_Step step) async {
    final run = _run;
    final line = step.question;
    var loaded = _loaded[line];
    if (loaded == null) {
      loaded = await _load(line).timeout(_loadPatience, onTimeout: () => false);
      if (!mounted || run != _run) return;
    }
    // The learner answered before he got to it: he doesn't ask. (Picking
    // among several doesn't answer it yet.)
    if (_answered && !step.multi) {
      _saidIt();
      return;
    }
    _setFace(() {
      _carried = null;
      switch (step) {
        case _Step.bridge:
          _base = TutorMood.encouraging;
        // Each question: asking once his eyes are back up, until it has
        // an answer.
        case _Step.level:
          _base = TutorMood.attentive;
        case _Step.goals:
          break;
        case _Step.style:
          _base = TutorMood.encouraging;
      }
    });
    _Moment at(int ms, VoidCallback run) => (at: ms, run: run, sure: false);
    _Moment sure(int ms, VoidCallback run) => (at: ms, run: run, sure: true);
    _say(line, loaded, [
      if (line.eyesBack case final ms?) sure(ms, _eyesBack),
      ...switch (step) {
        _Step.bridge => [
          at(line.chipsAt! - _bridgeLookLeadMs, _lookDown),
          sure(line.chipsAt! - _offersLeadMs, _offerAnswers),
          at(line.eyesBack!, () => _gesture(TutorGesture.blink)),
          sure(line.eyesBack! + _askingAfterEyesMs, _askIfUnanswered),
          sure(line.end, _saidIt),
        ],
        // (No tilt of its own at the end: asking tilts his head.)
        _Step.level => [
          sure(line.eyesBack! + _askingAfterEyesMs, _askIfUnanswered),
          sure(line.end, _saidIt),
        ],
        _Step.goals => [
          at(line.eyesBack!, () => _gesture(TutorGesture.blink)),
          sure(line.eyesBack! + _askingAfterEyesMs, _askIfUnanswered),
          at(line.end, () => _gesture(TutorGesture.nod)),
          sure(line.end, _saidIt),
        ],
        _Step.style => [
          sure(line.eyesBack! + _askingAfterEyesMs, _askIfUnanswered),
          at(line.beat!, () => _gesture(TutorGesture.nod)),
          sure(line.end, _saidIt),
        ],
      },
    ]);
  }

  /// He says [line]: each of [moments] comes as he gets to it, and what his
  /// face does, read off the player; or kept by the page if his voice can't
  /// play ([voiced] false).
  void _say(OnboardingLine line, bool voiced, List<_Moment> moments) {
    final timed = <_Moment>[
      for (final cue in line.face)
        if (cue.at > 0) (at: cue.at, run: () => _act(cue), sure: false),
      ...moments,
    ];
    line.face.where((cue) => cue.at == 0).forEach(_act);
    if (voiced) {
      _voiced = line;
      unawaited(
        _clips[line]!.play(
          cues: [
            ClipCue(
              Duration(milliseconds: line.end),
              _now(() => _voiced = null),
            ),
            for (final moment in timed)
              ClipCue(Duration(milliseconds: moment.at), _now(moment.run)),
          ],
        ),
      );
      // If his voice stalls, the page doesn't wait for it.
      for (final moment in timed) {
        if (moment.sure) _lineAt(moment.at + _stallMs, moment.run);
      }
    } else {
      // Without his voice, the same moments on the page's own clock.
      for (final moment in timed) {
        _lineAt(moment.at, moment.run);
      }
    }
  }

  /// His nostrils widen and relax, unless they just did.
  void _flare() {
    if (context.reduceMotion || !_flares.take()) return;
    _gestures.add(TutorGesture.flare);
  }

  /// A moment of his face as he speaks.
  void _act(FaceCue cue) {
    if (cue.mood case final mood?) _setFace(() => _base = mood);
    if (cue.gesture case final gesture?) {
      _perform(gesture);
      // A word he nods or tilts on is one he leans on.
      if (_headGestures.contains(gesture)) _flare();
    }
    if (cue.glance case final point? when !context.reduceMotion) {
      _look.lookAt(point, duration: _glance);
    }
  }

  /// The bridge's answers come in (once: his voice and its stall timer may
  /// both ask).
  void _offerAnswers() {
    if (_offersIn.isAnimating || _offersIn.value > 0) return;
    _offersIn.forward(from: 0);
  }

  /// His eyes are back up after asking: a curious look for as long as the
  /// question is open (its answers on screen and none picked yet).
  void _askIfUnanswered() {
    if (!_answered) _setFace(() => _base = TutorMood.asking);
  }

  /// He has said the question, or stopped: idle glances a little later.
  /// After the third, a happy beat.
  void _saidIt() {
    if (_said) return;
    _said = true;
    _eyesBack();
    final step = _step;
    if (step == _Step.style && !_answered) {
      _setFace(() => _setBeat(TutorMood.welcome, _happyBeat));
    }
    _lineAt(_settleMs, () {
      if (context.reduceMotion || _leaving) return;
      _look.autoGlances = true;
      // The small shifts of his eyes sometimes go the answers' way.
      if (!_answered) _look.interestIn(_answersKey, faceKey: _faceKey);
    });
  }

  /// He has replied (once: his voice and its stall timer may both say so): a
  /// beat in his smile, a blink in it, then the page goes on.
  void _replied() {
    if (_said) return;
    _said = true;
    _lineAt(_afterBlinkMs, () => _gesture(TutorGesture.blink));
    _lineAt(_next == null ? _afterClosingMs : _afterReplyMs, _goOn);
  }

  /// The learner answers while he's still asking: he stops, as people do,
  /// and his look at the question ends.
  void _hush() {
    _stopVoice();
    _hushTimers();
    _saidIt();
  }

  /// Stops his voice if it isn't through its line: also one that stalled
  /// and that the page went on without, so it can't come back over the next
  /// line. One that has finished is left alone (stopping it would take his
  /// mouth from the next).
  void _stopVoice() {
    final line = _voiced;
    if (line == null) return;
    _voiced = null;
    unawaited(_clips[line]!.stop());
    // Cut off mid-word, his lips close before his mood has his mouth back,
    // as at the end of a line. Handed back straight from an open shape, the
    // face holds it through the blend, a silent grin, then snaps shut.
    _lipSync.set(viseme: TutorViseme.closed, level: 0, held: false);
    _at(_lipsCloseMs, () {
      if (_voiced == null) _lipSync.stop();
    });
  }

  void _hushTimers() {
    for (final timer in _lineTimers) {
      timer.cancel();
    }
    _lineTimers.clear();
  }

  /// setState for what he looks like. Notes when he takes on a mood that
  /// blinks by itself.
  void _setFace(VoidCallback change) {
    final was = _mood;
    setState(change);
    if (_mood == was) return;
    if (_mood == TutorMood.welcome || _mood == TutorMood.proud) {
      _ownBlink?.cancel();
      _ownBlink = Timer(_ownBlinkTime, () {});
    }
  }

  /// Call inside [_setFace].
  void _setBeat(TutorMood mood, Duration hold) {
    _beatTimer?.cancel();
    _beat = mood;
    _beatTimer = Timer(hold, () {
      if (mounted) _setFace(() => _beat = null);
    });
  }

  /// [gesture], unless it moves his head and another head gesture played
  /// just now; that, or the same one again too soon, becomes a brow flash,
  /// or a blink.
  void _gesture(TutorGesture gesture) {
    for (final g in [
      gesture,
      if (gesture != TutorGesture.blink) ...[
        TutorGesture.browFlash,
        TutorGesture.blink,
      ],
    ]) {
      if (!_free(g)) continue;
      _perform(g);
      return;
    }
  }

  /// Whether [gesture] can play now: not the same one again too soon, and
  /// not one that moves his head just after another that did.
  bool _free(TutorGesture gesture) =>
      _sameGestureWait[gesture]?.isActive != true &&
      !(_headGestures.contains(gesture) && _gestureWait?.isActive == true);

  /// What a tap gets: each of [gestures] that can play now; if none of them
  /// can, what [_gesture] makes of the last, so a tap still gets something.
  void _tapGestures(List<TutorGesture> gestures) {
    final free = gestures.where(_free).toList();
    free.forEach(_perform);
    if (free.isEmpty && gestures.isNotEmpty) _gesture(gestures.last);
  }

  /// [gesture], whatever played just now (a new one takes over from one still
  /// playing, cleanly). Those that react to taps wait for it ([_gesture]).
  void _perform(TutorGesture gesture) {
    if (context.reduceMotion) return;
    if (gesture == TutorGesture.blink && _ownBlink?.isActive == true) return;
    if (_headGestures.contains(gesture)) {
      _gestureWait?.cancel();
      _gestureWait = Timer(_gestureGap, () {});
    }
    _sameGestureWait[gesture]?.cancel();
    _sameGestureWait[gesture] = Timer(_sameGestureGap, () {});
    _gestures.add(gesture);
  }

  bool _picked(Enum answer) =>
      answer == _offer ||
      answer == _level ||
      _goals.contains(answer) ||
      _styles.contains(answer);

  /// An answer is tapped: picked (or, for the later questions, unpicked),
  /// and he reacts. A level is the whole answer: he takes it in and replies.
  void _pick(Enum answer) {
    final step = _step;
    if (_leaving || _words != step.question) return;
    // The same one-answer pick again, while the page is going on from it.
    final goingOn = _reply != null || _nextTimer?.isActive == true;
    if (!step.multi && _picked(answer) && goingOn) return;
    _answered = true;
    if (!step.multi) {
      _said ? _stopVoice() : _hush();
    } else if (_said) {
      // Picking among several doesn't interrupt him; only a voice that
      // stalled, and that the page went on without, is let go.
      _stopVoice();
    }
    _setFace(() {
      // Whatever he was still smiling from gives way to his reaction, and
      // the question has its answer: no more asking look.
      _carried = null;
      if (step != _Step.level) _base = TutorMood.attentive;
      switch (answer) {
        case final _Offer offer:
          _offer = offer;
        case final CefrLevel level:
          _level = level;
        case final LearningGoal goal:
          if (!_goals.remove(goal)) _goals.add(goal);
        case final LearningStyle style:
          if (!_styles.remove(style)) _styles.add(style);
      }
    });
    if (step == _Step.level) {
      _takeIn(_replyToAnswer);
      return;
    }
    _react(answer);
    if (step == _Step.bridge) {
      _lineAt(_eyesUpMs, _eyesOnLearner);
      _nextTimer?.cancel();
      // How much to ask is read later on, so the last pick counts.
      _nextTimer = Timer(const Duration(milliseconds: _nextAfterMs), () {
        if (mounted) _goOn();
      });
    } else {
      // His eyes went to what was touched: a glance, then back to the
      // learner. (The bridge brings them back itself, behind a blink.)
      _look.tapped();
      _syncContinue();
    }
  }

  /// His reaction to a tap, without a word: a closed smile and a gesture or
  /// two, different from the last tap's; unpicked, he only blinks.
  void _react(Enum answer) {
    if (!_picked(answer)) {
      _setFace(() {
        _beatTimer?.cancel();
        _beat = null;
      });
      _gesture(TutorGesture.blink);
      return;
    }
    _setFace(
      () => _setBeat(
        _reactions[answer]!,
        answer is _Offer ? _offerHold : _reactionHold,
      ),
    );
    _tapGestures(_taps.next(yes: answer is _Offer));
  }

  /// The question is answered: he takes it in without a word, his eyes
  /// coming up from what was tapped, and then says [reply].
  void _takeIn(OnboardingLine reply) {
    // Another level picked while he was still taking one in: he has nodded.
    final again = _reply != null;
    final (mood, gesture) = reply.takesIn!;
    _run++;
    _hushTimers();
    _setFace(() {
      _reply = reply;
      _said = false;
      _beatTimer?.cancel();
      _beat = null;
      _base = mood;
    });
    // Nothing else holds his eyes: they're free to go to what was tapped.
    _look
      ..autoGlances = false
      ..interestIn(null)
      ..release();
    if (again) {
      _gesture(gesture);
    } else {
      // A tilt on top of the question's own would jerk back first: a nod.
      final tilting = _sameGestureWait[TutorGesture.tilt]?.isActive == true;
      _perform(
        gesture == TutorGesture.tilt && tilting ? TutorGesture.nod : gesture,
      );
    }
    _lineAt(_eyesUpMs, _eyesOnLearner);
    _lineAt(_takeInMs - TutorFlares.inhaleLead.inMilliseconds, _flare);
    _lineAt(_takeInMs, () => unawaited(_sayReply(reply)));
    if (reply.clearAt == null) _showReply();
  }

  /// His eyes come up from what was tapped to the learner, behind a blink,
  /// and stay while he speaks.
  void _eyesOnLearner() {
    if (context.reduceMotion) return;
    _look.lookAt(Offset.zero, duration: _eyeContact);
    _gesture(TutorGesture.blink);
  }

  /// He replies. Not ready in time, the line goes by without his voice.
  Future<void> _sayReply(OnboardingLine reply) async {
    final run = _run;
    var loaded = _loaded[reply];
    if (loaded == null) {
      loaded = await _load(reply)
          .timeout(_loadPatience, onTimeout: () => false);
      if (!mounted || run != _run) return;
    }
    _say(reply, loaded, [
      if (reply.clearAt case final ms?) (at: ms, run: _showReply, sure: true),
      (at: reply.end, run: _replied, sure: true),
    ]);
  }

  /// His reply's words take the place of the question's, which leave, up and
  /// out, with its answers (once: his voice and its stall timer may both
  /// ask). From then on a tap goes on; from the closing line, which nothing
  /// comes after, a moment later.
  void _showReply() {
    final reply = _reply;
    if (_leaving || reply == null || _words == reply) return;
    setState(() => _leaving = true);
    _clearWords(() {
      setState(() {
        _words = reply;
        _leaving = false;
        if (_next != null) _ahead = _goOn;
      });
      if (_next == null) {
        _lineAt(_aheadAfterMs, () => setState(() => _ahead = _goOn));
      }
      _clear.value = 0;
      if (context.reduceMotion) {
        _reveal.value = 1;
      } else {
        _reveal.forward(from: 0);
      }
    });
  }

  /// The words on screen leave, up and out, then [then], unless the page has
  /// gone on by then.
  void _clearWords(VoidCallback then) {
    final run = _run;
    _clear.animateTo(1, duration: context.motion(_clearTime)).whenComplete(() {
      if (mounted && run == _run) then();
    });
  }

  /// A tap anywhere (one no answer took): on from where he is.
  void _tapAhead() => _ahead?.call();

  /// On to the next step, or, after the last, to the next page: in the warm
  /// smile the closing line ends in, also if it was cut short or his voice
  /// stalled before he got there.
  void _goOn() {
    final next = _next;
    if (next != null) {
      _leave(next);
      return;
    }
    _setFace(() => _base = TutorMood.welcome);
    _moveOn();
  }

  /// "Weiter" comes in once something is picked, and goes if nothing is.
  void _syncContinue() {
    final show = switch (_step) {
      _Step.goals => _goals.isNotEmpty,
      _Step.style => _styles.isNotEmpty,
      _ => false,
    };
    if (show) {
      _continue.animateTo(1, duration: context.motion(AppMotion.standard));
    } else {
      _continue.animateBack(0, duration: context.motion(AppMotion.standard));
    }
  }

  /// "Weiter": he takes the answers in and replies. (He stops asking, if he
  /// still is.)
  void _onContinue() {
    if (_leaving || _reply != null) return;
    _said ? _stopVoice() : _hush();
    _takeIn(_replyToAnswer);
  }

  /// The step's words leave, up and out; then the next step starts. A voice
  /// that stalled goes with them.
  void _leave(_Step next) {
    if (_leaving) return;
    _run++;
    _hushTimers();
    _stopVoice();
    setState(() {
      _leaving = true;
      _ahead = null;
    });
    _look
      ..autoGlances = false
      ..interestIn(null)
      ..release();
    _clearWords(() => _begin(next));
  }

  /// The closing line is over, or the learner has tapped ahead of it (once):
  /// the words drift up and fade, then the page hands Nico over. A voice
  /// still playing, or one that stalled, stops.
  void _moveOn() {
    if (_movedOn) return;
    _movedOn = true;
    _run++;
    _hushTimers();
    _stopVoice();
    setState(() {
      _leaving = true;
      _ahead = null;
    });
    _clear
        .animateTo(1, duration: context.motion(_clearTime))
        .whenComplete(_handOver);
  }

  /// Only Nico is left: the next page takes him over as he is, in his warm
  /// smile, so his face doesn't change as it does, with his mouth at rest.
  void _handOver() {
    if (!mounted) return;
    _lipSync.stop();
    _look
      ..interestIn(null)
      ..release();
    _nico.handedOverMood = _mood;
    widget.onDone(_profile);
  }

  /// Any touch aims him, measured from his face, so he glances at what the
  /// learner taps.
  void _pointAt(Offset position) {
    final box = _faceKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final face = box.localToGlobal(Offset.zero) & box.size;
    _look.pointAt(position, face, MediaQuery.sizeOf(context));
  }

  @override
  void dispose() {
    for (final timer in [..._timers, ..._lineTimers]) {
      timer.cancel();
    }
    _nextTimer?.cancel();
    _beatTimer?.cancel();
    _gestureWait?.cancel();
    _flares.dispose();
    _ownBlink?.cancel();
    for (final timer in _sameGestureWait.values) {
      timer.cancel();
    }
    _gestures.close();
    for (final clip in _clips.values) {
      unawaited(clip.dispose());
    }
    if (widget.presence == null) {
      _nico.dispose();
    } else {
      // He lives on on the next page: not with his mouth stuck mid-word.
      _lipSync.stop();
    }
    _reveal.dispose();
    _offersIn.dispose();
    _continue.dispose();
    _clear.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final step = _step;
    final words = _words;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _pointAt(e.position),
      // Below the answers, which take their own taps. Screen readers go on
      // from the words themselves.
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        onTap: _tapAhead,
        child: TutorStage(
          faceKey: _faceKey,
          bandRises: true,
          nico: AmbientGlow(
            drift: _nico.glowDrift,
            child: TutorCharacter(
              key: _nico.face,
              talking: false,
              mood: _mood,
              gestures: _gestures.stream,
              look: _look,
              lipSync: _lipSync,
              // Not once he has an answer to reply to: he'd wink
              // mid-sentence, or at being cut short.
              onTapReact: _reply == null,
            ),
          ),
          band: IgnorePointer(
            ignoring: _leaving,
            child: words == step.question
                ? Rise(
                    progress: _wordsStay,
                    rise: -6,
                    child: _Deck(
                      key: ValueKey(words),
                      line: words,
                      questionIn: _questionIn,
                      hintIn: _hintIn,
                      answers: [
                        for (final (i, answer) in step.answers.indexed)
                          _answer(step, i, answer),
                      ],
                      answersKey: _answersKey,
                      onContinue: step.multi ? _onContinue : null,
                      continueIn: _continueIn,
                    ),
                  )
                : _Statement(
                    key: ValueKey(words),
                    text: words.text,
                    hint: words.hintFor(_level),
                    shown: _replyShown,
                    onAhead: _ahead,
                  ),
          ),
        ),
      ),
    );
  }

  Widget _answer(_Step step, int i, Enum answer) => _AnswerIn(
    progress: step == _Step.bridge ? _offerIn[i] : _answerIn[i],
    ready: _readyShare,
    child: switch (answer) {
      final _Offer offer => AnswerChip(
        text: offer.label,
        exclusive: true,
        selected: _picked(offer),
        onPressed: () => _pick(offer),
      ),
      final CefrLevel level => AnswerChip(
        lead: level.code,
        text: level.description,
        exclusive: true,
        selected: _picked(level),
        onPressed: () => _pick(level),
      ),
      final LearningGoal goal => AnswerChip(
        text: goal.label,
        selected: _picked(goal),
        onPressed: () => _pick(goal),
      ),
      final LearningStyle style => AnswerChip(
        text: style.label,
        selected: _picked(style),
        onPressed: () => _pick(style),
      ),
      _ => const SizedBox.shrink(),
    },
  );
}

/// A question: the words, their English hint if they have one, and the
/// answers in a centred wrap, with "Weiter" under them for the questions that
/// take several. Laid out at the stage's full width; if it's taller than the
/// room under Nico (a small phone, big text), it shrinks to fit rather than
/// move him.
class _Deck extends StatelessWidget {
  const _Deck({
    super.key,
    required this.line,
    required this.questionIn,
    required this.hintIn,
    required this.answers,
    required this.answersKey,
    required this.continueIn,
    this.onContinue,
  });

  final OnboardingLine line;
  final Animation<double> questionIn, hintIn, continueIn;
  final List<Widget> answers;
  final GlobalKey answersKey;

  /// "Weiter"; null for a question with one answer.
  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    // At the top of the room under him, not at the screen's foot: the
    // answers stay within easy reach of a thumb, with room to spare below.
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
                Space.md,
                Space.sm,
                Space.md,
                Space.sm,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Rise(
                    progress: questionIn,
                    rise: 8,
                    fromScale: 0.96,
                    child: _Question(line.text),
                  ),
                  if (line.hint case final hint?) ...[
                    const SizedBox(height: 2),
                    Rise(progress: hintIn, rise: 6, child: _Hint(hint)),
                  ],
                  if (answers.isNotEmpty) ...[
                    const SizedBox(height: Space.sm),
                    Wrap(
                      key: answersKey,
                      alignment: WrapAlignment.center,
                      children: answers,
                    ),
                  ],
                  if (onContinue case final onContinue?) ...[
                    const SizedBox(height: Space.sm - AnswerChip.margin),
                    // Its room is kept from the start, so nothing moves when
                    // it comes in.
                    SizedBox(
                      height: _Continue.height,
                      child: AnimatedBuilder(
                        animation: continueIn,
                        builder: (context, child) => IgnorePointer(
                          ignoring: continueIn.value < 0.5,
                          child: ExcludeSemantics(
                            excluding: continueIn.value < 0.5,
                            child: child,
                          ),
                        ),
                        child: Rise(
                          progress: continueIn,
                          rise: 8,
                          fromScale: 0.96,
                          child: _Continue(onPressed: onContinue),
                        ),
                      ),
                    ),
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

/// An answer coming in: it pops in from a little smaller, as the sign-in
/// buttons do, and takes taps once it's [ready] of the way in.
class _AnswerIn extends StatelessWidget {
  const _AnswerIn({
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
      builder: (context, child) =>
          IgnorePointer(ignoring: progress.value < ready, child: child),
      child: Rise(progress: progress, rise: 6, fromScale: 0.8, child: child),
    );
  }
}

/// What Nico says in answer, with nothing to answer: in a bubble right
/// under him, its tail at his mouth, the whole line at once, with its English
/// under it if the learner needs it. It fades in and out ([shown]); it doesn't
/// rise or drift. If it's taller than the room under him (a small phone, big
/// text), it shrinks to fit rather than move him.
class _Statement extends StatelessWidget {
  const _Statement({
    super.key,
    required this.text,
    required this.shown,
    this.hint,
    this.onAhead,
  });

  final String text;

  /// The same in English, under it, for a learner who may need it.
  final String? hint;
  final Animation<double> shown;

  /// Goes on, for screen readers (the page takes everyone else's taps).
  final VoidCallback? onAhead;

  @override
  Widget build(BuildContext context) {
    // At the top of the room under him, so the bubble's tail comes up to
    // just under his figure.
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
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: 1,
                child: SpeechBubble(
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
                        child: Text(
                          text,
                          textAlign: TextAlign.center,
                          textWidthBasis: TextWidthBasis.longestLine,
                          style: context.text.bodyLarge?.copyWith(
                            color: context.colors.onSurface,
                          ),
                        ),
                      ),
                      if (hint case final hint?) ...[
                        const SizedBox(height: 4),
                        _Hint(hint, hugs: true),
                      ],
                    ],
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

/// What Nico asks, as he asks it, in German.
class _Question extends StatelessWidget {
  const _Question(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      attributedLabel: german(text),
      liveRegion: true,
      excludeSemantics: true,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: context.text.titleLarge?.copyWith(
          color: context.colors.onSurface,
        ),
      ),
    );
  }
}

/// The same in English, small and quiet, for whoever needs it.
class _Hint extends StatelessWidget {
  const _Hint(this.text, {this.hugs = false});

  final String text;

  /// As wide as its longest line (in a bubble), not as the room it's given.
  final bool hugs;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      attributedLabel: english(text),
      excludeSemantics: true,
      child: Text(
        text,
        textAlign: TextAlign.center,
        textWidthBasis: hugs
            ? TextWidthBasis.longestLine
            : TextWidthBasis.parent,
        style: context.text.bodySmall?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// "Weiter": on to the next question once something is picked. A soft,
/// filled pill in the mic orb's resting colour, flat like everything on the
/// page.
class _Continue extends StatelessWidget {
  const _Continue({required this.onPressed});

  final VoidCallback onPressed;

  static const height = 48.0;
  static const _text = 'Weiter';

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: context.colors.primaryContainer,
        foregroundColor: context.colors.onPrimaryContainer,
        elevation: 0,
      ),
      child: Semantics(
        attributedLabel: german(_text),
        excludeSemantics: true,
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.sm,
          children: [Text(_text), Icon(Icons.arrow_forward_rounded, size: 20)],
        ),
      ),
    );
  }
}
