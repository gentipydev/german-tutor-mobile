import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../learner/learner_profile.dart';
import '../live/viseme_track.dart';
import '../live/voice_clip.dart';
import '../settings/learner_settings.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../tutors/tutor_lines.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/answer_chip.dart';
import '../widgets/continue_button.dart';
import '../widgets/exam_date.dart';
import '../widgets/progress_dot.dart';
import '../widgets/rise.dart';
import '../widgets/speech_bubble.dart';
import '../widgets/spoken_language.dart';
import '../widgets/spoken_text.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_life.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';
import '../widgets/voice_glow.dart';
import 'onboarding_lines.dart';
import 'spoken_progress.dart';

/// After the welcome, Nico gets to know the learner: first a breath, then
/// he asks whether he may, then the questions in his own voice, each
/// answered with a tap and met with a few words of his. His answer to the last
/// one also wraps up, and the page hands him on to the conversation.
///
/// He stays exactly where and as the welcome left him ([TutorPresence],
/// [TutorStage]): only his words and their answers come and go, under him,
/// where the mic will be.
///
/// His face (the user's brief, 2026-12-08): only the Lesson screen's moods
/// and gestures, as they are there, one gesture at a time, and calm blinks
/// (`TutorCharacter.calm`); no Thinking, wink, double or half blink, and no
/// long or half-closed eyes but Proud's, for a C1+ level, once.
///
/// The breath: for [_breathMs] after the welcome nothing new comes. He
/// holds the friendly, encouraging face the welcome settled into, his eyes
/// on the learner.
///
/// The bridge: "Bevor wir loslegen: Darf ich dich kurz kennenlernen?", with
/// English under it (he doesn't know their level yet; its answers are German
/// only). Two answers come in on "Darf", and he turns curious for
/// "kennenlernen?":
/// - "Klar, gerne!": all the questions;
/// - "Nur kurz mein Niveau": only the first; the level is all the tutor
///   needs to pitch his German, and the last thing he asks here
///   ([OnboardingScript.levelClosings]).
///
/// Each question comes in the way the sign-in page's words and buttons do,
/// with English under it and under each answer for A0 and A1. The level
/// question has its English for everyone (he doesn't know their level as he
/// asks it), its answers none (the user's choice, 2026-12-10). He asks it attentive, his eyes on the learner (his mouth
/// shaping each sound: see onboarding_lines.dart), and turns curious
/// (asking) so that its tilt lands on the last word
/// ([OnboardingLine.askAt]). While the learner chooses, he is encouraging,
/// and looks down at the answers and back now and then ([_lookDown]):
/// 1. "Auf welchem Niveau bist du gerade in Deutsch?": one answer;
/// 2. "Wofür möchtest du Deutsch vor allem nutzen?": any number, then
///    "Weiter";
/// 3. "Wie lernst du am liebsten?": any number, then "Weiter".
///
/// Since 2026-12-22 there are more, each with one answer and, as the bridge,
/// only a nod or a brow flash for it before the page goes on: after the level
/// "Was ist deine Muttersprache?"; and after the goals, for a learner who
/// picked the exam, "Welche Prüfung möchtest du machen?" and, if they know
/// which, "Wann ist deine Prüfung?", where a calendar opens or they say they
/// don't know yet. There are no recordings of these three yet, so he asks
/// them without a word ([OnboardingLine.voiced]).
///
/// Each answer tapped gets his reaction at once, a brow flash or a nod, in
/// turn, unless his last gesture began less than 1.5 s before (then only his
/// glance at it); picking among several doesn't stop him. Once a question
/// is answered (a level, or "Weiter", which gets no gesture of its own),
/// nobody is in a hurry:
/// - he takes it in, silent, for [_takeInMs], his eyes coming up from what
///   was tapped;
/// - he replies ([OnboardingScript.levelReplies] and so on; to the goals, in
///   words for their level, [OnboardingScript.goalsReplies], with English under
///   them for A0 and A1), his face scored to the words; they take the
///   question's place, in his speech bubble right under him ([SpeechBubble]),
///   after his first word for a level (until then another level can be
///   picked), else at once;
/// - he holds his face for [_afterReplyMs] before his words leave and he
///   settles back to attentive for the next question.
///
/// The reply to the last answer ([OnboardingScript.closings]: to the styles, or
/// to just the level) is the closing line too, one line on one screen: what he
/// takes from the answer, that he has what he needs, and that they can start.
/// He settles back to attentive [_settleAfterClosingMs] after his voice ends,
/// holds that face, his words leave [_afterClosingMs] after it ends, and
/// [onDone] hands him over with the [LearnerProfile], his face already still.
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
///
/// Since 2026-12-12 (first contact):
/// - his words light up as he says them ([SpokenText], timed by the
///   forced alignment of each clip, [SpokenProgress]): a question or reply
///   shows whole, its words waiting in a faint ink, each lit as it's heard;
///   cut short, or without his voice, they're all lit at once; the English
///   under them is never dimmed;
/// - on the full path, progress dots (four; five with an exam) at the top say where the learner
///   is ([ProgressDots]): the question they're on a short pill, which slides
///   on as they answer, the answered ones filled; they leave with the
///   closing line's words. The brief path (one question) has none;
/// - his glow warms with his voice, as on the tutor page;
/// - a pick is felt and seen ([AnswerChip]): a light tick, the tint
///   spreading from the finger.
///
/// Calmer since 2026-12-14: its words and answers settle into place, one
/// after the other, on one curve without a bounce ([AppMotion.settle],
/// [AppMotion.enter]); they used to pop in.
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

/// "Andere Sprache": none of those offered.
enum _OtherLanguage { other }

/// "Weiß noch nicht": which exam.
enum _ExamUnsure { unsure }

/// The answers to when the exam is.
enum _When {
  /// Opens the calendar; picked, it says the day.
  pick('Datum wählen', 'Pick a date'),
  unsure('Weiß noch nicht', 'Not sure yet');

  const _When(this.label, this.english);

  final String label, english;
}

/// The page's steps: the bridge, then the questions.
enum _Step {
  bridge,
  level,
  native,
  goals,
  exam,
  examDate,
  style;

  /// What he asks.
  OnboardingLine questionIn(OnboardingScript script) => switch (this) {
    bridge => script.bridge,
    level => script.level,
    native => script.native,
    goals => script.goals,
    exam => script.exam,
    examDate => script.examDate,
    style => script.style,
  };

  /// Any number of answers, then "Weiter".
  bool get multi => this == goals || this == style;

  /// One answer, which gets no words of his: the page goes on from it.
  bool get wordless =>
      this == bridge || this == native || this == exam || this == examDate;

  List<Object> get answers => switch (this) {
    bridge => _Offer.values,
    level => CefrLevel.values,
    native => const [...ExplanationLanguage.offered, _OtherLanguage.other],
    exam => const [...TargetExam.values, _ExamUnsure.unsure],
    examDate => _When.values,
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
  // follows and the answers pop in one after another; he starts asking a
  // moment later.
  static const _speakAtMs = 450;

  /// The breath: the bridge comes this long after the page takes Nico
  /// over, in the face the welcome settled into; or this long after the
  /// page has faded in, when it opened on its own.
  static const _breathMs = 900;
  static const _firstAfterFadeInMs = 900;

  /// The bridge: he starts it this long after its words start rising; its
  /// answers come in just before "Darf" ([OnboardingLine.chipsAt]), one
  /// after the other, as on the sign-in page.
  static const _bridgeSpeakAtMs = 300;
  static const _offersLeadMs = 100;

  // The reveal, within [_reveal]: the question, its hint, then each answer.
  static const _revealMs = 800;
  static const _questionInMs = (0, 450);
  static const _hintInMs = (100, 500);
  static const _answersFromMs = 150;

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

  /// He has asked: curious a moment longer, then encouraging while the
  /// learner chooses, looking down at the answers once and back, again
  /// every 4 to 6 s at random: the Lesson demo's Look down (eyes first, the
  /// lids with them, the head 75 % of the way, held 0.9 s).
  static const _askHoldMs = 500;
  static const _lookDownGap = (
    Duration(milliseconds: 4000),
    Duration(milliseconds: 6000),
  );
  static const _lookDownDwell = Duration(milliseconds: 900);
  static const _lookDownHead = 0.75;

  /// A question is answered: he takes it in for this long, without a word,
  /// before he replies.
  static const _takeInMs = 420;

  /// His eyes go to what was tapped (any touch aims them); they come up to
  /// the learner this long after the tap, and stay.
  static const _eyesUpMs = 260;
  static const _eyeContact = Duration(seconds: 2);

  /// A glance away as he speaks ([FaceCue.glance]).
  static const _glance = Duration(milliseconds: 850);

  /// He has replied: he holds his face this long before the page goes on; a
  /// little longer after the closing line, before it ends.
  static const _afterReplyMs = 550;
  static const _afterClosingMs = 650;

  /// After the closing line he settles back to attentive this soon after his
  /// voice ends (its mouth back to rest from the line's last smile), not as
  /// his words leave: his face is still well before the next page takes him,
  /// so it doesn't change with the switch (the user's choice, 2026-12-08:
  /// on the short path the closing's smile was still easing as the home
  /// page came in).
  static const _settleAfterClosingMs = 200;

  /// The closing line can't be tapped ahead of sooner than this after its
  /// words start coming in: the tap may have been meant for the answer.
  static const _aheadAfterMs = 600;

  /// Answering the bridge: the next step comes this long after the tap.
  static const _nextAfterMs = 600;

  /// A step's words leaving: up and out, as the welcome's do.
  static const _clearTime = Duration(milliseconds: 400);

  /// The progress dots coming in, or going with the last words.
  static const _dotsInTime = Duration(milliseconds: 450);

  /// The steps the progress dots stand for, on the full path: the exam's two
  /// questions share one, there as soon as the goal is picked.
  List<_Step> get _dotted => [
    _Step.level,
    _Step.native,
    _Step.goals,
    if (_goals.contains(LearningGoal.exam)) _Step.exam,
    _Step.style,
  ];

  /// The dot's step for [step].
  static _Step _dotOf(_Step step) => step == _Step.examDate ? _Step.exam : step;

  /// What each tap gets besides his glance at it: a brow flash or a nod, in
  /// turn ([TapReactions]).
  late final TapReactions _taps = widget.taps ?? TapReactions();

  /// Nico: his face, gaze, mouth and glow, from the page before and on to
  /// the next.
  late final TutorPresence _nico = widget.presence ?? TutorPresence();

  /// What he says here.
  OnboardingScript get _script => _nico.tutor.lines.onboarding;
  TutorLook get _look => _nico.look;
  TutorLipSync get _lipSync => _nico.lipSync;

  final _gestures = StreamController<TutorGesture>.broadcast();
  final _faceKey = GlobalKey();
  final _answersKey = GlobalKey();

  /// His words on screen, lit as he says them ([SpokenText]).
  final _spoken = SpokenProgress();

  /// His light following his voice, as on the tutor page.
  late final VoiceGlowFollower _glow;

  /// The questions' progress dots, on the full path: in with the first
  /// question, out with the closing line's words.
  late final _dotsIn = AnimationController(vsync: this, duration: _dotsInTime);

  /// Each line, its load once started, and whether it loaded (null until
  /// then).
  late final Map<OnboardingLine, VoiceClip> _clips = {
    for (final line in _script.all)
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
  bool _answered = false; // the learner has picked something here
  bool _leaving = false; // the words are on their way out
  bool _movedOn = false; // he has wrapped up

  /// His reply to the step's answer, from the moment he takes it in.
  OnboardingLine? _reply;

  /// The words on screen: the step's line, until his reply takes its place.
  late OnboardingLine _words = _script.bridge;

  /// What a tap anywhere does: goes on from where he is. Null while the
  /// learner has an answer to give.
  VoidCallback? _ahead;

  _Offer? _offer;
  CefrLevel? _level;
  Object? _native; // an ExplanationLanguage, or _OtherLanguage
  Object? _exam; // a TargetExam, or _ExamUnsure
  _When? _when;
  DateTime? _examDate;
  bool _calendar = false; // it is open
  final _goals = <LearningGoal>[];
  final _styles = <LearningStyle>[];
  Timer? _nextTimer;

  /// The mood the welcome handed him over in, until he starts to speak.
  TutorMood? _carried;

  /// What the step, or what he's saying, has him look like.
  TutorMood _base = TutorMood.attentive;

  /// Running for [GestureTurns.reactionGap] from the last gesture he began:
  /// a tap's reaction waits for it.
  Timer? _gestureWait;

  /// His looks down at the answers while the learner chooses: the next one,
  /// and the one running (a finger lets go of it).
  Timer? _lookDownTimer;
  Timer? _lookingDown;
  final _random = math.Random();

  /// The words' reveal: the question, its hint and its answers, or a reply.
  late final _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _revealMs),
  );
  late final _questionIn = _span(_questionInMs);
  late final _hintIn = _span(_hintInMs);
  late final _replyIn = _span((0, _replyInMs), curve: AppMotion.curveEnter);
  late final List<Animation<double>> _answerIn = [
    for (var i = 0; i < CefrLevel.values.length; i++) _span(_answerSpan(i)),
  ];

  /// The bridge's answers, coming in with his voice.
  late final _offersIn = AnimationController(
    vsync: this,
    duration:
        AppMotion.enter + AppMotion.enterStep * (_Offer.values.length - 1),
  );

  late final List<Animation<double>> _offerIn = [
    for (var i = 0; i < _Offer.values.length; i++)
      CurvedAnimation(
        parent: _offersIn,
        curve: Interval(
          (AppMotion.enterStep * i).inMilliseconds /
              _offersIn.duration!.inMilliseconds,
          (AppMotion.enterStep * i + AppMotion.enter).inMilliseconds /
              _offersIn.duration!.inMilliseconds,
          curve: AppMotion.settle,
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
    final from = _answersFromMs + i * AppMotion.enterStep.inMilliseconds;
    return (from, from + AppMotion.enter.inMilliseconds);
  }

  Animation<double> _span((int, int) ms, {Curve curve = AppMotion.settle}) =>
      CurvedAnimation(
        parent: _reveal,
        curve: Interval(ms.$1 / _revealMs, ms.$2 / _revealMs, curve: curve),
      );

  TutorMood get _mood => _carried ?? _base;

  LearnerProfile get _profile => LearnerProfile(
    cefrLevel: _level!,
    goals: _goals,
    learningStyles: _styles,
    nativeLanguage: switch (_native) {
      final ExplanationLanguage language => language.code,
      _ => null,
    },
    exam: switch (_exam) {
      final TargetExam exam => exam,
      _ => null,
    },
    examDate: _examDate,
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
      _stopLookingDown();
      _look.release();
      _look.autoGlances = false;
    }
  }

  void _start() {
    _glow = VoiceGlowFollower(
      vsync: this,
      lipSync: _lipSync,
      into: _nico.voiceGlow,
    );
    final carried = _nico.handedOverMood;
    _nico.handedOverMood = null;
    // His look moves as on the Lesson screen's demo: the eyes lead, the
    // head follows them, eased.
    _look.natural = true;
    if (carried != null) {
      // Taken over as the welcome left him: nothing on him changes. His eyes
      // stay on the learner through the breath.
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
    _at(
      carried != null ? _breathMs : _firstAfterFadeInMs,
      () => _begin(_Step.bridge),
    );
  }

  /// Loads the lines one after another, in the order they may be needed, so
  /// the first ones are ready first and it never all happens at once. One
  /// that takes too long doesn't hold up the rest.
  Future<void> _prefetch() async {
    for (final line in _script.all) {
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
  /// and the level to the other questions, unless the learner only wanted to
  /// give their level; the exam's come only for those who learn for one. Null: it's the last, and his reply to it wraps up.
  _Step? get _next => switch (_step) {
    _Step.bridge => _Step.level,
    _Step.level => _offer == _Offer.brief ? null : _Step.native,
    _Step.native => _Step.goals,
    _Step.goals =>
      _goals.contains(LearningGoal.exam) ? _Step.exam : _Step.style,
    _Step.exam => _exam is TargetExam ? _Step.examDate : _Step.style,
    _Step.examDate => _Step.style,
    _Step.style => null,
  };

  /// What he says to the step's answer. (A wordless one's only gets a
  /// gesture.)
  OnboardingLine get _replyToAnswer => switch (_step) {
    _Step.bridge ||
    _Step.native ||
    _Step.exam ||
    _Step.examDate => throw StateError('no spoken reply to ${_step.name}'),
    _Step.level =>
      (_next == null ? _script.levelClosings : _script.levelReplies)[_level!]!,
    _Step.goals => _script.goalsReplies[_level!]!,
    _Step.style => _script.closing,
  };

  /// A step starts: its words come in, then he says his line, his eyes on
  /// the learner.
  void _begin(_Step step) {
    _run++;
    _hushTimers();
    _nextTimer?.cancel();
    _stopLookingDown();
    final question = step.questionIn(_script);
    _spoken.start(question);
    setState(() {
      _step = step;
      _words = question;
      _reply = null;
      _ahead = null;
      _leaving = false;
      _said = false;
      _answered = false;
      if (_carried == null) _base = TutorMood.attentive;
    });
    // The full path's questions get their progress dots.
    if (_offer == _Offer.full && _dotted.contains(_dotOf(step))) {
      if (context.reduceMotion) {
        _dotsIn.value = 1;
      } else if (_dotsIn.value == 0) {
        unawaited(_dotsIn.forward());
      }
    }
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
    final speakAt = step == _Step.bridge ? _bridgeSpeakAtMs : _speakAtMs;
    if (calm) {
      unawaited(_speak(step));
    } else {
      _lineAt(speakAt, () => unawaited(_speak(step)));
    }
  }

  /// Whether the step's question is open: asked, with no answer that ends
  /// it yet (of several, until "Weiter").
  bool get _open =>
      !_leaving &&
      !_movedOn &&
      _reply == null &&
      _words == _step.questionIn(_script) &&
      (!_answered || _step.multi);

  /// While the learner chooses: a look down at the answers and back to the
  /// learner, the Lesson demo's Look down; again 4 to 6 s later
  /// ([_lookDownGap]). Not while a finger aims him.
  void _lookDown() {
    _lookDownTimer?.cancel();
    if (!mounted || context.reduceMotion || !_open) return;
    if (_look.activeSource != TutorLookSource.touch) {
      _look.presentToward(
        _answersKey,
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
    if (context.reduceMotion) return;
    final (least, most) = _lookDownGap;
    _lookDownTimer = Timer(
      least + (most - least) * _random.nextDouble(),
      _lookDown,
    );
  }

  /// No more looks down, and none running.
  void _stopLookingDown() {
    _lookDownTimer?.cancel();
    if (_lookingDown?.isActive == true) _look.release();
    _lookingDown?.cancel();
  }

  /// He asks the step's question.
  Future<void> _speak(_Step step) async {
    final run = _run;
    final line = step.questionIn(_script);
    if (!line.voiced) {
      // Asked without a word: curious, then as after any question.
      if (!_answered) {
        _setFace(() {
          _carried = null;
          _base = TutorMood.asking;
        });
      }
      _saidIt();
      return;
    }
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
    // The bridge in the welcome's friendly, encouraging face; each question
    // attentive, until he turns curious for its last word ([_askIfOpen]).
    _setFace(() {
      _carried = null;
      _base = step == _Step.bridge
          ? TutorMood.encouraging
          : TutorMood.attentive;
    });
    _Moment sure(int ms, VoidCallback run) => (at: ms, run: run, sure: true);
    _say(line, loaded, [
      if (step == _Step.bridge)
        sure(line.chipsAt! - _offersLeadMs, _offerAnswers),
      sure(line.askAt!, _askIfOpen),
      sure(line.end, _saidIt),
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
      // All his words lit once he's through them (also if his voice stalls).
      (at: line.end, run: () => _spoken.whole(line), sure: true),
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
            // Each word lights up as it's heard.
            ..._spoken.cues(line, guard: _now),
          ],
        ),
      );
      // If his voice stalls, the page doesn't wait for it.
      for (final moment in timed) {
        if (moment.sure) _lineAt(moment.at + _stallMs, moment.run);
      }
    } else {
      // Without his voice his words are read, not heard: all lit at once.
      // The same moments on the page's own clock.
      _spoken.whole(line);
      for (final moment in timed) {
        _lineAt(moment.at, moment.run);
      }
    }
  }

  /// A moment of his face as he speaks.
  void _act(FaceCue cue) {
    if (cue.mood case final mood?) _setFace(() => _base = mood);
    if (cue.gesture case final gesture?) _perform(gesture);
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

  /// Toward the question's last word: curious (asking), its own tilt landing
  /// on the word, while nothing has answered it yet.
  void _askIfOpen() {
    if (!_answered) _setFace(() => _base = TutorMood.asking);
  }

  /// He has said the question, or stopped: curious a moment longer, then
  /// encouraging while the learner chooses, looking down at the answers now
  /// and then.
  void _saidIt() {
    // Whatever of the question he didn't get to say stays readable.
    _spoken.whole(_step.questionIn(_script));
    if (_said) return;
    _said = true;
    _lineAt(_askHoldMs, () {
      if (!_open) return;
      _setFace(() => _base = TutorMood.encouraging);
      _lookDown();
    });
  }

  /// He has replied (once: his voice and its stall timer may both say so):
  /// he holds his face a moment, then the page goes on.
  void _replied() {
    if (_reply case final reply?) _spoken.whole(reply);
    if (_said) return;
    _said = true;
    if (_next == null) {
      _lineAt(
        _settleAfterClosingMs,
        () => _setFace(() => _base = TutorMood.attentive),
      );
    }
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
    // What he didn't get to say of it stays readable.
    _spoken.whole(line);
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

  /// setState for what he looks like.
  void _setFace(VoidCallback change) => setState(change);

  /// [gesture], timed to his words (or a tap's reaction, [_react]). The face
  /// plays it unless another still plays (`TutorCharacter.calm`).
  void _perform(TutorGesture gesture) {
    if (context.reduceMotion) return;
    if (GestureTurns.moves(gesture)) {
      _gestureWait?.cancel();
      _gestureWait = Timer(GestureTurns.reactionGap, () {});
    }
    _gestures.add(gesture);
  }

  /// A tap's reaction, [gesture], at once (the user's brief: within about
  /// 150 ms), if his last gesture began [GestureTurns.reactionGap] ago or
  /// more; otherwise his glance at what was tapped is all.
  void _react(TutorGesture gesture) {
    if (_gestureWait?.isActive == true) return;
    _perform(gesture);
  }

  bool _picked(Object answer) =>
      answer == _offer ||
      answer == _level ||
      answer == _native ||
      answer == _exam ||
      answer == _when ||
      _goals.contains(answer) ||
      _styles.contains(answer);

  /// An answer is tapped: picked (or, for the later questions, unpicked),
  /// and he reacts. A level is the whole answer: he takes it in and replies.
  void _pick(Object answer) {
    final step = _step;
    if (_leaving || _words != step.questionIn(_script)) return;
    // The same one-answer pick again, while the page is going on from it.
    final goingOn = _reply != null || _nextTimer?.isActive == true;
    if (!step.multi && _picked(answer) && goingOn) return;
    if (_calendar) return;
    if (answer == _When.pick && _examDate == null) {
      unawaited(_askDate());
      return;
    }
    _answered = true;
    if (!step.multi) {
      _said ? _stopVoice() : _hush();
    } else if (_said) {
      // Picking among several doesn't interrupt him; only a voice that
      // stalled, and that the page went on without, is let go.
      _stopVoice();
    }
    _setFace(() {
      // Choosing: encouraging (a tap while he asks ends the asking look).
      _carried = null;
      _base = TutorMood.encouraging;
      switch (answer) {
        case final _Offer offer:
          _offer = offer;
        case final CefrLevel level:
          _level = level;
        case ExplanationLanguage() || _OtherLanguage():
          _native = answer;
        case TargetExam() || _ExamUnsure():
          _exam = answer;
        case final _When said:
          _when = said;
          if (said == _When.unsure) _examDate = null;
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
    // His reaction: a brow flash or a nod ("Klar, gerne!", "Nur kurz…" nod).
    _react(_taps.next(yes: answer is _Offer).first);
    if (step.wordless) {
      _stopLookingDown();
      // A glance at it (the touch let go of), then his eyes on the learner:
      // nothing takes them back down as the page goes on.
      _look.tapped();
      _lineAt(_eyesUpMs, _eyesOnLearner);
      _nextTimer?.cancel();
      // How much to ask is read later on, so the last pick counts.
      _nextTimer = Timer(const Duration(milliseconds: _nextAfterMs), () {
        if (mounted) _goOn();
      });
    } else {
      // His eyes went to what was touched: a glance, then back to the
      // learner, and his next look down at the answers waits its turn again.
      _look.tapped();
      _syncContinue();
      _nextLookDown();
    }
  }

  /// "Datum wählen": the calendar. A day picked is the answer; closed, the
  /// question stays open.
  Future<void> _askDate() async {
    final run = _run;
    _calendar = true;
    _nextTimer?.cancel();
    _said ? _stopVoice() : _hush();
    _stopLookingDown();
    _look.tapped();
    final day = await ExamDate.pick(context);
    _calendar = false;
    if (!mounted || run != _run) return;
    if (day == null) {
      // What they had said before still holds.
      _when == null ? _nextLookDown() : _pick(_when!);
      return;
    }
    _examDate = day;
    _pick(_When.pick);
  }

  /// The question is answered: he takes it in without a word, his eyes
  /// coming up from what was tapped, and then says [reply].
  void _takeIn(OnboardingLine reply) {
    _run++;
    _hushTimers();
    _stopLookingDown();
    _spoken.start(reply);
    _setFace(() {
      _reply = reply;
      _said = false;
      _base = TutorMood.encouraging;
    });
    // Nothing else holds his eyes: they're free to go to what was tapped.
    _look
      ..autoGlances = false
      ..interestIn(null)
      ..release();
    // A level gets its reaction at once: a brow flash or a nod, in turn; a
    // brow flash for C1+, whose reply is proud (it nods by itself). "Weiter"
    // gets none (the user's choice): his reply's own first gesture follows.
    if (_step == _Step.level) {
      _react(
        _level == CefrLevel.c1 ? TutorGesture.browFlash : _taps.next().first,
      );
    }
    _lineAt(_eyesUpMs, _eyesOnLearner);
    _lineAt(_takeInMs, () => unawaited(_sayReply(reply)));
    if (reply.clearAt == null) _showReply();
  }

  /// His eyes come up from what was tapped to the learner, and stay while he
  /// speaks.
  void _eyesOnLearner() {
    if (context.reduceMotion) return;
    _look.lookAt(Offset.zero, duration: _eyeContact);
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

  /// On to the next step, or, after the last, to the next page: he settles
  /// back to attentive (the face lets Proud's own sequence end first), also
  /// if his line was cut short or his voice stalled before he got there.
  void _goOn() {
    final next = _next;
    _setFace(() => _base = TutorMood.attentive);
    if (next != null) {
      _leave(next);
      return;
    }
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
    _stopLookingDown();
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
    _stopLookingDown();
    setState(() {
      _leaving = true;
      _ahead = null;
    });
    // The progress dots go with the last words.
    if (_dotsIn.value > 0) {
      unawaited(_dotsIn.animateBack(0, duration: context.motion(_clearTime)));
    }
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
    // A finger takes his eyes from a look down at the answers.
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
    for (final timer in [..._timers, ..._lineTimers]) {
      timer.cancel();
    }
    _nextTimer?.cancel();
    _gestureWait?.cancel();
    _lookDownTimer?.cancel();
    _lookingDown?.cancel();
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
    _glow.dispose();
    _spoken.dispose();
    _reveal.dispose();
    _offersIn.dispose();
    _continue.dispose();
    _clear.dispose();
    _dotsIn.dispose();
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
          top: _dots(),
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
              lipSync: _lipSync,
              // Not once he has an answer to reply to.
              onTapReact: _reply == null,
              // Intro's manner: calm blinks, one gesture at a time, only
              // the Lesson demo's.
              calm: true,
              // His words leave for the home page: no blink on the switch.
              handingOver: _movedOn,
            ),
          ),
          band: IgnorePointer(
            ignoring: _leaving,
            child: words == step.questionIn(_script)
                ? Rise(
                    progress: _wordsStay,
                    rise: -6,
                    child: _Deck(
                      key: ValueKey(words),
                      line: words,
                      said: _spoken.of(words),
                      hint: _hintOf(step, words),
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
                    said: _spoken.of(words),
                    hint: words.hintFor(_level),
                    shown: _replyShown,
                    onAhead: _ahead,
                  ),
          ),
        ),
      ),
    );
  }

  /// The full path's progress dots, at the top: the question the learner is
  /// on a short pill, the answered ones filled; as they answer, the pill
  /// slides on to the next. The brief path (one question) has none.
  Widget? _dots() {
    if (_offer != _Offer.full) return null;
    final answered = _reply != null || _movedOn;
    final dotted = _dotted;
    final on = dotted.indexOf(_dotOf(_step)) + (answered ? 1 : 0);
    return IgnorePointer(
      child: Padding(
        padding: const EdgeInsets.only(
          top: ProgressDots.centreY - ProgressDot.size / 2,
        ),
        child: Center(
          child: Rise(
            progress: CurvedAnimation(
              parent: _dotsIn,
              curve: AppMotion.curveEnter,
            ),
            rise: -4,
            child: ProgressDots(
              marks: [
                for (var i = 0; i < dotted.length; i++)
                  i < on
                      ? StepMark.done
                      : i == on
                      ? StepMark.current
                      : StepMark.waiting,
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// A question's English: the bridge's and the level question's for
  /// everyone (he doesn't know their level as he asks them, and theirs
  /// mustn't go as a level is tapped), the others' as [OnboardingLine.hintFor]
  /// says.
  String? _hintOf(_Step step, OnboardingLine line) => switch (step) {
    _Step.bridge || _Step.level => line.hintFor(null),
    _ => line.hintFor(_level),
  };

  /// An answer's English, after the level: for A0 and A1 only.
  String? _beginners(String english) => switch (_level) {
    null || CefrLevel.a0 || CefrLevel.a1 => _roomy(english),
    _ => null,
  };

  /// Text set this much larger than usual, or more, leaves no room for the
  /// answers' English: with it the questions had to shrink to well under
  /// the size the learner chose (to 0.40 on a small phone at ×2), undoing
  /// their setting. The question keeps its English.
  static const _largeText = 1.15;

  /// [english] under an answer, unless the text is set large.
  String? _roomy(String english) =>
      MediaQuery.textScalerOf(context).scale(14) / 14 >= _largeText
      ? null
      : english;

  /// One of a question's answers of which only one holds.
  Widget _single(
    Object answer,
    String text, {
    String? english,
    Locale? locale,
  }) => AnswerChip(
    text: text,
    // Not where it says the same ("telc B1").
    hint: english == null || english == text ? null : _beginners(english),
    locale: locale,
    exclusive: true,
    selected: _picked(answer),
    onPressed: () => _pick(answer),
  );

  Widget _answer(_Step step, int i, Object answer) => _AnswerIn(
    // (Of many answers, those past the last span come in with it.)
    progress: step == _Step.bridge
        ? _offerIn[i]
        : _answerIn[math.min(i, _answerIn.length - 1)],
    ready: _readyShare,
    child: switch (answer) {
      final _Offer offer => AnswerChip(
        text: offer.label,
        exclusive: true,
        selected: _picked(offer),
        onPressed: () => _pick(offer),
      ),
      // German only, as the bridge's (the user's choice, 2026-12-10).
      final CefrLevel level => AnswerChip(
        lead: level.code,
        text: level.description,
        exclusive: true,
        selected: _picked(level),
        onPressed: () => _pick(level),
      ),
      // By its own name: a learner finds their language by it.
      final ExplanationLanguage language => _single(
        language,
        language.own,
        locale: language.locale,
      ),
      _OtherLanguage.other => _single(
        answer,
        'Andere Sprache',
        english: 'Another language',
      ),
      final TargetExam exam => _single(exam, exam.label, english: exam.english),
      _ExamUnsure.unsure => _single(
        answer,
        _When.unsure.label,
        english: _When.unsure.english,
      ),
      _When.pick when _examDate != null => _single(
        answer,
        ExamDate.label(_examDate!),
      ),
      final _When said => _single(said, said.label, english: said.english),
      final LearningGoal goal => AnswerChip(
        text: goal.label,
        hint: _beginners(goal.english),
        selected: _picked(goal),
        onPressed: () => _pick(goal),
      ),
      final LearningStyle style => AnswerChip(
        text: style.label,
        hint: _beginners(style.english),
        selected: _picked(style),
        onPressed: () => _pick(style),
      ),
      _ => const SizedBox.shrink(),
    },
  );
}

/// A question: the words, their English [hint] if the learner gets one, and the
/// answers in a centred wrap, with "Weiter" under them for the questions that
/// take several. Laid out at the stage's full width; if it's taller than the
/// room under Nico (a small phone, big text), it shrinks to fit rather than
/// move him.
class _Deck extends StatelessWidget {
  const _Deck({
    super.key,
    required this.line,
    required this.said,
    required this.hint,
    required this.questionIn,
    required this.hintIn,
    required this.answers,
    required this.answersKey,
    required this.continueIn,
    this.onContinue,
  });

  final OnboardingLine line;

  /// How many of its words he has said ([SpokenText]).
  final ValueListenable<int> said;

  /// [line] in English, under it; null: none.
  final String? hint;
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
                    child: _Question(line.text, said: said),
                  ),
                  if (hint case final hint?) ...[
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
                      height: ContinueButton.height,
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
                          child: ContinueButton(onPressed: onContinue),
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

/// An answer coming in: it settles up into place, and takes taps once it's
/// [ready] of the way in.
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
      child: Rise(
        progress: progress,
        rise: AppMotion.enterRise,
        fromScale: AppMotion.enterScale,
        child: child,
      ),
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
    required this.said,
    required this.shown,
    this.hint,
    this.onAhead,
  });

  final String text;

  /// How many of its words he has said ([SpokenText]).
  final ValueListenable<int> said;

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
  const _Question(this.text, {required this.said});

  final String text;

  /// How many of its words he has said ([SpokenText]).
  final ValueListenable<int> said;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      attributedLabel: german(text),
      liveRegion: true,
      excludeSemantics: true,
      child: SpokenText(
        text,
        said: said,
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
