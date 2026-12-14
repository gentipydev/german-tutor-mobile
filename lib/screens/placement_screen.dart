import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../learner/learner_profile.dart';
import '../placement/placement_estimate.dart';
import '../placement/placement_items.dart';
import '../placement/placement_record.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/answer_chip.dart';
import '../widgets/continue_button.dart';
import '../widgets/placement/answer_card.dart';
import '../widgets/placement/card_field.dart';
import '../widgets/placement/level_arc.dart';
import '../widgets/placement/placement_metrics.dart';
import '../widgets/placement/sentence_card.dart';
import '../widgets/placement/sentence_flow.dart';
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
import 'line_player.dart';
import 'onboarding_lines.dart';
import 'placement_lines.dart';
import 'spoken_progress.dart';

/// The placement check after onboarding (2026-12-10): a short game in which
/// Nico finds out about where the learner stands, played entirely from his
/// recorded lines, so it costs no live call.
///
/// He offers it ("Eine Sache noch: Lust auf ein kleines Spiel?…"); "Lieber
/// nicht" moves on. Then seven cards (fewer for a beginner who knows none
/// of them, or after three "Weiß nicht" running), each picked by the estimate
/// ([PlacementEstimate]) to land about six times in ten:
/// - **picture**: four emoji cards; he asks for one;
/// - **talk**: he asks the learner something; three replies rise from below;
/// - **gap**: a sentence with a slot; the tapped word flies in;
/// - **build**: a sentence with slots; tiles go in as they're tapped.
///
/// He starts each question first; its words and cards come in on his first
/// words (the user's ask, 2026-12-10: the learner hears him, then looks at
/// the options). The cards come out of his question, one after another, to
/// their places around him, in the room beside his jaw and in the band under
/// him ([CardField]), and breathe there a little, together. After the first
/// question of a kind he looks them over the way the Lesson demo's "Look at
/// this" does: at the cluster, then one half and the other (never at one
/// card, so his eyes never give an answer away); and his eyes follow the
/// learner's finger.
///
/// A tap: a word goes into its sentence; a picture or a reply stays where it
/// is, picked. The others fade back, all alike, while he takes it in: which
/// one is right, he says. Then he reacts. Right ("Genau!", a nod): the card
/// turns sage, goes to his question and sends one soft ring of light out.
/// Wrong (gently), or "Weiß nicht" ("Macht nichts!"): the right card lights
/// up where it is. Then all of it goes, and the progress pill slides on.
///
/// At the end: "Fertig! Mal sehen…", and a fine line draws itself, the
/// levels he can find ([LevelArc]); his estimate ("Ich schätze: ungefähr
/// A2…") and how it compares with the level they gave
/// ([PlacementLines.comparing]); "Los geht's!" hands him on. The learner's
/// level never changes (the user's decision, 2026-12-10): the page hands back
/// a [PlacementRecord] to save.
///
/// The estimate is a reveal: as he starts it, the arc climbs, the code in its
/// middle rolling up in a quiet ink, each level a light tick; it lands on his
/// estimate as he says the level (its word's time in the clip), with a firm
/// tap, the accent colour and a ring of light.
///
/// Calm since 2026-12-14 (the user's ask: lighter, not overloaded): things
/// travel only where the journey means something (a word into its sentence,
/// a right answer to his question), on one curve without a bounce
/// ([AppMotion.settle]); light in place of confetti, sparkles and dots
/// flying round his head.
///
/// The words in his bubble, and the cards' questions in it, light up as he
/// says them ([SpokenText], `LinePlayer.spoken`), and his glow warms with
/// his voice, as on the tutor page. He stays where and as the page before
/// left him ([TutorPresence], [TutorStage]); calm, the Lesson screen's
/// moods. With reduce motion the pauses stay, everything is in place at
/// once, and he doesn't look or gesture.
class PlacementScreen extends StatefulWidget {
  const PlacementScreen({
    super.key,
    required this.level,
    required this.onDone,
    this.presence,
    this.voice,
    this.random,
    this.bank = PlacementItems.all,
  });

  /// The level the learner gave in onboarding (A0–B1).
  final CefrLevel level;

  /// Called once the page has cleared itself away, leaving only Nico, with
  /// what to save.
  final void Function(PlacementRecord record) onDone;

  /// Nico, shared with the pages before and after; null keeps him here.
  final TutorPresence? presence;

  /// Makes the clips he speaks with; null plays the recordings.
  final VoiceMaker? voice;

  /// The cards' and the layouts' draw; null is a fresh one.
  final math.Random? random;

  /// The cards to choose from (tests give fewer).
  final List<PlacementItem> bank;

  @override
  State<PlacementScreen> createState() => _PlacementScreenState();
}

enum _Phase { opening, offer, intro, round, finale, leaving }

/// One card on the page.
class _Card {
  _Card({
    required this.index,
    required this.option,
    required this.correct,
    required this.slot,
    required this.size,
    this.order,
  });

  final int index;

  /// Null: "Weiß nicht".
  final PlacementOption? option;
  final bool correct;

  /// A build tile's place in the right order.
  final int? order;
  final CardSlot slot;
  final Size size;

  Rect? to; // where it's going now; null: its slot
  Duration move = Duration.zero;
  double opacity = 1;
  CardLook look = CardLook.idle;
  bool lifted = false;
  bool gone = false; // left the page: no taps
  int? placed; // a build tile in this slot
  bool get unsure => option == null;
}

/// One item on the page.
class _Round {
  _Round({
    required this.item,
    required this.number,
    required this.layout,
    required this.cards,
    required this.prompt,
    required this.dealt,
    required this.flow,
    required this.reactions,
    required this.lookOver,
  });

  final PlacementItem item;
  final int number; // 1-based

  /// The first of its kind: after his question he looks the cards over,
  /// then these halves in turn. Null: he doesn't.
  final List<CardSide>? lookOver;
  final CardLayout layout;
  final List<_Card> cards; // the options as shown, "Weiß nicht" last
  final OnboardingLine prompt;
  final AnimationController dealt;

  /// A gap or build item's sentence; null for the other kinds.
  final SentenceFlow? flow;

  /// What sits in each slot of the sentence (null: nothing yet), whether
  /// each slot shows as empty, and how long the sentence takes to follow the
  /// last change.
  late final List<_Card?> fill = List.filled(flow?.slots ?? 0, null);
  late final List<bool> empty = List.filled(flow?.slots ?? 0, true);
  Duration flowMove = Duration.zero;
  final ({OnboardingLine right, OnboardingLine wrong, OnboardingLine unsure})
  reactions;
  final clock = Stopwatch();
  bool shown = false; // its words and cards are on the page
  bool answered = false;
  bool closing = false; // on its way out
  bool asked = false; // his question is through
  bool reacted = false; // his reaction is through
  bool open = false; // the cards take taps
  PlacementOutcome? outcome;
  _Card? chosen;

  /// A build's tiles in their slots, in order (they fill from the first).
  List<_Card> get built => [for (final card in fill) ?card];

  bool seated(_Card card) => fill.contains(card);

  Iterable<_Card> get options => cards.where((c) => !c.unsure);
  _Card get unsure => cards.last;
  _Card get correct => options.firstWhere((c) => c.correct);
}

class _PlacementScreenState extends State<PlacementScreen>
    with TickerProviderStateMixin {
  // ---- Timing (ms) --------------------------------------------------------

  /// Nothing new for this long after the page takes him over.
  static const _breathMs = 600;

  /// A line's words come in, then he says it this long after.
  static const _speakAtMs = 300;
  static const _bubbleInMs = 200;
  static const _clearTime = Duration(milliseconds: 400);

  /// The offer's answers come in this long before their word, one after
  /// the other ([AppMotion.enter]), taking taps once [_readyShare] of the way
  /// in.
  static const _chipsLeadMs = 100;
  static const _readyShare = 0.6;

  /// A card comes in over [_dealMs], each [_dealStepMs] after the last.
  static const _dealMs = 480;
  static const _dealStepMs = 60;

  /// While they wait, the cards rise and sink by [_floatBy] points, one breath
  /// of [_breathS] seconds going through them, each [_lag] of it after the
  /// one before. A finger down calms them.
  static const _floatBy = 1.5;
  static const _breathS = 5.2;
  static const _lag = 0.08;
  static const _calmIn = Duration(milliseconds: 180);
  static const _calmOut = Duration(milliseconds: 500);

  /// A card's question: his voice first; its words and cards come in this
  /// long after his first sound is heard.
  static const _voiceLeadMs = 150;

  /// His look over the first cards of a kind, this long after his question:
  /// the cluster, then each half.
  static const _lookOverBeatMs = 250;
  static const _presentDwell = Duration(milliseconds: 450);
  static const _presentHead = 0.6;
  static const _sweepMs = 460;

  /// While he waits: a look down at the cards now and then.
  static const _lookDownGap = (
    Duration(milliseconds: 4000),
    Duration(milliseconds: 6000),
  );
  static const _lookDownDwell = Duration(milliseconds: 900);
  static const _lookDownHead = 0.75;

  /// After a talk question: encouraging, then he looks down at the replies.
  static const _askHoldMs = 500;

  /// A tap: his eyes on it, back on the learner at [_eyesUpMs], his
  /// reaction at [_takeInMs].
  static const _eyesUpMs = 260;
  static const _eyeContact = Duration(seconds: 2);
  static const _takeInMs = 420;

  /// Moves of a card: into the sentence, or to his question; the cards out
  /// of the running making way for it; and all of it fading as the next card
  /// comes.
  static const _toStage = Duration(milliseconds: 480);
  static const _aside = Duration(milliseconds: 160);
  static const _away = Duration(milliseconds: 300);

  /// A right answer's ring of light leaves it this long after he reacts, as
  /// the card gets to his question.
  static const _ringAtMs = 170;

  /// A gap's wrong word steps down; the right one sets off this long after.
  static const _swapMs = 120;

  /// Between the sentence and a wrong word parked under it.
  static const _parkGap = 4.0;

  /// A built sentence turns green tile by tile, this far apart.
  static const _rippleMs = 60;

  /// After his reaction, the answer stays this long before it goes.
  static const _holdMs = 500;

  /// The finale: the arc's line draws itself over this long, from "Mal
  /// sehen…" on.
  static const _drawMs = 800;

  /// After his last line, he settles, and the page goes on.
  static const _afterLastMs = 650;
  static const _settleAfterMs = 200;

  /// Between two of his lines that follow each other.
  static const _betweenMs = 260;

  /// The progress dots, centred at the top: the app's one progress
  /// language ([ProgressDot]), as onboarding's; they come in one after the
  /// other, [_dotsStepMs] apart, as the game starts.
  static const _dotsStepMs = 45;
  static const _dotInMs = 420;

  /// The level reveal: the arc climbs to just under his estimate, ending
  /// this long before he says the level, and lands on it as he does, over
  /// [_landMs]. Without a level in his words (A0) it lands [_landA0Ms]
  /// after he has taken his moment.
  static const _climbEndsBeforeMs = 250;
  static const _landMs = 240;
  static const _landA0Ms = 350;

  /// The bubble's quick change between two lines that follow each other
  /// ([_swap]).
  static const _swapOutMs = 160;

  // ---- State --------------------------------------------------------------

  late final TutorPresence _nico = widget.presence ?? TutorPresence();
  TutorLook get _look => _nico.look;
  late final math.Random _random = widget.random ?? math.Random();
  late final int _seed = _random.nextInt(1 << 30);
  late final PlacementEstimate _check = PlacementEstimate(
    self: widget.level,
    bank: widget.bank,
    random: math.Random(_seed),
  );
  late final LinePlayer _player = LinePlayer(
    lines: PlacementLines.all,
    lipSync: _nico.lipSync,
    voice: widget.voice,
    alive: () => mounted,
    onFace: _act,
  );

  final _gestures = StreamController<TutorGesture>.broadcast();
  final _faceKey = GlobalKey();
  final _fieldKey = GlobalKey();
  final _clusterKey = GlobalKey();

  _Phase _phase = _Phase.opening;
  bool _begun = false;
  bool _movedOn = false;

  /// His words in the band (offer, intro, decline, finale); null: none.
  OnboardingLine? _words;
  _BandControls _controls = _BandControls.none;

  StageGeometry? _stage;
  _Round? _round;
  final _dots = List<_DotState>.generate(
    PlacementEstimate.length,
    (_) => _DotState.waiting,
  );

  final _kinds = <PlacementKind>{}; // kinds shown so far
  final _promptCount = <PlacementKind, int>{};
  final _bands = <PlacementBand>{}; // bands shown so far
  int _harder = 0; // "Jetzt wird's kniffliger!" said
  int _unsureRun = 0;
  final _turns = <String, int>{}; // reaction rotation
  bool _gameOn = false; // the dots show from "Klar, gerne!" on
  bool? _taken; // the offer's answer; null: none yet

  /// What he says over the arc, one after the other: the arc keeps room for
  /// the longest, so it stays where it is as they change.
  List<OnboardingLine> _lastLines = const [];
  CefrLevel? _estimate;
  PlacementRecord? _record;

  TutorMood? _carried;
  TutorMood _base = TutorMood.attentive;
  Timer? _gestureWait;
  Timer? _lookDownTimer;
  Timer? _lookingDown;
  bool _pointerDown = false;

  /// A word or tile is held down: the sentence's empty slots brighten.
  final _wordDown = ValueNotifier<bool>(false);
  late final AppLifecycleListener _lifecycle;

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
  late final _chipsIn = AnimationController(
    vsync: this,
    duration: AppMotion.enter + AppMotion.enterStep,
  );

  /// The ring of light leaving a right answer.
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);

  /// The progress dots coming in, one after the other, as the game starts.
  late final _dotsIn = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: _dotInMs + (PlacementEstimate.length - 1) * _dotsStepMs,
    ),
  );

  /// The level reveal: the arc's line drawing itself, how many of its
  /// segments are lit, and whether he has said the level; the last level a
  /// tick was felt for; and the ring of light leaving it.
  late final _arcIn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _drawMs),
  );
  late final _gauge = AnimationController.unbounded(vsync: this);
  late final _arcDrawn = _arcIn.drive(CurveTween(curve: AppMotion.curve));
  bool _landed = false;
  int _ticked = -1;
  late final _levelRing = AnimationController(
    vsync: this,
    duration: AppMotion.ring,
  );

  /// His light following his voice, as on the tutor page.
  late final VoiceGlowFollower _glow;

  /// The float of the cards: seconds since the page began.
  final _float = ValueNotifier<double>(0);
  late final Ticker _floatTicker = createTicker(
    (elapsed) => _float.value = elapsed.inMicroseconds / 1e6,
  );

  /// 1: a finger is down, and they're still.
  late final _calm = AnimationController(
    vsync: this,
    duration: _calmIn,
    reverseDuration: _calmOut,
  );

  TutorMood get _mood => _carried ?? _base;

  // ---- Life ---------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _hidden, onShow: _shown);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_begun) {
      _begun = true;
      _start();
    } else if (context.reduceMotion) {
      if (_words != null) _reveal.value = 1;
      if (_chipsIn.value > 0) _chipsIn.value = 1;
      // Not before they come in: [_deal] would think them dealt.
      if (_round case final round? when round.shown) round.dealt.value = 1;
      _stopLookingDown();
      _look.release();
    }
  }

  void _start() {
    _glow = VoiceGlowFollower(
      vsync: this,
      lipSync: _nico.lipSync,
      into: _nico.voiceGlow,
    );
    _gauge.addListener(_tick);
    final carried = _nico.handedOverMood;
    _nico.handedOverMood = null;
    _look.natural = true;
    _look.autoGlances = false;
    if (carried != null) {
      _carried = carried;
    } else {
      _look.reset();
      _nico.lipSync.stop();
    }
    _player.prefetch([
      PlacementLines.offer,
      PlacementLines.intro,
      PlacementLines.decline,
    ]);
    if (!context.reduceMotion) unawaited(_floatTicker.start());
    _player.at(_breathMs, _offer);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _gestureWait?.cancel();
    _lookDownTimer?.cancel();
    _lookingDown?.cancel();
    _player.dispose();
    unawaited(_gestures.close());
    _floatTicker.dispose();
    _float.dispose();
    _wordDown.dispose();
    _round?.dealt.dispose();
    if (widget.presence == null) {
      _nico.dispose();
    } else {
      _nico.lipSync.stop();
    }
    _reveal.dispose();
    _clear.dispose();
    _chipsIn.dispose();
    _ring.dispose();
    _arcIn.dispose();
    _levelRing.dispose();
    _calm.dispose();
    _dotsIn.dispose();
    _gauge.dispose();
    _glow.dispose();
    super.dispose();
  }

  void _hidden() {
    _player.stopVoice();
    _round?.clock.stop();
    _stopLookingDown();
  }

  void _shown() {
    final round = _round;
    if (round != null && round.open && !round.answered) {
      round.clock.start();
      _scheduleLookDown();
    }
  }

  // ---- His words ----------------------------------------------------------

  /// [line]'s words come into the band (with [controls]), and he says it
  /// [_speakAtMs] later.
  void _show(
    OnboardingLine line, {
    _BandControls controls = _BandControls.none,
    List<LineMoment> moments = const [],
  }) {
    _player.next();
    _player.spoken.start(line);
    setState(() {
      _words = line;
      _controls = controls;
    });
    _clear.value = 0;
    _chipsIn.value = 0;
    if (context.reduceMotion) {
      _reveal.value = 1;
    } else {
      _reveal.forward(from: 0);
    }
    _speak(line, moments: moments);
  }

  /// He says [line] (its words already showing), with [moments].
  void _speak(
    OnboardingLine line, {
    List<LineMoment> moments = const [],
    bool now = false,
  }) {
    Future<void> go() async {
      final run = _player.run;
      final loaded = await _player.ready(line);
      if (!mounted || run != _player.run || _movedOn) return;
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

  /// The band's words leave, then [then].
  void _clearWords(VoidCallback then) {
    final run = _player.run;
    _clear.animateTo(1, duration: context.motion(_clearTime)).orCancel.then((
      _,
    ) {
      if (mounted && run == _player.run && !_movedOn) then();
    }, onError: (Object _) {});
  }

  // ---- The offer ----------------------------------------------------------

  void _offer() {
    if (!mounted || _movedOn) return;
    _phase = _Phase.offer;
    final line = PlacementLines.offer;
    _show(
      line,
      controls: _BandControls.offer,
      moments: [
        _sure(line.chipsAt! - _chipsLeadMs, _chipsUp),
        _sure(line.end, _waitForChips),
      ],
    );
  }

  void _chipsUp() {
    if (_chipsIn.isAnimating || _chipsIn.value > 0) return;
    if (context.reduceMotion) {
      _chipsIn.value = 1;
    } else {
      _chipsIn.forward(from: 0);
    }
  }

  bool _waiting = false;
  void _waitForChips() {
    if (_waiting) return;
    _waiting = true;
    _player.lineAt(_askHoldMs, () {
      _setFace(() => _base = TutorMood.encouraging);
    });
  }

  /// "Klar, gerne!"
  void _yes() {
    if (_phase != _Phase.offer) return;
    _phase = _Phase.intro;
    setState(() {
      _taken = true;
      _gameOn = true;
    });
    if (context.reduceMotion) {
      _dotsIn.value = 1;
    } else {
      unawaited(_dotsIn.forward(from: 0));
    }
    _tapped(TutorGesture.nod);
    _clearWords(() {
      final line = PlacementLines.intro;
      _show(line, moments: [_sure(line.end, _introSaid)]);
    });
    _player.queue(_needed());
  }

  bool _introDone = false;
  void _introSaid() {
    if (_phase != _Phase.intro || _introDone) return;
    _introDone = true;
    _player.lineAt(_betweenMs + 200, () {
      _clearWords(() {
        setState(() {
          _words = null;
          _controls = _BandControls.none;
        });
        _player.release(PlacementLines.offer);
        _player.release(PlacementLines.intro);
        _player.release(PlacementLines.decline);
        _nextItem();
      });
    });
  }

  /// "Lieber nicht", or Android's back on the offer.
  void _no() {
    if (_phase != _Phase.offer) return;
    _phase = _Phase.leaving;
    setState(() => _taken = false);
    _tapped(TutorGesture.nod);
    _record = PlacementRecord(
      status: PlacementStatus.declined,
      self: _check.self,
    );
    _clearWords(() {
      final line = PlacementLines.decline;
      _show(line, moments: [_sure(line.end, _lastSaid)]);
    });
  }

  /// A button was tapped: he stops speaking, nods, glances at it and looks
  /// back at the learner.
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

  // ---- The cards ----------------------------------------------------------

  /// What the next steps may need loaded: the next card's question and the
  /// reactions it may get, the moments that may come, the next cards' (one
  /// per possible answer) questions; everything else is let go.
  List<OnboardingLine> _needed() {
    final want = <OnboardingLine>{};
    final round = _round;
    PlacementItem? now = round == null || round.answered
        ? (_check.done ? null : _check.next())
        : round.item;
    if (round != null && !round.answered) {
      want.addAll([
        round.prompt,
        round.reactions.right,
        round.reactions.wrong,
        round.reactions.unsure,
      ]);
      for (final outcome in PlacementOutcome.values) {
        final next = _check.peek(round.item, outcome);
        if (next != null) {
          want.add(_promptFor(next));
        }
      }
      want.addAll([PlacementLines.mKniffliger, PlacementLines.mLetzte]);
      want.add(PlacementLines.mFertig);
    } else if (now != null) {
      want.add(_promptFor(now));
      want.addAll([PlacementLines.mKniffliger, PlacementLines.mLetzte]);
    }
    if (_check.answered >= PlacementEstimate.earliestEnd - 1) {
      want.add(PlacementLines.mFertig);
    }
    return want.toList();
  }

  OnboardingLine _promptFor(PlacementItem item) =>
      PlacementLines.promptFor(item, nth: _promptCount[item.kind] ?? 0);

  /// Lets go of every clip but [keep] and what's in play.
  void _keepOnly(Iterable<OnboardingLine> keep) {
    final wanted = keep.toSet();
    for (final line in PlacementLines.all) {
      if (!wanted.contains(line)) _player.release(line);
    }
  }

  /// The next of [lines] in [pool]'s turn (it passes once it's said).
  OnboardingLine _turn(String pool, List<OnboardingLine> lines) =>
      lines[((_turns[pool] ?? 0) + _seed) % lines.length];

  /// The next card, after what he says between cards, or the finale.
  void _nextItem() {
    // (Stopped while the last card was still fading: no more cards.)
    if (!mounted || _movedOn || _phase == _Phase.leaving) return;
    if (_check.done) {
      _finale();
      return;
    }
    final item = _check.next()!;
    OnboardingLine? before;
    if (_check.nextIsLast) {
      before = PlacementLines.mLetzte;
    } else if (item.band.index >= PlacementBand.a2.index &&
        _bands.isNotEmpty &&
        !_bands.contains(item.band) &&
        item.band.index > _bands.map((b) => b.index).reduce(math.max) &&
        _harder < 2) {
      _harder++;
      before = PlacementLines.mKniffliger;
    }
    _bands.add(item.band);
    if (before == null) {
      _startRound(item);
      return;
    }
    // In his bubble as he says it, like his questions (the page under him
    // used to be empty meanwhile); it leaves, and the card comes.
    final line = before;
    _player.next();
    _player.spoken.start(line);
    setState(() {
      _words = line;
      _controls = _BandControls.none;
    });
    _clear.value = 0;
    if (context.reduceMotion) {
      _reveal.value = 1;
    } else {
      unawaited(_reveal.forward(from: 0));
    }
    var started = false;
    _speak(
      line,
      now: true,
      moments: [
        _sure(line.end, () {
          if (started) return;
          started = true;
          _clearWords(() {
            setState(() => _words = null);
            _startRound(item);
          });
        }),
      ],
    );
  }

  void _startRound(PlacementItem item) {
    if (!mounted || _movedOn) return;
    final stage = _stage;
    if (stage == null) {
      // Laid out once first: the next frame has it.
      SchedulerBinding.instance.addPostFrameCallback((_) => _startRound(item));
      return;
    }
    _phase = _Phase.round;
    _player.next();
    final text = context.text;
    final scaler = MediaQuery.textScalerOf(context);
    final width = stage.size.width;
    final number = _check.answered + 1;
    final draw = math.Random(_seed + number * 101);

    // The options, shuffled; a build's tiles never already in order.
    final order = [for (var i = 0; i < item.options.length; i++) i];
    do {
      order.shuffle(draw);
    } while (item.kind == PlacementKind.build &&
        order.indexed.every((e) => e.$1 == e.$2));
    final sizes = [
      for (final i in order)
        PlacementMetrics.card(
          item.options[i],
          item.kind,
          text: text,
          scaler: scaler,
          screenWidth: width,
        ),
    ];
    final unsure = PlacementMetrics.unsure(text: text, scaler: scaler);
    final nth = _promptCount[item.kind] ?? 0;
    final prompt = PlacementLines.promptFor(item, nth: nth);
    _promptCount[item.kind] = nth + 1;
    final flow = item.sentence == null
        ? null
        : SentenceFlow.of(item, text: text, scaler: scaler, screenWidth: width);
    final promptSize = switch (item.kind) {
      PlacementKind.gap || PlacementKind.build => flow!.reserve,
      _ => PlacementMetrics.bubble(
        prompt.text,
        text: text,
        scaler: scaler,
        screenWidth: width,
      ),
    };
    final layout = CardField.layout(
      stage: stage,
      kind: item.kind,
      prompt: promptSize,
      cards: sizes,
      unsure: unsure,
    );
    final cards = <_Card>[
      for (final (n, i) in order.indexed)
        _Card(
          index: n,
          option: item.options[i],
          correct: i == 0,
          order: item.kind == PlacementKind.build ? i : null,
          slot: layout.cards[n],
          size: layout.cards[n].rect.size,
        ),
      _Card(
        index: order.length,
        option: null,
        correct: false,
        slot: layout.unsure,
        size: layout.unsure.rect.size,
      ),
    ];
    final count = cards.length;
    final dealt = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _dealMs + _dealStepMs * (count - 1)),
    );
    final firstOfKind = _kinds.add(item.kind);
    final lookOver =
        firstOfKind && item.kind != PlacementKind.talk && !context.reduceMotion
        ? (draw.nextBool()
              ? [CardSide.left, CardSide.right]
              : [CardSide.right, CardSide.left])
        : null;
    final round = _Round(
      lookOver: lookOver,
      item: item,
      number: number,
      layout: layout,
      cards: cards,
      prompt: prompt,
      dealt: dealt,
      flow: flow,
      reactions: (
        right: _turn('right', PlacementLines.right),
        wrong: _turn('wrong', PlacementLines.wrong),
        unsure: _turn('unsure', PlacementLines.unsure),
      ),
    );
    setState(() {
      _round = round;
      _dots[number - 1] = _DotState.current;
    });
    _keepOnly([..._needed(), PlacementLines.mFertig]);
    _player.queue(_needed());
    _player.spoken.start(prompt);

    // He starts asking at once; the words (or the sentence) and the cards
    // come in on his first words, so the learner hears him first and then
    // looks (the user's ask, 2026-12-10: he used to look the first cards of
    // a kind over for 2.4 s before asking, while they already took taps).
    // A talk card's replies rise on his last word instead.
    _speak(
      prompt,
      now: true,
      moments: [
        _sure(_showAt(prompt), () => _showRound(round)),
        if (item.kind == PlacementKind.talk) ...[
          if (prompt.askAt case final at?)
            _sure(at, () => _setFace(() => _base = TutorMood.asking)),
          _sure(prompt.chipsAt! - _chipsLeadMs, () => _deal(round)),
        ],
        _sure(prompt.end, () => _asked(round)),
      ],
    );
  }

  /// Where in [line] its words come in: [_voiceLeadMs] after his first
  /// sound.
  static int _showAt(OnboardingLine line) =>
      (line.mouth.keys.isEmpty ? 0 : line.mouth.keys.first.$1) + _voiceLeadMs;

  /// [round]'s words and (but for a talk card's replies) cards come in.
  void _showRound(_Round round) {
    if (!identical(round, _round) || round.answered || round.shown) return;
    setState(() => round.shown = true);
    if (round.item.kind != PlacementKind.talk) _deal(round);
  }

  /// The cards come in, one after another.
  void _deal(_Round round) {
    if (!identical(round, _round) || round.dealt.isAnimating) return;
    if (round.dealt.value > 0) return;
    // Never without their question.
    if (!round.shown) setState(() => round.shown = true);
    if (context.reduceMotion) {
      round.dealt.value = 1;
    } else {
      unawaited(round.dealt.forward(from: 0));
    }
    // The cards take taps once the first is most of the way in.
    final ready = context.reduceMotion ? 0 : (_dealMs * _readyShare).round();
    _player.at(ready, () {
      if (!identical(round, _round) || round.answered) return;
      setState(() => round.open = true);
      round.clock.start();
    });
  }

  /// He has asked: he waits, encouraging, looking down at the cards now and
  /// then; after the first question of a kind, he looks them over first.
  void _asked(_Round round) {
    if (!identical(round, _round) || round.answered || round.asked) return;
    round.asked = true;
    _deal(round); // if his voice stalled before the replies came
    if (round.lookOver case final sides?) {
      _lookOver(round, sides);
      return;
    }
    _player.lineAt(_askHoldMs, () {
      if (!identical(round, _round) || round.answered) return;
      _setFace(
        () => _base = round.item.kind == PlacementKind.talk
            ? TutorMood.encouraging
            : TutorMood.attentive,
      );
      _look.interestIn(_clusterKey, faceKey: _faceKey);
      _lookDown();
    });
  }

  /// A beat after his question, he presents the cards, looks over each half
  /// ([sides], in turn), and back at the learner; then he waits, looking
  /// down at them now and then. A tap cuts it short ([_answer] hushes it).
  void _lookOver(_Round round, List<CardSide> sides) {
    _player.lineAt(_lookOverBeatMs, () {
      if (!identical(round, _round) || round.answered) return;
      _setFace(() => _base = TutorMood.attentive);
      _presentCards(round);
    });
    final sweepAt =
        _lookOverBeatMs +
        TutorLook.presentNudge.inMilliseconds +
        _presentDwell.inMilliseconds +
        TutorLook.presentEyesBack.inMilliseconds;
    for (final (i, side) in sides.indexed) {
      _player.lineAt(sweepAt + i * _sweepMs, () => _sweep(round, side));
    }
    _player.lineAt(sweepAt + sides.length * _sweepMs, () {
      if (!identical(round, _round) || round.answered) return;
      _eyesOnLearner();
      _look.interestIn(_clusterKey, faceKey: _faceKey);
      _scheduleLookDown();
    });
  }

  void _presentCards(_Round round) {
    if (!identical(round, _round) || round.answered || _pointerDown) return;
    final point = _gaze(round.layout.cluster.center);
    if (point == null) return;
    _look.present(
      point,
      dwell: _presentDwell,
      browLift: false,
      headShare: _presentHead,
    );
  }

  /// His eyes over one half of the cards; they lift a little as he does.
  void _sweep(_Round round, CardSide side) {
    if (!identical(round, _round) || round.answered || _pointerDown) return;
    final centre = round.layout.centreOf(side);
    if (centre == null) return;
    final point = _gaze(centre);
    if (point == null) return;
    _look.glanceAt(point, duration: const Duration(milliseconds: _sweepMs));
    setState(() {
      for (final card in round.cards) {
        card.lifted = card.slot.sideIn(round.layout.width) == side;
      }
    });
    _player.at(_sweepMs, () {
      if (!mounted) return;
      setState(() {
        for (final card in round.cards) {
          card.lifted = false;
        }
      });
    });
  }

  // ---- Answers ------------------------------------------------------------

  void _tap(_Card card) {
    final round = _round;
    if (round == null || !round.open || round.answered || card.gone) return;
    if (round.item.kind == PlacementKind.build && !card.unsure) {
      _place(round, card);
      return;
    }
    _answer(round, card);
  }

  /// A build tile: into the next slot, or back out of its slot.
  void _place(_Round round, _Card card) {
    final slots = round.fill.length;
    setState(() {
      if (card.placed != null) {
        // Back to where it was; the tiles after it move up, and the
        // sentence closes over its place.
        final left = round.built..remove(card);
        card
          ..placed = null
          ..to = null
          ..move = context.motion(_away)
          ..look = CardLook.idle;
        for (var i = 0; i < slots; i++) {
          round.fill[i] = i < left.length ? left[i] : null;
          round.empty[i] = i >= left.length;
          if (i < left.length) left[i].placed = i;
        }
        _reflow(round, context.motion(_away));
        return;
      }
      final at = round.built.length;
      if (at >= slots) return;
      card
        ..placed = at
        ..look = CardLook.chosen;
      round.fill[at] = card;
      round.empty[at] = false;
      _reflow(round, context.motion(_toStage));
    });
    if (round.built.length == slots) {
      _player.at(context.reduceMotion ? 0 : 350, () {
        // Still full (a tile may have been sent back since)?
        final built = round.built;
        if (built.length != slots || round.answered) return;
        final right = [for (final (i, tile) in built.indexed) tile.order == i]
            .every((ok) => ok);
        _answer(round, right ? round.correct : built.first, built: right);
      });
    }
  }

  /// The sentence's fillings as [SentenceFlow] takes them: each seated
  /// card's width, unscaled.
  List<double?> _fills(_Round round) => [
    for (final card in round.fill)
      card == null ? null : card.size.width / round.layout.scale,
  ];

  /// The sentence's paper on the field, as it is (or is on its way to be)
  /// with what sits in its slots now.
  Rect _sentenceRect(_Round round) {
    final scale = round.layout.scale;
    final paper = round.flow!.layout(_fills(round)).size * scale;
    final prompt = round.layout.prompt;
    return Rect.fromLTWH(
      prompt.center.dx - paper.width / 2,
      prompt.top,
      paper.width,
      paper.height,
    );
  }

  /// Where [slot] of the sentence is (or is on its way to be), for a card
  /// of [size], on the field.
  Rect _slotRect(_Round round, int slot, Size size) {
    final scale = round.layout.scale;
    final laid = round.flow!.layout(_fills(round));
    final centre =
        _sentenceRect(round).topLeft + laid.slots[slot].center * scale;
    return Rect.fromCenter(
      center: centre,
      width: size.width,
      height: size.height,
    );
  }

  /// The sentence follows what sits in its slots now, over [move], and
  /// every seated card goes to where its slot will be.
  void _reflow(_Round round, Duration move) {
    round.flowMove = move;
    for (final (i, card) in round.fill.indexed) {
      if (card == null) continue;
      card
        ..to = _slotRect(round, i, card.size)
        ..move = move;
    }
  }

  /// Where the answer to his question is on the page: the sentence (gap,
  /// build) or the right card.
  Rect _answerRect(_Round round) => switch (round.item.kind) {
    PlacementKind.gap || PlacementKind.build => _sentenceRect(round),
    _ => round.correct.to ?? round.correct.slot.rect,
  };

  void _answer(_Round round, _Card card, {bool? built}) {
    if (round.answered) return;
    round.answered = true;
    round.clock.stop();
    final outcome = card.unsure
        ? PlacementOutcome.unsure
        : (built ?? card.correct)
        ? PlacementOutcome.right
        : PlacementOutcome.wrong;
    round.outcome = outcome;
    round.chosen = card;
    _check.answer(round.item, outcome, ms: round.clock.elapsedMilliseconds);
    _unsureRun = outcome == PlacementOutcome.unsure ? _unsureRun + 1 : 0;
    _player.hush();
    _player.stopVoice();
    _stopLookingDown();
    _look.interestIn(null);
    _setFace(() {
      _carried = null;
      _base = TutorMood.encouraging;
    });
    _look.tapped();
    _player.lineAt(_eyesUpMs, _eyesOnLearner);

    setState(() {
      // The cards not picked fade back where they are, all alike: which one
      // is right, he says ([_reactTo]).
      for (final other in round.cards) {
        if (identical(other, card) || other.placed != null) continue;
        other.look = CardLook.dimmed;
      }
      card.look = CardLook.chosen;
      if (!card.unsure && round.item.kind == PlacementKind.gap) {
        // Into the gap, which opens to its width.
        round.fill[0] = card;
        round.empty[0] = false;
        _reflow(round, context.motion(_toStage));
      }
    });
    _keepOnly([
      ..._needed(),
      round.reactions.right,
      round.reactions.wrong,
      round.reactions.unsure,
    ]);
    _player.lineAt(_takeInMs, () => _reactTo(round));
  }

  void _reactTo(_Round round) {
    final outcome = round.outcome!;
    final card = round.chosen!;
    final kind = round.item.kind;
    final line = switch (outcome) {
      PlacementOutcome.right => round.reactions.right,
      PlacementOutcome.wrong => round.reactions.wrong,
      PlacementOutcome.unsure => round.reactions.unsure,
    };
    final pool = outcome.name;
    _turns[pool] = (_turns[pool] ?? 0) + 1;
    final reduce = context.reduceMotion;
    bool live() => mounted && identical(round, _round) && !round.closing;
    setState(() {
      switch (outcome) {
        case PlacementOutcome.right:
          if (kind == PlacementKind.build) {
            // Green from the first tile to the last.
            for (final (i, tile) in round.built.indexed) {
              if (reduce || i == 0) {
                tile.look = CardLook.right;
              } else {
                _player.at(i * _rippleMs, () {
                  if (live()) setState(() => tile.look = CardLook.right);
                });
              }
            }
          } else {
            card.look = CardLook.right;
            // To his question. (A word is in its sentence already.)
            if (kind != PlacementKind.gap) {
              card
                ..move = context.motion(_toStage)
                ..to = round.layout.stageFor(card.size);
            }
          }
        case PlacementOutcome.wrong || PlacementOutcome.unsure:
          if (kind == PlacementKind.build) {
            // The tiles go into the right order.
            final tiles = round.options.toList()
              ..sort((a, b) => a.order!.compareTo(b.order!));
            for (final (i, tile) in tiles.indexed) {
              round.fill[i] = tile;
              round.empty[i] = false;
              tile
                ..look = CardLook.reveal
                ..placed = i;
            }
            _reflow(round, context.motion(_toStage));
          } else if (kind == PlacementKind.gap) {
            // The right word takes the gap, alone: a wrong one steps down
            // out of the sentence first, and stays under it, struck through.
            final correct = round.correct;
            round.fill[0] = correct;
            round.flowMove = context.motion(_toStage);
            correct.look = CardLook.reveal;
            void land() {
              round.empty[0] = false;
              _reflow(round, context.motion(_toStage));
            }

            if (card.unsure) {
              land();
            } else {
              final gap = _slotRect(round, 0, card.size);
              final shown = card.size.height * PlacementCard.struckScale;
              final side = CardField.side + card.size.width / 2;
              card
                ..look = CardLook.struck
                ..move = context.motion(_away)
                ..to = Rect.fromCenter(
                  center: Offset(
                    gap.center.dx.clamp(
                      side,
                      math.max(side, round.layout.width - side),
                    ),
                    _sentenceRect(round).bottom + _parkGap + shown / 2,
                  ),
                  width: card.size.width,
                  height: card.size.height,
                );
              if (reduce) {
                land();
              } else {
                round.empty[0] = true;
                _player.at(_swapMs, () {
                  if (live()) setState(land);
                });
              }
            }
          } else {
            // Both where they are: the wrong one back with the others, the
            // right one lit.
            if (!card.unsure) card.look = CardLook.dimmed;
            round.correct.look = CardLook.reveal;
          }
      }
      // The rest leave; what was picked and what was right stay.
      for (final other in round.cards) {
        final stays =
            !other.unsure &&
            (kind == PlacementKind.build ||
                other.correct ||
                identical(other, card));
        if (stays) continue;
        other
          ..opacity = 0
          ..gone = true;
      }
    });
    _player.next();
    if (outcome == PlacementOutcome.right) {
      HapticFeedback.lightImpact();
      if (!reduce) {
        _player.lineAt(_ringAtMs, () {
          if (live()) unawaited(_ring.forward(from: 0));
        });
      }
    } else if (!reduce) {
      // A glance at the right one, as it lights up.
      _player.lineAt(300, () {
        if (!live()) return;
        final point = _gaze(_answerRect(round).center);
        if (point != null) {
          _look.glanceAt(point, duration: const Duration(milliseconds: 500));
        }
      });
    }
    _speak(
      line,
      now: true,
      moments: [
        _sure(line.end, () {
          if (round.reacted) return;
          round.reacted = true;
          _player.lineAt(_holdMs, () => _closeRound(round));
        }),
      ],
    );
  }

  /// All of it fades, the progress pill slides on, and the next card comes.
  void _closeRound(_Round round) {
    if (!identical(round, _round) || _movedOn || round.closing) return;
    setState(() {
      _fade(round);
      _dots[round.number - 1] = _DotState.filled;
      if (!_check.done) _dots[round.number] = _DotState.current;
    });
    _player.at(context.motion(_away).inMilliseconds, () {
      if (!mounted) return;
      if (identical(_round, round)) _dropRound();
      _nextItem();
    });
  }

  /// [round]'s question and cards fade where they are (in a setState).
  void _fade(_Round round) {
    round.closing = true;
    for (final card in round.cards) {
      card
        ..opacity = 0
        ..gone = true;
    }
  }

  /// The round leaves the page; its controller goes once its cards have.
  void _dropRound() {
    final round = _round;
    if (round == null) return;
    setState(() => _round = null);
    SchedulerBinding.instance.addPostFrameCallback(
      (_) => round.dealt.dispose(),
    );
  }

  // ---- The finale ---------------------------------------------------------

  void _finale() {
    if (_phase == _Phase.finale || _movedOn) return;
    _phase = _Phase.finale;
    final estimate = _estimate = _check.estimate;
    _record = PlacementRecord.from(_check, status: PlacementStatus.done);
    final result = PlacementLines.results[estimate]!;
    final compare = PlacementLines.comparing(estimate, _check.self);
    _keepOnly([PlacementLines.mFertig, result, compare]);
    _player.queue([PlacementLines.mFertig, result, compare]);
    setState(() {
      // The dots of cards not given fade.
      for (var i = 0; i < _dots.length; i++) {
        if (_dots[i] != _DotState.filled) _dots[i] = _DotState.gone;
      }
    });
    final line = PlacementLines.mFertig;
    _lastLines = [line, result, compare];
    _show(
      line,
      controls: _BandControls.result,
      moments: [
        _sure(SpokenProgress.wordAt(line, 'Mal') ?? 0, _drawArc),
        _sure(line.end, () => _sayEstimate(result, compare)),
      ],
    );
  }

  /// "Mal sehen…": the dots have done their part, and the arc's line draws
  /// itself (once: his voice and its stall timer may both ask).
  void _drawArc() {
    if (_arcIn.value > 0 || _arcIn.isAnimating) return;
    setState(() {
      for (var i = 0; i < _dots.length; i++) {
        _dots[i] = _DotState.gone;
      }
    });
    if (context.reduceMotion) {
      _arcIn.value = 1;
    } else {
      unawaited(_arcIn.forward());
    }
  }

  /// A moment later his estimate, then how it compares with the level they
  /// gave; the arc stays.
  bool _estimating = false;
  void _sayEstimate(OnboardingLine result, OnboardingLine compare) {
    if (_estimating) return;
    _estimating = true;
    _drawArc(); // if his voice stalled before it
    _player.at(_betweenMs, () {
      if (!mounted || _movedOn) return;
      // The arc climbs as he starts his estimate, and lands on the level as
      // he says it.
      final levelAt = SpokenProgress.wordAt(result, _estimate!.code);
      final landAt = levelAt == null
          ? null
          : math.max(0, levelAt - SpokenProgress.leadMs);
      _climb(landAt == null ? _landA0Ms : _swapOutMs + _speakAtMs + landAt);
      if (landAt == null) _player.at(_landA0Ms, _land);
      var compared = false;
      _swap(
        result,
        moments: [
          if (landAt != null) _sure(landAt, _land),
          _sure(result.end, () {
            if (compared) return;
            compared = true;
            _player.lineAt(_betweenMs, () {
              _swap(
                compare,
                moments: [_sure(compare.end - _chipsLeadMs, _chipsUp)],
              );
            });
          }),
        ],
      );
    });
  }

  /// The arc climbs to just under his estimate, to end
  /// [_climbEndsBeforeMs] before he's expected to say it, [landIn] ms from
  /// now.
  void _climb(int landIn) {
    final place = LevelArc.placeOf(_estimate!);
    if (context.reduceMotion) return;
    if (place == 0) return;
    final ms = (landIn - _climbEndsBeforeMs).clamp(400, 3000);
    unawaited(
      _gauge.animateTo(
        place.toDouble(),
        duration: Duration(milliseconds: ms),
        curve: Curves.easeInOutSine,
      ),
    );
  }

  /// He says the level: the arc lands on it, the code takes the accent, a
  /// ring of light leaves it, and it's felt (once: his voice and its stall
  /// timer may both ask).
  void _land() {
    if (_landed || !mounted || _estimate == null) return;
    final top = LevelArc.placeOf(_estimate!) + 1.0;
    setState(() => _landed = true);
    if (context.reduceMotion) {
      _gauge.value = top;
    } else {
      unawaited(
        _gauge.animateTo(
          top,
          duration: const Duration(milliseconds: _landMs),
          curve: AppMotion.curveEnter,
        ),
      );
      unawaited(_levelRing.forward(from: 0));
      HapticFeedback.mediumImpact();
    }
  }

  /// A light tick for each level the arc climbs past.
  void _tick() {
    final at = (_gauge.value - 0.5).floor();
    if (at <= _ticked) return;
    _ticked = at;
    if (!_landed && at >= 0) HapticFeedback.selectionClick();
  }

  /// Only his bubble changes: out quickly, in with [line], which he says.
  void _swap(OnboardingLine line, {List<LineMoment> moments = const []}) {
    _player.next();
    final run = _player.run;
    void show() {
      if (!mounted || run != _player.run || _movedOn) return;
      _player.spoken.start(line);
      setState(() => _words = line);
      if (context.reduceMotion) {
        _reveal.value = 1;
      } else {
        unawaited(_reveal.forward(from: 0));
      }
      _speak(line, moments: moments);
    }

    if (context.reduceMotion) {
      show();
      return;
    }
    _reveal
        .animateBack(0, duration: const Duration(milliseconds: _swapOutMs))
        .orCancel
        .then((_) => show(), onError: (Object _) {});
  }

  /// "Los geht's!": a nod, and on.
  void _go() {
    if (_phase != _Phase.finale || _movedOn) return;
    _tapped(TutorGesture.nod);
    _player.lineAt(
      _settleAfterMs,
      () => _setFace(() => _base = TutorMood.attentive),
    );
    _player.at(_afterLastMs, () => _moveOn(_record!));
  }

  // ---- Stopping, leaving --------------------------------------------------

  /// "Beenden", or Android's back during the cards.
  void _stop() {
    if (_movedOn ||
        _phase == _Phase.leaving ||
        _phase == _Phase.offer ||
        _phase == _Phase.opening) {
      return;
    }
    if (_phase == _Phase.finale) {
      _go();
      return;
    }
    _phase = _Phase.leaving;
    _record = PlacementRecord.from(_check, status: PlacementStatus.stopped);
    _tapped(TutorGesture.nod);
    final round = _round;
    setState(() {
      for (var i = 0; i < _dots.length; i++) {
        if (_dots[i] != _DotState.filled) _dots[i] = _DotState.gone;
      }
      round?.answered = true;
      if (round != null) _fade(round);
    });
    _player.queue([PlacementLines.decline]);
    // Once what's on the page has gone.
    void say() => _show(
      PlacementLines.decline,
      moments: [_sure(PlacementLines.decline.end, _lastSaid)],
    );
    if (round != null) {
      _player.at(context.motion(_away).inMilliseconds, () {
        _dropRound();
        say();
      });
    } else if (_words != null) {
      _clearWords(say);
    } else {
      say();
    }
  }

  bool _lastDone = false;
  void _lastSaid() {
    if (_lastDone) return;
    _lastDone = true;
    _player.lineAt(
      _settleAfterMs,
      () => _setFace(() => _base = TutorMood.attentive),
    );
    _player.lineAt(_afterLastMs, () => _moveOn(_record!));
  }

  void _back() {
    switch (_phase) {
      case _Phase.opening || _Phase.offer:
        if (_phase == _Phase.offer) {
          _no();
        } else {
          _record = PlacementRecord(
            status: PlacementStatus.declined,
            self: _check.self,
          );
          _moveOn(_record!);
        }
      case _Phase.intro || _Phase.round:
        _stop();
      case _Phase.finale:
        if (_chipsIn.value > 0) _go();
      case _Phase.leaving:
        break;
    }
  }

  void _moveOn(PlacementRecord record) {
    if (_movedOn) return;
    _movedOn = true;
    _player.next();
    _player.stopVoice();
    _stopLookingDown();
    _dropRound();
    setState(() {
      for (var i = 0; i < _dots.length; i++) {
        _dots[i] = _DotState.gone;
      }
    });
    unawaited(
      Future.wait<void>([
        _clear
            .animateTo(1, duration: context.motion(_clearTime))
            .orCancel
            .catchError((Object _) {}),
        // No clip may still be loading as the next page comes: on iOS a
        // late load sets the sound for the whole app.
        _player.settled,
      ]).whenComplete(() => _handOver(record)),
    );
  }

  void _handOver(PlacementRecord record) {
    if (!mounted) return;
    _nico.lipSync.stop();
    _look
      ..interestIn(null)
      ..release();
    _nico.handedOverMood = _mood;
    widget.onDone(record);
  }

  // ---- His face and eyes ----------------------------------------------------

  void _setFace(VoidCallback change) {
    if (mounted) setState(change);
  }

  void _perform(TutorGesture gesture) {
    if (context.reduceMotion) return;
    if (GestureTurns.moves(gesture)) {
      _gestureWait?.cancel();
      _gestureWait = Timer(GestureTurns.reactionGap, () {});
    }
    _gestures.add(gesture);
  }

  void _react(TutorGesture gesture) {
    if (_gestureWait?.isActive == true) return;
    _perform(gesture);
  }

  void _eyesOnLearner() {
    if (context.reduceMotion) return;
    _look.lookAt(Offset.zero, duration: _eyeContact);
  }

  /// A point of the field as a look point.
  Offset? _gaze(Offset local) {
    final field = _fieldKey.currentContext?.findRenderObject() as RenderBox?;
    final face = _faceKey.currentContext?.findRenderObject() as RenderBox?;
    if (field == null || face == null || !field.hasSize || !face.hasSize) {
      return null;
    }
    final faceRect = face.localToGlobal(Offset.zero) & face.size;
    return TutorLook.screenPoint(
      field.localToGlobal(local),
      faceRect,
      MediaQuery.sizeOf(context),
    );
  }

  void _lookDown() {
    _lookDownTimer?.cancel();
    final round = _round;
    if (!mounted ||
        context.reduceMotion ||
        round == null ||
        round.answered ||
        _movedOn) {
      return;
    }
    if (_look.activeSource != TutorLookSource.touch &&
        _mood != TutorMood.asking) {
      final point = _gaze(round.layout.cluster.center);
      if (point != null) {
        _look.present(
          point,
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
    }
    _scheduleLookDown();
  }

  void _scheduleLookDown() {
    _lookDownTimer?.cancel();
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

  /// A finger is down, or gone: the cards ease to rest, or back afloat.
  void _held(bool down) {
    _pointerDown = down;
    if (down) {
      _calm.forward();
    } else {
      _calm.reverse();
    }
  }

  void _pointAt(Offset position) {
    if (context.reduceMotion) return;
    if (_lookingDown?.isActive == true) {
      _lookingDown?.cancel();
      _look.release();
    }
    final box = _faceKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final face = box.localToGlobal(Offset.zero) & box.size;
    _look.pointAt(position, face, MediaQuery.sizeOf(context));
  }

  // ---- The page -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final words = _words;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) {
          _held(true);
          _pointAt(e.position);
        },
        onPointerMove: (e) => _pointAt(e.position),
        onPointerUp: (_) => _held(false),
        onPointerCancel: (_) => _held(false),
        child: TutorStage(
          faceKey: _faceKey,
          bandRises: true,
          top: _topBar(context),
          nico: AmbientGlow(
            drift: _nico.glowDrift,
            level: _nico.voiceGlow,
            child: TutorCharacter(
              key: _nico.face,
              talking: false,
              mood: _mood,
              gestures: _gestures.stream,
              look: _look,
              lipSync: _nico.lipSync,
              onTapReact: !_movedOn && _phase != _Phase.finale,
              calm: true,
              handingOver: _movedOn,
            ),
          ),
          band: words == null
              ? const SizedBox.shrink()
              : IgnorePointer(
                  ignoring: _movedOn,
                  child: Rise(
                    progress: _wordsStay,
                    rise: -6,
                    child: _Band(
                      key: ValueKey(_controls),
                      text: words.text,
                      said: _player.spoken.of(words),
                      hint: words.hintFor(widget.level),
                      shown: _bubbleShown,
                      room: _bubbleRoom(context),
                      controls: _bandControls(context),
                    ),
                  ),
                ),
          overlay: (context, geometry) {
            _stage = geometry;
            return _field(context, geometry);
          },
        ),
      ),
    );
  }

  Widget? _topBar(BuildContext context) {
    final playing =
        !_movedOn && (_phase == _Phase.round || _phase == _Phase.intro);
    return Align(
      alignment: Alignment.topRight,
      child: AnimatedOpacity(
        opacity: playing ? 1 : 0,
        duration: context.motion(AppMotion.standard),
        child: IgnorePointer(
          ignoring: !playing,
          // Only the ×, as the tutor page's icons; screen readers hear
          // "Beenden".
          child: Semantics(
            button: true,
            attributedLabel: german('Beenden'),
            onTap: _stop,
            excludeSemantics: true,
            child: IconButton(
              onPressed: _stop,
              color: context.colors.onSurfaceVariant,
              icon: const Icon(Icons.close_rounded),
            ),
          ),
        ),
      ),
    );
  }

  /// The height kept for his bubble ([_lastLines]); null: as tall as it is.
  double? _bubbleRoom(BuildContext context) => _lastLines.isEmpty
      ? null
      : _lastLines
            .map(
              (line) => PlacementMetrics.bubble(
                line.text,
                hint: line.hintFor(widget.level),
                text: context.text,
                scaler: MediaQuery.textScalerOf(context),
                screenWidth:
                    _stage?.size.width ?? MediaQuery.sizeOf(context).width,
              ).height,
            )
            .reduce(math.max);

  Widget? _bandControls(BuildContext context) => switch (_controls) {
    _BandControls.none => null,
    _BandControls.offer => _Chips(
      progress: _chipsIn,
      ready: _readyShare,
      chips: [
        ('Klar, gerne!', _taken == true, _yes),
        ('Lieber nicht', _taken == false, _no),
      ],
    ),
    _BandControls.result => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LevelArc(
          level: _estimate!,
          drawn: _arcDrawn,
          reached: _gauge,
          landed: _landed,
          ring: _levelRing,
        ),
        const SizedBox(height: Space.md),
        // The way on: the app's own button, not one more answer chip.
        SizedBox(
          height: ContinueButton.height,
          child: _ChipIn(
            progress: _chipsIn.drive(_chipCurve(0, of: _chipsIn.duration!)),
            ready: _readyShare,
            child: ContinueButton(text: "Los geht's!", onPressed: _go),
          ),
        ),
      ],
    ),
  };

  /// The cards, his question or sentence and the progress dots, over the
  /// stage.
  Widget _field(BuildContext context, StageGeometry geometry) {
    final round = _round;
    final reduce = context.reduceMotion;
    return Stack(
      key: _fieldKey,
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: ProgressDots.centreY - ProgressDot.size / 2,
          left: 0,
          right: 0,
          child: IgnorePointer(child: Center(child: _progress(context))),
        ),
        // His looks at the cards measure this.
        if (round != null)
          Positioned.fromRect(
            rect: round.layout.cluster,
            child: IgnorePointer(child: SizedBox(key: _clusterKey)),
          ),
        // On his first words ([_showRound]): the cards go on a sentence, but
        // pass behind his bubble, never over his words.
        if (round != null && round.shown) ...[
          if (round.flow != null) _prompt(context, round),
          // A card out of the running (struck, dimmed) lies under the
          // others, never over them.
          for (final card in round.cards)
            if (_under(card)) _cardView(context, round, card, reduce),
          for (final card in round.cards)
            if (!_under(card)) _cardView(context, round, card, reduce),
          if (round.flow == null) _prompt(context, round),
        ],
      ],
    );
  }

  /// His question in its place; it takes no taps.
  Widget _prompt(BuildContext context, _Round round) => Positioned.fromRect(
    key: const ValueKey('prompt'),
    rect: round.layout.prompt,
    child: IgnorePointer(child: _promptView(context, round)),
  );

  /// Whether the ring of light leaves [round]'s [card] (or, null, its built
  /// sentence): the learner's own right answer.
  bool _shines(_Round round, [_Card? card]) =>
      round.outcome == PlacementOutcome.right &&
      (round.item.kind == PlacementKind.build
          ? card == null
          : identical(card, round.chosen));

  static bool _under(_Card card) =>
      card.look == CardLook.struck || card.look == CardLook.dimmed;

  Widget _promptView(BuildContext context, _Round round) {
    final item = round.item;
    final Widget child = switch (item.kind) {
      PlacementKind.gap || PlacementKind.build => SentenceCard(
        item: item,
        flow: round.flow!,
        fills: _fills(round),
        empty: List.of(round.empty),
        move: round.flowMove,
        scale: round.layout.scale,
        breath: context.reduceMotion || round.answered ? null : _float,
        expecting: _wordDown,
        ring: _shines(round) ? _ring : null,
      ),
      _ => Align(
        alignment: Alignment.topCenter,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topCenter,
          child: SpeechBubble(
            child: Semantics(
              container: true,
              liveRegion: true,
              attributedLabel: german(round.prompt.text),
              excludeSemantics: true,
              child: SpokenText(
                round.prompt.text,
                said: _player.spoken.of(round.prompt),
                textAlign: TextAlign.center,
                textWidthBasis: TextWidthBasis.longestLine,
                style: PlacementMetrics.bubbleStyle(context.text)
                    .copyWith(color: context.colors.onSurface),
              ),
            ),
          ),
        ),
      ),
    };
    // In with a short rise, every round alike; out with the cards.
    return TweenAnimationBuilder<double>(
      key: ValueKey('prompt-${round.number}'),
      tween: Tween(begin: 0, end: 1),
      duration: context.motion(AppMotion.enter),
      curve: AppMotion.settle,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, AppMotion.enterRise * (1 - t)),
          child: child,
        ),
      ),
      child: AnimatedOpacity(
        opacity: round.closing ? 0 : 1,
        duration: context.motion(_away),
        child: child,
      ),
    );
  }

  Widget _cardView(
    BuildContext context,
    _Round round,
    _Card card,
    bool reduce,
  ) {
    // Its own part of the cards' coming in.
    final total = _dealMs + _dealStepMs * (round.cards.length - 1);
    final start = card.index * _dealStepMs / total;
    final dealt = Interval(start, math.min(1, start + _dealMs / total));
    final tappable = round.open && !round.answered && !card.gone && !_movedOn;
    final seated = round.seated(card);
    // Still: in the sentence, once answered, and "Weiß nicht" (a way out,
    // not a card).
    final still = reduce || seated || round.answered || card.unsure;
    return AnimatedPositioned.fromRect(
      key: ValueKey('card-${round.number}-${card.index}'),
      rect: card.to ?? card.slot.rect,
      duration: card.move,
      curve: AppMotion.settle,
      child: IgnorePointer(
        ignoring: !tappable,
        child: AnimatedOpacity(
          opacity: card.opacity,
          duration: context.motion(round.closing ? _away : _aside),
          child: TweenAnimationBuilder<double>(
            // 1: afloat; 0: still.
            tween: Tween(end: still ? 0 : 1),
            duration: context.motion(AppMotion.enter),
            curve: AppMotion.settle,
            builder: (context, loose, child) => AnimatedBuilder(
              animation: Listenable.merge([round.dealt, _float, _calm]),
              builder: (context, child) {
                final t = dealt.transform(round.dealt.value);
                final left = 1 - AppMotion.settle.transform(t);
                final breath = math.sin(
                  2 * math.pi * (_float.value / _breathS - card.index * _lag),
                );
                final afloat =
                    loose * (1 - Curves.easeInOut.transform(_calm.value));
                final at =
                    (card.slot.from - card.slot.rect.center) * left +
                    Offset(0, _floatBy * breath * afloat);
                return Opacity(
                  opacity: (t / 0.4).clamp(0, 1),
                  child: Transform.translate(
                    offset: at,
                    child: Transform.scale(
                      scale: 1 - (1 - AppMotion.enterScale) * left,
                      child: child,
                    ),
                  ),
                );
              },
              child: child,
            ),
            child: AnimatedSlide(
              offset: Offset(0, card.lifted ? -2 / card.size.height : 0),
              duration: context.motion(AppMotion.standard),
              curve: AppMotion.settle,
              // Painted once, then only moved.
              child: RepaintBoundary(
                child: PlacementCard(
                  option: card.option,
                  kind: round.item.kind,
                  size: card.size,
                  look: card.look,
                  scale: round.layout.scale,
                  seated: seated,
                  ring: _shines(round, card) ? _ring : null,
                  onTap: tappable ? () => _tap(card) : null,
                  onPress: card.unsure || round.flow == null
                      ? null
                      : (down) => _wordDown.value = down && !seated,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The progress dots: in one after the other as the game starts; each out
  /// when it's not needed any more.
  Widget _progress(BuildContext context) {
    final total = _dotsIn.duration!.inMilliseconds;
    return ProgressDots(
      marks: [
        for (final state in _dots)
          switch (state) {
            _DotState.current => StepMark.current,
            _DotState.filled => StepMark.done,
            _ => StepMark.waiting,
          },
      ],
      wrap: (i, dot) => AnimatedOpacity(
        opacity: _dots[i] == _DotState.gone || !_gameOn ? 0 : 1,
        duration: context.motion(AppMotion.standard),
        child: Rise(
          progress: _dotsIn.drive(
            CurveTween(
              curve: Interval(
                i * _dotsStepMs / total,
                (i * _dotsStepMs + _dotInMs) / total,
                curve: AppMotion.settle,
              ),
            ),
          ),
          rise: -4,
          child: dot,
        ),
      ),
    );
  }
}

enum _DotState { waiting, current, filled, gone }

enum _BandControls { none, offer, result }

/// His words in the band: his bubble (and its English for A0/A1), and what
/// comes with them (the offer's answers, the level and "Los geht's!").
class _Band extends StatelessWidget {
  const _Band({
    super.key,
    required this.text,
    required this.said,
    required this.shown,
    this.hint,
    this.room,
    this.controls,
  });

  final String text;

  /// How many of its words he has said ([SpokenText]).
  final ValueListenable<int> said;
  final String? hint;
  final Animation<double> shown;

  /// The least height kept for the bubble, so what's under it stays put as
  /// his words change.
  final double? room;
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
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: room ?? 0),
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

/// A row of answer chips coming in one after the other, as onboarding's do,
/// taking taps once [ready] of the way in.
class _Chips extends StatelessWidget {
  const _Chips({
    required this.progress,
    required this.ready,
    required this.chips,
  });

  final AnimationController progress;
  final double ready;

  /// What each says, whether it's picked, and what a tap does.
  final List<(String, bool, VoidCallback)> chips;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        for (final (i, (text, picked, onPressed)) in chips.indexed)
          _ChipIn(
            progress: progress.drive(_chipCurve(i, of: progress.duration!)),
            ready: ready,
            child: AnswerChip(
              text: text,
              exclusive: true,
              selected: picked,
              onPressed: onPressed,
            ),
          ),
      ],
    );
  }
}

/// Where chip [i]'s coming in is within the [of] the whole row takes.
CurveTween _chipCurve(int i, {required Duration of}) {
  final from = AppMotion.enterStep * i, total = of.inMicroseconds;
  return CurveTween(
    curve: Interval(
      from.inMicroseconds / total,
      math.min(1, (from + AppMotion.enter).inMicroseconds / total),
      curve: AppMotion.settle,
    ),
  );
}

class _ChipIn extends StatelessWidget {
  const _ChipIn({
    required this.progress,
    required this.ready,
    required this.child,
  });

  final Animation<double> progress;
  final double ready;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: progress,
    builder: (context, child) => IgnorePointer(
      ignoring: progress.value < ready,
      child: ExcludeSemantics(excluding: progress.value < ready, child: child),
    ),
    child: Rise(
      progress: progress,
      rise: AppMotion.enterRise,
      fromScale: AppMotion.enterScale,
      child: child,
    ),
  );
}
