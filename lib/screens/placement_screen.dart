import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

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
import '../widgets/placement/dot_path.dart';
import '../widgets/placement/level_badge.dart';
import '../widgets/placement/placement_metrics.dart';
import '../widgets/placement/sentence_card.dart';
import '../widgets/placement/sentence_flow.dart';
import '../widgets/placement/sparkle_burst.dart';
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
/// the options). The cards are dealt in from the page's edges and settle
/// around him, in the room beside his jaw and in the band under him
/// ([CardField]), floating a little. After the first question of a kind he
/// looks them over the way the Lesson demo's "Look at this" does: at the
/// cluster, then one half and the other (never at one card, so his eyes
/// never give an answer away); and his eyes follow the learner's finger. A tap: he takes it in, then reacts, right ("Genau!", a nod, a
/// sparkle on the card), wrong (gently; the right card lights up) or "Weiß
/// nicht" ("Macht nichts!"); the answered card goes into its progress dot.
///
/// At the end: "Fertig! Mal sehen…", the dots fly into a badge, his estimate
/// ("Ich schätze: ungefähr A2…") and how it compares with the level they
/// gave ([PlacementLines.comparing]); "Los geht's!" hands him on. The
/// learner's level never changes (the user's decision, 2026-12-10): the
/// page hands back a [PlacementRecord] to save.
///
/// He stays where and as the page before left him ([TutorPresence],
/// [TutorStage]); calm, the Lesson screen's moods. With reduce motion the
/// pauses stay, everything is in place at once, and he doesn't look or
/// gesture.
///
/// Since 2026-12-12 (first contact):
/// - the words in his bubble, and the cards' questions in it, light up as he
///   says them ([SpokenText], `LinePlayer.spoken`);
/// - the progress dots speak onboarding's language ([ProgressDot]): the card
///   asked now a short pill, each filled with a little pop as its spark lands;
///   they come in one after the other as the game starts;
/// - the estimate is a reveal: as he starts it ("Ich schätze…"), a gauge of
///   the levels round the medal climbs, the code in the middle rolling up in
///   a quiet ink, each level a light tick; it lands on his estimate as he
///   says the level (its word's time in the clip), with a firm tap, the
///   accent colour and the confetti ([LevelBadge]);
/// - his glow warms with his voice, as on the tutor page.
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
  Curve curve = Curves.easeOutCubic;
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
  /// each slot's dashes show, and how long the sentence takes to follow the
  /// last change.
  late final List<_Card?> fill = List.filled(flow?.slots ?? 0, null);
  late final List<bool> dashed = List.filled(flow?.slots ?? 0, true);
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
  /// the other, taking taps once [_readyShare] of the way in.
  static const _chipsLeadMs = 100;
  static const _chipInMs = 350;
  static const _chipStepMs = 60;
  static const _readyShare = 0.6;

  /// A card comes in over [_dealMs], each [_dealStepMs] after the last.
  static const _dealMs = 480;
  static const _dealStepMs = 90;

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

  /// His question or the sentence comes in.
  static const _promptIn = Duration(milliseconds: 260);

  /// Moves of a card.
  static const _toStage = Duration(milliseconds: 420);
  static const _away = Duration(milliseconds: 300);

  /// The answer's spark, around his head into its progress dot.
  static const _intoDot = Duration(milliseconds: 560);

  /// A gap's wrong word steps down; the right one sets off this long after.
  static const _swapMs = 120;

  /// Between the sentence and a wrong word parked under it.
  static const _parkGap = 4.0;

  /// A built sentence turns green tile by tile, this far apart.
  static const _rippleMs = 60;

  /// After his reaction, the answer stays this long before it goes.
  static const _holdMs = 500;

  /// The finale: the dots stream around his head and gather where the badge
  /// will be, a beat, then it grows out of them.
  static const _dotsFlyMs = 760;
  static const _dotStepMs = 55;
  static const _beatMs = 300;
  static const _popMs = 500;

  /// After his last line, he settles, and the page goes on.
  static const _afterLastMs = 650;
  static const _settleAfterMs = 200;

  /// Between two of his lines that follow each other.
  static const _betweenMs = 260;

  /// The progress dots, centred at the top: the app's one progress
  /// language ([ProgressDot]), as onboarding's; they come in one after the
  /// other, [_dotsStepMs] apart, as the game starts.
  static const _dotSize = ProgressDot.size;
  static const _dotStep = ProgressDot.step;
  static const _dotsY = ProgressDots.centreY;
  static const _sparkSize = 10.0;
  static const _dotsStepMs = 45;
  static const _dotInMs = 360;

  /// The level reveal: the gauge climbs to just under his estimate, ending
  /// this long before he says the level, and lands on it as he does, over
  /// [_landMs]. Without a level in his words (A0) it lands [_landA0Ms]
  /// after the badge.
  static const _climbEndsBeforeMs = 250;
  static const _landMs = 240;
  static const _landA0Ms = 350;

  /// The bubble's quick change between two lines that follow each other
  /// ([_swap]).
  static const _swapOutMs = 160;

  /// The gathered dots: this big with all of them in, and swelling by this
  /// much as the badge takes over.
  static const _gatherSize = 22.0;
  static const _gatherSwell = 2.6;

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
  final _badgeKey = GlobalKey();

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

  /// The finale's dots on their way: each dot's path and its turn.
  final _dotFlights = <int, ({DotPath path, int turn})>{};

  /// Where they gather (the badge's middle).
  Offset? _gatherAt;
  final _sparks = <_SparkState>[];
  int _sparkId = 0;
  final _kinds = <PlacementKind>{}; // kinds shown so far
  final _promptCount = <PlacementKind, int>{};
  final _bands = <PlacementBand>{}; // bands shown so far
  int _harder = 0; // "Jetzt wird's kniffliger!" said
  int _unsureRun = 0;
  final _turns = <String, int>{}; // reaction rotation
  bool _gameOn = false; // the dots show from "Klar, gerne!" on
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
    duration: const Duration(milliseconds: _chipInMs + _chipStepMs),
  );
  late final _badgeIn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _popMs),
  );
  late final _sparkle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  late final _dotsFly = AnimationController(vsync: this);

  /// The progress dots coming in, one after the other, as the game starts.
  late final _dotsIn = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: _dotInMs + (PlacementEstimate.length - 1) * _dotsStepMs,
    ),
  );

  /// The level reveal: how many of the gauge's segments are lit, and
  /// whether he has said the level; the last level a tick was felt for.
  late final _gauge = AnimationController.unbounded(vsync: this);
  bool _landed = false;
  int _ticked = -1;

  /// His light following his voice, as on the tutor page.
  late final VoiceGlowFollower _glow;

  /// The float of the cards: seconds since the page began.
  final _float = ValueNotifier<double>(0);
  late final Ticker _floatTicker = createTicker(
    (elapsed) => _float.value = elapsed.inMicroseconds / 1e6,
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
    _badgeIn.dispose();
    _sparkle.dispose();
    _dotsFly.dispose();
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
    setState(() => _gameOn = true);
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
    if (!mounted || _movedOn) return;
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
    final seed = _seed + number * 101;
    final draw = math.Random(seed);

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
      seed: seed,
      top: _dotsY + 22,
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
          round.dashed[i] = i >= left.length;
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
      round.dashed[at] = false;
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

  /// What the learner's answer left on the page, for the sparkle and for
  /// the spark that goes into the progress dot: the sentence (gap, build),
  /// the chosen card, or his question after "Weiß nicht".
  Rect _answerRect(_Round round) {
    final kind = round.item.kind;
    if (kind == PlacementKind.build) return _sentenceRect(round);
    if (kind == PlacementKind.gap && round.fill.first != null) {
      final seated = round.fill.first!;
      return seated.to ?? seated.slot.rect;
    }
    final chosen = round.chosen;
    if (chosen == null || chosen.unsure) return round.layout.prompt;
    return chosen.to ?? chosen.slot.rect;
  }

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

    final kind = round.item.kind;
    setState(() {
      for (final other in round.cards) {
        final keep =
            identical(other, card) ||
            other.placed != null ||
            (other.correct && outcome != PlacementOutcome.right) ||
            (kind == PlacementKind.build && !other.unsure);
        if (keep) continue;
        other
          ..to = other.slot.rect.shift(const Offset(0, 16))
          ..move = context.motion(_away)
          ..opacity = 0
          ..gone = true;
      }
      if (!card.unsure && kind == PlacementKind.gap) {
        // Into the gap, which opens to its width.
        card.look = CardLook.chosen;
        round.fill[0] = card;
        round.dashed[0] = false;
        _reflow(round, context.motion(_toStage));
      } else if (!card.unsure && kind != PlacementKind.build) {
        card
          ..look = CardLook.chosen
          ..move = context.motion(_toStage)
          ..to = round.layout.stageFor(card.size);
      }
      if (card.unsure) {
        card
          ..to = card.slot.rect.shift(const Offset(0, 16))
          ..move = context.motion(_away)
          ..opacity = 0
          ..gone = true;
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
          }
        case PlacementOutcome.wrong || PlacementOutcome.unsure:
          if (kind == PlacementKind.build) {
            // The tiles go into the right order.
            final tiles = round.options.toList()
              ..sort((a, b) => a.order!.compareTo(b.order!));
            for (final (i, tile) in tiles.indexed) {
              round.fill[i] = tile;
              round.dashed[i] = false;
              tile
                ..look = CardLook.reveal
                ..placed = i
                ..opacity = 1
                ..gone = false;
            }
            _reflow(round, context.motion(_toStage));
          } else if (kind == PlacementKind.gap) {
            // The right word takes the gap, alone: a wrong one steps down
            // out of the sentence first, and stays under it, struck through.
            final correct = round.correct;
            round.fill[0] = correct;
            round.flowMove = context.motion(_toStage);
            correct
              ..look = CardLook.reveal
              ..opacity = 1
              ..gone = false;
            void land() {
              round.dashed[0] = false;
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
                round.dashed[0] = true;
                _player.at(_swapMs, () {
                  if (live()) setState(land);
                });
              }
            }
          } else {
            if (!card.unsure) {
              // Back to its own place, dimmed: under his question it could
              // lie on the right card (a reply's place is just below).
              card
                ..look = CardLook.dimmed
                ..move = context.motion(_away)
                ..to = null;
            }
            round.correct
              ..look = CardLook.reveal
              ..opacity = 1
              ..gone = false
              ..move = context.motion(_toStage)
              ..to = round.correct.slot.rect;
          }
      }
    });
    _player.next();
    if (outcome == PlacementOutcome.right) {
      HapticFeedback.lightImpact();
      if (!reduce) unawaited(_sparkle.forward(from: 0));
    } else if (!reduce) {
      // A glance at the right one, as it lights up.
      _player.lineAt(300, () {
        if (!live()) return;
        final correct = switch (kind) {
          PlacementKind.build => _sentenceRect(round).center,
          PlacementKind.gap => _answerRect(round).center,
          _ => (round.correct.to ?? round.correct.slot.rect).center,
        };
        final point = _gaze(correct);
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

  /// The answer goes into its dot, and the next card comes.
  void _closeRound(_Round round) {
    if (!identical(round, _round) || _movedOn || round.closing) return;
    final from = _answerRect(round).topCenter;
    final dot = _dotCentre(round.number - 1);
    final stage = _stage;
    final id = _sparkId++;
    setState(() {
      round.closing = true;
      for (final card in round.cards) {
        card
          ..opacity = 0
          ..gone = true
          ..move = context.motion(_away);
      }
      if (stage != null) {
        _sparks.add(
          _SparkState(
            id,
            DotPath(
              from,
              dot,
              stage,
              // The side its dot is on.
              left: round.number - 1 < _dots.length / 2,
            ),
          ),
        );
      }
    });
    final into = context.motion(_intoDot);
    _player.at(into.inMilliseconds, () {
      if (!mounted) return;
      setState(() {
        _sparks.removeWhere((s) => s.id == id);
        _dots[round.number - 1] = _DotState.filled;
        if (identical(_round, round)) _round = null;
      });
      // Its cards are gone with this frame; then its controller.
      SchedulerBinding.instance.addPostFrameCallback(
        (_) => round.dealt.dispose(),
      );
      _nextItem();
    });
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
    _show(
      line,
      controls: _BandControls.badge,
      moments: [_sure(line.end, () => _dotsIntoBadge(result, compare))],
    );
  }

  bool _flying = false;
  void _dotsIntoBadge(OnboardingLine result, OnboardingLine compare) {
    if (_flying) return;
    _flying = true;
    final target = _badgeCentre();
    final stage = _stage;
    final filled = [
      for (var i = 0; i < _dots.length; i++)
        if (_dots[i] == _DotState.filled) i,
    ];
    final fly =
        target != null &&
        stage != null &&
        filled.isNotEmpty &&
        !context.reduceMotion;
    final flight = fly ? (filled.length - 1) * _dotStepMs + _dotsFlyMs : 0;
    if (fly) {
      setState(() {
        _gatherAt = target;
        for (final (n, i) in filled.indexed) {
          _dotFlights[i] = (
            path: DotPath(
              _dotCentre(i),
              target,
              stage,
              // Down the side each is on.
              left: i < _dots.length / 2,
            ),
            turn: n,
          );
        }
      });
      _dotsFly.duration = Duration(milliseconds: flight);
      unawaited(_dotsFly.forward(from: 0));
    }
    _player.at(flight, () {
      if (!mounted) return;
      setState(() {
        for (final i in filled) {
          _dots[i] = _DotState.gone;
        }
      });
    });
    _player.at(flight + (fly ? _beatMs : 0), () {
      if (!mounted || _movedOn) return;
      if (context.reduceMotion) {
        _badgeIn.value = 1;
      } else {
        unawaited(_badgeIn.forward(from: 0));
      }
      setState(() => _controls = _BandControls.result);
      // The gauge climbs as he starts his estimate, and lands on the level
      // as he says it.
      final levelAt = SpokenProgress.wordAt(result, _estimate!.code);
      final landAt = levelAt == null
          ? null
          : math.max(0, levelAt - SpokenProgress.leadMs);
      _climb(landAt == null ? _landA0Ms : _swapOutMs + _speakAtMs + landAt);
      if (landAt == null) _player.at(_landA0Ms, _land);
      // "Fertig! Mal sehen…" makes way for his estimate, then for how it
      // compares with the level they gave; the badge stays.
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

  /// The gauge climbs to just under his estimate, to end
  /// [_climbEndsBeforeMs] before he's expected to say it, [landIn] ms from
  /// now.
  void _climb(int landIn) {
    final place = LevelBadge.placeOf(_estimate!);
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

  /// He says the level: the gauge lands on it, the code takes the accent,
  /// and it's felt (once: his voice and its stall timer may both ask).
  void _land() {
    if (_landed || !mounted || _estimate == null) return;
    final top = LevelBadge.placeOf(_estimate!) + 1.0;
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
      HapticFeedback.mediumImpact();
    }
  }

  /// A light tick for each level the gauge climbs past.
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
      _round = null;
      round?.answered = true;
      for (var i = 0; i < _dots.length; i++) {
        if (_dots[i] != _DotState.filled) _dots[i] = _DotState.gone;
      }
    });
    _player.queue([PlacementLines.decline]);
    final line = PlacementLines.decline;
    _show(line, moments: [_sure(line.end, _lastSaid)]);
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
    setState(() {
      _round = null;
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

  // ---- Positions ------------------------------------------------------------

  Offset _dotCentre(int i) {
    final width = _stage?.size.width ?? MediaQuery.sizeOf(context).width;
    final first = width / 2 - (_dots.length - 1) * _dotStep / 2;
    return Offset(first + i * _dotStep, _dotsY);
  }

  Offset? _badgeCentre() {
    final badge = _badgeKey.currentContext?.findRenderObject() as RenderBox?;
    final field = _fieldKey.currentContext?.findRenderObject() as RenderBox?;
    if (badge == null || field == null || !badge.hasSize || !field.hasSize) {
      return null;
    }
    return field.globalToLocal(
      badge.localToGlobal(
        Offset(badge.size.width / 2, LevelBadge.medalCentreY),
      ),
    );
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
          _pointerDown = true;
          _pointAt(e.position);
        },
        onPointerMove: (e) => _pointAt(e.position),
        onPointerUp: (_) => _pointerDown = false,
        onPointerCancel: (_) => _pointerDown = false,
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
          child: Semantics(
            button: true,
            attributedLabel: german('Beenden'),
            excludeSemantics: true,
            child: TextButton.icon(
              onPressed: _stop,
              icon: const Icon(Icons.close_rounded, size: 18),
              label: Text(
                'Beenden',
                style: context.text.labelLarge?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              style: TextButton.styleFrom(
                foregroundColor: context.colors.onSurfaceVariant,
                minimumSize: const Size(48, 48),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget? _bandControls(BuildContext context) => switch (_controls) {
    _BandControls.none => null,
    _BandControls.offer => _Chips(
      progress: _chipsIn,
      ready: _readyShare,
      chips: [('Klar, gerne!', _yes), ('Lieber nicht', _no)],
    ),
    _BandControls.badge || _BandControls.result => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          key: _badgeKey,
          // The medal, and its words under it at the learner's text size.
          height:
              LevelBadge.ringReach +
              LevelBadge.medal +
              8 +
              (MediaQuery.textScalerOf(context).scale(16) * 1.2)
                  .ceilToDouble() +
              4,
          child: _estimate == null || _controls == _BandControls.badge
              ? const SizedBox(width: LevelBadge.medal)
              : Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    // The confetti as he says the level.
                    if (!context.reduceMotion && _landed) const _Confetti(),
                    LevelBadge(
                      level: _estimate!,
                      shown: _badgeIn,
                      reached: context.reduceMotion ? null : _gauge,
                      landed: _landed || context.reduceMotion,
                    ),
                  ],
                ),
        ),
        const SizedBox(height: Space.md),
        // The way on: the app's own button, not one more answer chip.
        SizedBox(
          height: ContinueButton.height,
          child: _ChipIn(
            progress: CurvedAnimation(
              parent: _chipsIn,
              curve: const Interval(
                0,
                _chipInMs / (_chipInMs + _chipStepMs),
                curve: AppMotion.curveEnter,
              ),
            ),
            ready: _readyShare,
            child: ContinueButton(text: "Los geht's!", onPressed: _go),
          ),
        ),
      ],
    ),
  };

  /// The cards, his question or sentence, the progress dots and the sparks,
  /// over the stage.
  Widget _field(BuildContext context, StageGeometry geometry) {
    final round = _round;
    final reduce = context.reduceMotion;
    return Stack(
      key: _fieldKey,
      clipBehavior: Clip.none,
      children: [
        // The progress dots.
        for (var i = 0; i < _dots.length; i++) _dot(context, i),
        if (round != null) ...[
          // His looks at the cards measure this.
          Positioned.fromRect(
            rect: round.layout.cluster,
            child: IgnorePointer(child: SizedBox(key: _clusterKey)),
          ),
        ],
        // On his first words ([_showRound]).
        if (round != null && round.shown) ...[
          Positioned.fromRect(
            rect: round.layout.prompt,
            child: _promptView(context, round),
          ),
          // A wrong answer on its way out (struck, dimmed) passes under
          // the right one, never over it.
          for (final card in round.cards)
            if (_under(card)) _cardView(context, round, card, reduce),
          for (final card in round.cards)
            if (!_under(card)) _cardView(context, round, card, reduce),
          if (round.outcome == PlacementOutcome.right && round.chosen != null)
            Positioned.fromRect(
              rect: _answerRect(round).inflate(40),
              child: SparkleBurst(
                progress: _sparkle,
                radius: 56,
                // A built sentence sparkles along its whole length.
                spread: round.item.kind == PlacementKind.build
                    ? math.max(0, _answerRect(round).width - 110) / 2
                    : 0,
              ),
            ),
        ],
        for (final spark in _sparks) _sparkView(context, spark),
        if (_gatherAt case final at?) _gathered(context, at),
      ],
    );
  }

  static bool _under(_Card card) =>
      card.look == CardLook.struck || card.look == CardLook.dimmed;

  Widget _promptView(BuildContext context, _Round round) {
    final item = round.item;
    final Widget child = switch (item.kind) {
      PlacementKind.gap || PlacementKind.build => SentenceCard(
        item: item,
        flow: round.flow!,
        fills: _fills(round),
        dashed: List.of(round.dashed),
        move: round.flowMove,
        scale: round.layout.scale,
        breath: context.reduceMotion || round.answered ? null : _float,
        expecting: _wordDown,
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
    // In with a short rise, every round alike (it used to fade in after
    // some cards and pop in after others); out with the cards.
    return TweenAnimationBuilder<double>(
      key: ValueKey('prompt-${round.number}'),
      tween: Tween(begin: 0, end: 1),
      duration: context.motion(_promptIn),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 6 * (1 - t)),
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
    final n = round.cards.length;
    final total = _dealMs + _dealStepMs * (n - 1);
    final start = card.index * _dealStepMs / total;
    final end = (card.index * _dealStepMs + _dealMs) / total;
    final dealIn = CurvedAnimation(
      parent: round.dealt,
      curve: Interval(start, end.clamp(0.0, 1.0)),
    );
    final rect = card.to ?? card.slot.rect;
    final tappable = round.open && !round.answered && !card.gone && !_movedOn;
    final seated = round.seated(card);
    // Level and still: in the sentence, once answered, and "Weiß nicht"
    // (a way out, not a card).
    final level = seated || round.answered || card.unsure;
    return AnimatedPositioned.fromRect(
      key: ValueKey('card-${round.number}-${card.index}'),
      rect: rect,
      duration: card.move,
      curve: card.curve,
      child: IgnorePointer(
        ignoring: !tappable,
        child: AnimatedOpacity(
          opacity: card.opacity,
          duration: context.motion(_away),
          child: AnimatedBuilder(
            animation: dealIn,
            builder: (context, child) {
              final t = dealIn.value;
              if (t >= 1 || reduce) return child!;
              final move = Curves.easeOutBack.transform(t);
              final offset =
                  (card.slot.from - card.slot.rect.center) * (1 - move);
              final tilt =
                  (card.slot.from.dx < card.slot.rect.center.dx ? -1 : 1) *
                  8 *
                  math.pi /
                  180 *
                  (1 - t);
              return Opacity(
                opacity: (t / 0.35).clamp(0, 1),
                child: Transform.translate(
                  offset: offset,
                  child: Transform.rotate(angle: tilt, child: child),
                ),
              );
            },
            child: TweenAnimationBuilder<double>(
              // 1: afloat and tilted; 0: level and still.
              tween: Tween(end: level ? 0 : 1),
              duration: context.motion(const Duration(milliseconds: 240)),
              curve: Curves.easeOutCubic,
              builder: (context, loose, child) =>
                  ValueListenableBuilder<double>(
                    valueListenable: _float,
                    builder: (context, seconds, child) {
                      final still = reduce || _pointerDown;
                      final phase =
                          2 *
                          math.pi *
                          (seconds / card.slot.period + card.slot.phase);
                      final bob = still ? 0.0 : 2.5 * math.sin(phase) * loose;
                      final sway = still
                          ? 0.0
                          : 0.5 * math.pi / 180 * math.cos(phase) * loose;
                      return Transform.translate(
                        offset: Offset(0, bob),
                        child: Transform.rotate(
                          angle: card.slot.angle * loose + sway,
                          child: child,
                        ),
                      );
                    },
                    child: child,
                  ),
              child: AnimatedSlide(
                offset: Offset(0, card.lifted ? -2 / card.size.height : 0),
                duration: context.motion(const Duration(milliseconds: 220)),
                curve: Curves.easeOutCubic,
                child: PlacementCard(
                  option: card.option,
                  kind: round.item.kind,
                  size: card.size,
                  tint: card.index,
                  look: card.look,
                  scale: round.layout.scale,
                  seated: seated,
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

  /// How far the finale's dot of [turn] is along its way (0 → 1), each
  /// setting off [_dotStepMs] after the one before.
  double _flown(int turn) {
    final total = _dotsFly.duration?.inMilliseconds ?? 0;
    if (total == 0) return 1;
    final t = (_dotsFly.value * total - turn * _dotStepMs) / _dotsFlyMs;
    return Curves.easeInOutCubic.transform(t.clamp(0.0, 1.0));
  }

  Widget _dot(BuildContext context, int i) {
    final state = _dots[i];
    final flight = _dotFlights[i];
    final mark = flight != null
        ? StepMark.done
        : switch (state) {
            _DotState.current => StepMark.current,
            _DotState.filled => StepMark.done,
            _ => StepMark.waiting,
          };
    // In one after the other as the game starts; out when they're not
    // needed any more.
    final total = _dotsIn.duration!.inMilliseconds;
    final dotIn = CurvedAnimation(
      parent: _dotsIn,
      curve: Interval(
        i * _dotsStepMs / total,
        (i * _dotsStepMs + _dotInMs) / total,
        curve: AppMotion.curveEnter,
      ),
    );
    final dot = IgnorePointer(
      child: ExcludeSemantics(
        child: AnimatedOpacity(
          opacity: state == _DotState.gone || !_gameOn ? 0 : 1,
          duration: context.motion(AppMotion.standard),
          child: Rise(
            progress: dotIn,
            rise: -4,
            fromScale: 0.4,
            child: ProgressDot(mark: mark),
          ),
        ),
      ),
    );
    if (flight == null) {
      final centre = _dotCentre(i);
      return Positioned(
        key: ValueKey('dot-$i'),
        left: centre.dx - ProgressDot.width / 2,
        top: centre.dy - _dotSize / 2,
        width: ProgressDot.width,
        height: _dotSize,
        child: dot,
      );
    }
    // Around his head to where the badge will be; there it joins the
    // others (drawn as one, [_gathered]).
    return AnimatedBuilder(
      key: ValueKey('dot-$i'),
      animation: _dotsFly,
      builder: (context, child) {
        final t = _flown(flight.turn);
        final centre = flight.path.at(t);
        return Positioned(
          left: centre.dx - ProgressDot.width / 2,
          top: centre.dy - _dotSize / 2,
          width: ProgressDot.width,
          height: _dotSize,
          child: Opacity(opacity: t >= 1 ? 0 : 1, child: child),
        );
      },
      child: dot,
    );
  }

  /// The finale's dots, gathered: one dot that swells with each that
  /// arrives, and that the badge grows out of.
  Widget _gathered(BuildContext context, Offset at) {
    final scheme = context.colors;
    final count = _dotFlights.length;
    return AnimatedBuilder(
      animation: Listenable.merge([_dotsFly, _badgeIn]),
      builder: (context, _) {
        var arrived = 0.0;
        for (final flight in _dotFlights.values) {
          // Each joins over the last tenth of its way.
          arrived += ((_flown(flight.turn) - 0.9) / 0.1).clamp(0.0, 1.0);
        }
        final share = count == 0 ? 0.0 : arrived / count;
        final pop = (_badgeIn.value / 0.4).clamp(0.0, 1.0);
        final size =
            (_dotSize + (_gatherSize - _dotSize) * share) *
            (1 + (_gatherSwell - 1) * Curves.easeOut.transform(pop));
        final opacity = arrived.clamp(0.0, 1.0) * (1 - pop);
        return Positioned(
          left: at.dx - size / 2,
          top: at.dy - size / 2,
          width: size,
          height: size,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Opacity(
                opacity: opacity,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scheme.primary.withValues(alpha: 0.55),
                    boxShadow: [
                      BoxShadow(
                        color: scheme.primary.withValues(alpha: 0.3),
                        blurRadius: 14 * share,
                        spreadRadius: 1.5 * share,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _sparkView(BuildContext context, _SparkState spark) {
    return TweenAnimationBuilder<double>(
      key: ValueKey('spark-${spark.id}'),
      tween: Tween(begin: 0, end: 1),
      duration: context.motion(_intoDot),
      curve: Curves.easeInOutCubic,
      builder: (context, t, _) {
        final at = spark.path.at(t);
        // It buds from the answer's top edge rather than appearing on it.
        final size = _sparkSize * (t / 0.2).clamp(0.0, 1.0);
        return Positioned(
          left: at.dx - size / 2,
          top: at.dy - size / 2,
          width: size,
          height: size,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.colors.primary.withValues(alpha: 0.7),
              ),
            ),
          ),
        );
      },
    );
  }
}

enum _DotState { waiting, current, filled, gone }

class _SparkState {
  _SparkState(this.id, this.path);
  final int id;
  final DotPath path;
}

enum _BandControls { none, offer, badge, result }

/// His words in the band: his bubble (and its English for A0/A1), and what
/// comes with them (the offer's answers, the badge and "Los geht's!").
class _Band extends StatelessWidget {
  const _Band({
    super.key,
    required this.text,
    required this.said,
    required this.shown,
    this.hint,
    this.controls,
  });

  final String text;

  /// How many of its words he has said ([SpokenText]).
  final ValueListenable<int> said;
  final String? hint;
  final Animation<double> shown;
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
  final List<(String, VoidCallback)> chips;

  @override
  Widget build(BuildContext context) {
    const total = 350 + 60;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        for (final (i, (text, onPressed)) in chips.indexed)
          _ChipIn(
            progress: CurvedAnimation(
              parent: progress,
              curve: Interval(
                (i * 60) / total,
                ((i * 60) + 350) / total,
                curve: AppMotion.curveEnter,
              ),
            ),
            ready: ready,
            child: AnswerChip(
              text: text,
              selected: false,
              onPressed: onPressed,
            ),
          ),
      ],
    );
  }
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
    child: Rise(progress: progress, rise: 6, fromScale: 0.8, child: child),
  );
}

/// The welcome's soft confetti, behind the badge, once.
class _Confetti extends StatelessWidget {
  const _Confetti();

  static const asset = 'assets/lottie/welcome_confetti.json';

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width * 0.8;
    return Positioned(
      top: -20,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: SizedBox(
            width: width,
            height: width * 9 / 16,
            child: RepaintBoundary(
              child: Lottie.asset(asset, repeat: false, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }
}
