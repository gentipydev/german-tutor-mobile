import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../tutors/tutor.dart';
import '../tutors/tutor_texts.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/greeting_words.dart';
import '../widgets/progress_dot.dart';
import '../widgets/rise.dart';
import '../widgets/spoken_language.dart';
import '../widgets/tutor_carousel.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';
import '../widgets/voice_glow.dart';
import 'line_player.dart';
import 'onboarding_lines.dart';

/// How the carousel comes up.
enum ChoiceArrival {
  /// As the app's first page: the tutor in the middle fades in busy, looks
  /// around, notices the learner and says hello, as on the sign-in page.
  opening,

  /// Back from the sign-in page: the tutor stays just as they are, their
  /// greeting and name where they were; the others come in beside them, and
  /// nobody says hello until the learner goes on to someone else.
  back,

  /// From the tutor page ("Tutor wechseln"): as [back], but the greeting and
  /// the name come in too.
  switching,
}

/// Who teaches? A carousel of the tutors, and the first thing a new learner
/// sees: each introduces themselves, and the learner picks one.
///
/// The one in the middle stands where every page has its tutor
/// ([TutorStage]), as big as there; the next ones peek in at the sides
/// ([TutorCarousel]): smaller, fainter, alive, silent, their eyes on whoever
/// is in the middle. Under the middle one: the greeting and "Ich bin Emma.",
/// where the sign-in page has them, how she teaches, where the learner is in
/// the row, and one button, "Mit Emma lernen".
///
/// A swipe (or a tap on a neighbour) brings the next one to the middle. Once
/// the row has come to rest, and has rested for [_debounce], that tutor
/// greets: their words light up as they say them. Whoever was speaking fades
/// out as soon as they are left, so two never talk at once, however fast the
/// swipes. On a learner's first visit, if they haven't moved the row a moment
/// after the first greeting, the next tutor nudges in once, the one in the
/// middle glancing their way ([nudges]).
///
/// The button takes whoever is in the middle: the others step out to the
/// sides, the words that are only the carousel's go, and [onChosen] hands the
/// tutor on, exactly in place, the greeting still over their name. So to the
/// learner the sign-in page is this page going on.
///
/// From the tutor page ("Tutor wechseln", [current]) it is the same page with
/// a way back; whoever teaches already keeps the learner ("Bei Nico bleiben").
///
/// With reduce motion the row doesn't slide: one tutor fades out, the next
/// in; no nudge. Screen readers hear one thing to adjust, "Emma, Tutorin, 2
/// von 2".
///
/// How many tutors there are and who they are is all in [tutors]: at most
/// three are here at a time.
class TutorChoiceScreen extends StatefulWidget {
  const TutorChoiceScreen({
    super.key,
    required this.tutors,
    required this.onChosen,
    this.first = 0,
    this.arrival = ChoiceArrival.opening,
    this.current,
    this.onBack,
    this.nudges = true,
    this.clock,
    this.voice,
  }) : assert((current == null) == (onBack == null));

  /// Everyone, from left to right. The same ones for the page's whole life.
  final List<TutorPresence> tutors;

  /// Who is in the middle as the page comes up: their place in [tutors].
  final int first;

  /// The learner has picked this tutor, and the page has cleared itself away
  /// but for them and their greeting: the next page takes them over in the
  /// same frame.
  final void Function(TutorPresence tutor) onChosen;

  final ChoiceArrival arrival;

  /// Who teaches the learner now; null before there is anyone.
  final TutorPresence? current;

  /// Back without a change, once [current] is in the middle again and the page
  /// has cleared its words away.
  final VoidCallback? onBack;

  /// Whether the next tutor nudges in once if the learner doesn't move the
  /// row: for someone who hasn't chosen yet.
  final bool nudges;

  /// The time that picks the greetings; null uses the device clock.
  final DateTime Function()? clock;

  /// Makes the clips the tutors speak with; null plays the recordings. Tests
  /// pass silent ones.
  final VoiceMaker? voice;

  @override
  State<TutorChoiceScreen> createState() => _TutorChoiceScreenState();
}

/// One tutor's place in the row, while the page is up.
class _Seat {
  _Seat({
    required this.presence,
    required this.line,
    required this.player,
    required this.glow,
    required this.arrival,
  });

  final TutorPresence presence;

  /// "Hallo! Ich bin Emma."
  final OnboardingLine line;
  final LinePlayer player;
  final VoiceGlowFollower glow;

  /// Coming in from the side, once their face can be seen.
  final AnimationController arrival;
  final gestures = StreamController<TutorGesture>.broadcast();

  Tutor get tutor => presence.tutor;
  TutorMood mood = TutorMood.neutral;

  void dispose() {
    player.dispose();
    glow.dispose();
    arrival.dispose();
    unawaited(gestures.close());
  }
}

class _TutorChoiceScreenState extends State<TutorChoiceScreen>
    with TickerProviderStateMixin {
  // The opening, in ms after the first face can be seen: as on the sign-in
  // page (see there), but that the words are there before they're said.
  static const _inMs = 850;
  static const _noticeMs = 1550, _expectMs = 1670, _speakMs = 1970;
  static const _wordsMs = 900;
  static const _sidesMs = 1100;
  static const _faceWaitMs = 1500;
  static const _lookAroundMoves = 2;

  /// The words coming in: the names, then the rest.
  static const _namesInMs = 450, _restAfterMs = 150;

  /// The row has to rest this long before its tutor greets.
  static const _debounce = Duration(milliseconds: 300);

  /// At rest: this near to a tutor, in tutors.
  static const _resting = 0.02;

  /// Left: this far from the one who is speaking.
  static const _left = 0.12;

  /// The nudge: this long after the first greeting, this far, out and back.
  static const _nudgeAfter = Duration(milliseconds: 1200);
  static const _nudgeBy = 0.16;
  static const _nudgeTime = Duration(milliseconds: 1150);

  /// The glance that goes with it, toward whoever is nudging in.
  static const _nudgeGlance = Duration(milliseconds: 750);

  /// Past its ends the row gives only this much.
  static const _give = 0.3;

  /// A swipe's speed counts as this much more way.
  static const _throw = 0.16;

  /// With reduce motion, a swipe this long (in tutors) goes on.
  static const _shortSwipe = 0.08;

  /// The row coming to rest: a spring that doesn't overshoot, about 0.45 s.
  static final _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 170,
    ratio: 1,
  );
  static const _tolerance = Tolerance(distance: 0.001, velocity: 0.01);

  /// With reduce motion: out, then in.
  static const _fadeOut = Duration(milliseconds: 140);
  static const _fadeIn = Duration(milliseconds: 220);

  /// The others stepping out and the words going, once someone is chosen.
  static const _leaveTime = Duration(milliseconds: 420);

  /// The tutor handed over keeps the mood they came in for this long.
  static const _carryTime = Duration(milliseconds: 1000);

  /// The eyes come up to the learner this long after a tap on the button.
  static const _eyesUp = Duration(milliseconds: 260);

  /// Where a neighbour looks: at whoever is in the middle, with the eyes,
  /// the head turning only a little (turned further, Emma's curls leave her
  /// drawing, and are cut off at its edge).
  static const _toMiddle = 0.6;
  static const _headToMiddle = 0.3;
  static const _held = Duration(days: 1);

  late final List<_Seat> _seats;
  late int _middle = widget.first;

  /// Where the row is, in tutors.
  late final _at = AnimationController.unbounded(
    vsync: this,
    value: widget.first.toDouble(),
  );

  /// The tutor's light: whoever is in the middle has it.
  late final _light = _SharedLight(_at, widget.tutors);

  late final _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _inMs),
  );
  late final _glowIn = CurvedAnimation(
    parent: _in,
    curve: AppMotion.curveEnter,
  );
  late final _tutorIn = CurvedAnimation(
    parent: _in,
    curve: const Interval(150 / _inMs, 1, curve: AppMotion.curveEnter),
  ).drive(Tween(begin: 1 / 255, end: 1.0));

  /// The names coming in, and the rest a little after them.
  late final _names = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _namesInMs),
  );
  late final _namesIn = CurvedAnimation(
    parent: _names,
    curve: AppMotion.curveEnter,
  );
  late final _rest = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _namesInMs),
  );
  late final _restIn = CurvedAnimation(
    parent: _rest,
    curve: AppMotion.curveEnter,
  );

  /// The names, and then the rest, [_restAfterMs] later.
  void _wordsIn() {
    _names.forward();
    _at_(_restAfterMs, _rest.forward);
  }

  /// The others going out to the sides, and the carousel's own words with
  /// them ([_leaving]); the names too if the page only goes back.
  late final _leave = AnimationController(vsync: this, duration: _leaveTime);
  late final _leaveEase = CurvedAnimation(
    parent: _leave,
    curve: AppMotion.curve,
  );

  /// With reduce motion, the row's fade from one tutor to the next.
  late final _fade = AnimationController(vsync: this, value: 1);

  final _faceKey = GlobalKey(debugLabel: 'carousel stage');
  final _timers = <Timer>[];
  Timer? _greetTimer, _nudgeTimer;

  bool _begun = false; // the page has started
  bool _introBegun = false; // the first face can be seen
  bool _sidesIn = false; // the neighbours may be seen
  bool _dragging = false;
  bool _moved = false; // the learner has moved the row
  bool _nudging = false;
  bool _leaving = false;
  bool _backing = false; // leaving without a change

  /// Where a drag began, and with reduce motion how far it has gone.
  int _from = 0;
  double _pulled = 0;

  /// Who the row is at rest with, and last was: each new one is felt.
  int? _rested;
  late int _lastRested = widget.first;

  /// Who is speaking; and who has greeted, and needn't again while they stay.
  int? _speaker;
  int? _greeted;

  int get _last => _seats.length - 1;

  /// The page's width, without the notch's share in landscape.
  double get _page {
    final media = MediaQuery.of(context);
    return media.size.width - media.padding.horizontal;
  }

  @override
  void initState() {
    super.initState();
    final now = (widget.clock ?? DateTime.now)();
    _seats = [for (final presence in widget.tutors) _seat(presence, now)];
    _at.addListener(_onMove);
  }

  _Seat _seat(TutorPresence presence, DateTime now) {
    final line = presence.tutor.introduction(now);
    late final _Seat seat;
    return seat = _Seat(
      presence: presence,
      line: line,
      player: LinePlayer(
        lines: [line],
        lipSync: presence.lipSync,
        voice: widget.voice,
        alive: () => mounted,
        onFace: (cue) {
          if (cue.gesture case final gesture? when !context.reduceMotion) {
            seat.gestures.add(gesture);
          }
        },
      ),
      glow: VoiceGlowFollower(
        vsync: this,
        lipSync: presence.lipSync,
        into: presence.voiceGlow,
      ),
      arrival: AnimationController(vsync: this, duration: AppMotion.enter),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A build always follows, so these set fields without setState.
    if (!_begun) {
      _begun = true;
      _start();
    } else if (context.reduceMotion) {
      _allInPlace();
    }
  }

  // ---- The page coming up ---------------------------------------------------

  void _start() {
    _light; // (made now, so it follows the first word)
    final first = _seats[widget.first];
    final handedOver = widget.arrival != ChoiceArrival.opening;
    for (final seat in _seats) {
      final presence = seat.presence;
      presence.look
        ..autoGlances = false
        ..natural = true;
      if (handedOver && seat == first) continue;
      // Whatever they were doing on another page: they start afresh.
      presence.look.reset();
      presence.lipSync.stop();
      presence.handedOverMood = null;
    }
    _aimAside();
    _preload();
    if (handedOver) {
      // Just as they were; what the page before left on their face eases
      // off once this one is up. They've met: no greeting.
      _introBegun = true;
      _rested = _greeted = widget.first;
      first.mood = first.presence.handedOverMood ?? TutorMood.attentive;
      first.presence.handedOverMood = null;
      _at_(_carryTime.inMilliseconds, () {
        if (!_leaving) setState(() => first.mood = TutorMood.attentive);
      });
      _in.value = 1;
      _sidesIn = true;
      // They've said hello: their words are lit.
      first.player.spoken.whole(first.line);
      if (context.reduceMotion) {
        _allInPlace();
      } else if (widget.arrival == ChoiceArrival.back) {
        // Their greeting and name are on the page already.
        _names.value = 1;
        _rest.forward();
      } else {
        _wordsIn();
      }
      _meetSides();
      return;
    }
    if (context.reduceMotion) {
      _allInPlace();
      _introBegun = true;
      _sidesIn = true;
      _meetSides();
      _rested = widget.first;
      unawaited(_greet(widget.first));
      return;
    }
    if (!TutorCharacter.loads || TutorCharacter.shownAt(first.presence.face)) {
      _beginIntro();
      return;
    }
    // The face is loading, or drawn unseen for a moment: the opening waits for
    // it, as the sign-in page's does.
    _at_(_faceWaitMs, _beginIntro);
  }

  /// The opening, from the moment the first face can be seen (once).
  void _beginIntro() {
    if (_introBegun || !mounted) return;
    _introBegun = true;
    if (context.reduceMotion) {
      _allInPlace();
      _sidesIn = true;
      _meetSides();
      _rested = widget.first;
      unawaited(_greet(widget.first));
      return;
    }
    final look = _seats[widget.first].presence.look;
    look.lookAround(
      moves: _lookAroundMoves,
      hold: const Duration(milliseconds: _noticeMs ~/ _lookAroundMoves),
      firstSide: 1,
    );
    _in.forward();
    _at_(_wordsMs, _wordsIn);
    _at_(_sidesMs, () {
      _sidesIn = true;
      _meetSides();
    });
    // Whatever is still to come of it is the first tutor's: not if the
    // learner has gone on to someone else meanwhile.
    void stillFirst(int ms, VoidCallback action) => _at_(ms, () {
      if (!_moved && !_leaving) action();
    });
    stillFirst(_noticeMs, look.notice);
    stillFirst(_expectMs, _seats[widget.first].presence.lipSync.expect);
    stillFirst(_speakMs, () {
      _rested = widget.first;
      unawaited(_greet(widget.first));
    });
  }

  /// Everything in place at once (reduce motion, also if turned on midway).
  void _allInPlace() {
    _in.value = 1;
    _names.value = 1;
    _rest.value = 1;
    for (final seat in _seats) {
      if (_sidesIn) seat.arrival.value = 1;
    }
  }

  /// Loads the greetings of those who are here or next, the middle one first.
  void _preload() {
    for (final i in {_middle, _middle + 1, _middle - 1}) {
      if (i < 0 || i > _last) continue;
      unawaited(_seats[i].player.load(_seats[i].line));
    }
  }

  /// Whether the tutor at [i] is on the page: the one in the middle and those
  /// next to them, so there are never more than three faces. All of them
  /// from the start, unseen (a face only gets ready while it is drawn): made
  /// later, a face's load stalls the page for a moment (0.43 s on the
  /// simulator, debug), and that came in the middle of the opening.
  bool _here(int i) => (i - _middle).abs() <= 1;

  /// The neighbours whose faces can be seen come in from the sides.
  void _meetSides() {
    if (!_sidesIn || !mounted) return;
    for (final (i, seat) in _seats.indexed) {
      if (!_here(i) || seat.arrival.isAnimating || seat.arrival.value == 1) {
        continue;
      }
      if (TutorCharacter.loads && !TutorCharacter.shownAt(seat.presence.face)) {
        continue;
      }
      if (context.reduceMotion || i == _middle) {
        seat.arrival.value = 1;
      } else {
        seat.arrival.forward();
      }
    }
  }

  void _shown(int i) {
    if (!mounted) return;
    if (i == widget.first) _beginIntro();
    _meetSides();
  }

  /// Runs [action] [ms] from now, if the page is still up.
  void _at_(int ms, VoidCallback action) => _timers.add(
    Timer(Duration(milliseconds: ms), () {
      if (mounted) action();
    }),
  );

  // ---- Moving the row -------------------------------------------------------

  double get _step {
    final box = _faceKey.currentContext?.findRenderObject() as RenderBox?;
    final size = box != null && box.hasSize ? box.size : const Size(1, 1);
    return math.max(1, CarouselGeometry.of(size, _page).step);
  }

  void _dragStart(DragStartDetails _) {
    if (_leaving) return;
    _dragging = true;
    _pulled = 0;
    _stir();
    _at.stop();
    _from = _at.value.round().clamp(0, _last);
  }

  /// The learner has moved the row: nobody has to show them that it moves.
  void _stir() {
    _moved = true;
    _nudging = false;
    _lean.stop();
    _nudgeTimer?.cancel();
    _greetTimer?.cancel();
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (!_dragging) return;
    final by = -(details.primaryDelta ?? 0) / _step;
    _pulled += by;
    if (context.reduceMotion) return;
    final to = _at.value + by;
    _rested = null;
    _at.value += to < 0 || to > _last ? by * _give : by;
  }

  void _dragEnd(DragEndDetails details) {
    if (!_dragging) return;
    _dragging = false;
    final speed = -(details.primaryVelocity ?? 0) / _step;
    final int to;
    if (context.reduceMotion) {
      // Nothing moved under the finger: a short swipe is enough.
      final meant = _pulled.abs() > _shortSwipe || speed.abs() > 1;
      to = meant ? _from + (_pulled + speed).sign.toInt() : _from;
    } else {
      // One tutor a swipe.
      to = (_at.value + speed * _throw).round().clamp(_from - 1, _from + 1);
    }
    unawaited(_goTo(to.clamp(0, _last), speed: speed));
  }

  void _dragCancel() {
    if (!_dragging) return;
    _dragging = false;
    unawaited(_goTo(_at.value.round().clamp(0, _last)));
  }

  /// A tap beside the one in the middle brings the neighbour there over.
  void _tapAside(TapUpDetails details) {
    if (_leaving) return;
    final box = _faceKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final at = box.globalToLocal(details.globalPosition);
    if (at.dy < 0 || at.dy > box.size.height) return;
    final to = at.dx < 0
        ? _middle - 1
        : at.dx > box.size.width
        ? _middle + 1
        : _middle;
    if (to != _middle && to >= 0 && to <= _last) _stepTo(to);
  }

  /// One tutor on, from a tap or a screen reader.
  void _stepTo(int i) {
    if (_leaving || i < 0 || i > _last) return;
    _stir();
    unawaited(_goTo(i));
  }

  /// Brings the tutor at [i] to the middle. Done once the row is there, or
  /// has been sent elsewhere.
  Future<void> _goTo(int i, {double speed = 0}) async {
    if (context.reduceMotion) {
      if (i == _middle && _at.value == i) return;
      try {
        await _fade.animateTo(0, duration: _fadeOut).orCancel;
        if (!mounted) return;
        _at.value = i.toDouble();
        await _fade.animateTo(1, duration: _fadeIn).orCancel;
      } on TickerCanceled {
        // Sent on to someone else, or the page is gone.
      }
      return;
    }
    if (_at.value == i) return _onMove();
    final there = Completer<void>();
    _at
        .animateWith(
          SpringSimulation(
            _spring,
            _at.value,
            i.toDouble(),
            speed,
            tolerance: _tolerance,
            snapToEnd: true,
          ),
        )
        .whenCompleteOrCancel(there.complete);
    return there.future;
  }

  void _onMove() {
    final at = _at.value;
    final nearest = at.round().clamp(0, _last);
    final from = _speaker;
    if (from != null && (at - from).abs() > _left) _hush();
    if (nearest != _middle) {
      setState(() {
        _seats[_middle].mood = TutorMood.neutral;
        _middle = nearest;
        _greeted = null;
      });
      _aimAside();
      _seats[nearest].presence.look.notice();
      _preload();
      // (The new neighbour's face is built with this frame.)
      WidgetsBinding.instance.addPostFrameCallback((_) => _meetSides());
    }
    if (!_dragging && !_nudging && _rested != nearest) {
      if ((at - nearest).abs() < _resting) _comeToRest(nearest);
    }
  }

  /// The row has come to rest with the tutor at [i].
  void _comeToRest(int i) {
    _rested = i;
    if (!_introBegun || _leaving) return;
    if (i != _lastRested) {
      _lastRested = i;
      unawaited(HapticFeedback.lightImpact());
    }
    if (_greeted == i || _speaker == i) return;
    _greetTimer?.cancel();
    _greetTimer = Timer(_debounce, () => unawaited(_greet(i)));
  }

  /// The neighbours look at whoever is in the middle, who looks at the
  /// learner.
  void _aimAside() {
    for (final (i, seat) in _seats.indexed) {
      final look = seat.presence.look;
      if (i == _middle) {
        look.release();
      } else {
        look.lookAt(
          Offset(i < _middle ? _toMiddle : -_toMiddle, 0),
          duration: _held,
          headShare: _headToMiddle,
        );
      }
    }
  }

  // ---- Saying hello ---------------------------------------------------------

  /// The tutor at [i] introduces themselves, if they're still in the middle
  /// and the row at rest once their recording is ready.
  Future<void> _greet(int i) async {
    if (!mounted || _leaving) return;
    final seat = _seats[i];
    final line = seat.line;
    final voiced = await seat.player.ready(line);
    if (!mounted || _leaving || _dragging || _rested != i || _middle != i) {
      return;
    }
    seat.player.next();
    seat.player.spoken.start(line);
    setState(() {
      _speaker = i;
      _greeted = i;
      seat.mood = TutorMood.neutral;
    });
    seat.player.say(line, voiced, [
      (at: line.end, run: () => _saidHello(i), sure: true),
    ]);
  }

  /// Through with it (once: the voice and its stall timer may both ask).
  void _saidHello(int i) {
    if (_speaker != i) return;
    setState(() {
      _speaker = null;
      _seats[i].mood = TutorMood.attentive;
    });
    if (_moved ||
        !widget.nudges ||
        widget.arrival != ChoiceArrival.opening ||
        _last == 0 ||
        context.reduceMotion ||
        MediaQuery.accessibleNavigationOf(context)) {
      return;
    }
    _nudgeTimer = Timer(_nudgeAfter, _nudge);
  }

  /// Whoever is speaking fades out: the learner has left them.
  void _hush() {
    final seat = _seats[_speaker!];
    _speaker = null;
    _greeted = null;
    seat.player
      ..next()
      ..stopVoice(fade: true);
  }

  /// The next tutor leans in once and back, the one in the middle glancing
  /// their way first: there is someone else to meet.
  void _nudge() {
    if (!mounted || _moved || _leaving || _nudging) return;
    _nudging = true;
    final i = _middle;
    final way = i < _last ? 1.0 : -1.0;
    _seats[i].presence.look.present(
      Offset(way * _toMiddle, 0),
      dwell: _nudgeGlance,
      browLift: false,
      headShare: _headToMiddle,
    );
    void lean() {
      if (_nudging) _at.value = i + way * _nudgeBy * _leanOut.evaluate(_lean);
    }

    _lean
      ..removeListener(_leaning ?? () {})
      ..addListener(_leaning = lean);
    _lean.forward(from: 0).whenCompleteOrCancel(() => _nudging = false);
  }

  /// The nudge's way out and back.
  late final _lean = AnimationController(vsync: this, duration: _nudgeTime);
  VoidCallback? _leaning;
  static final _leanOut = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.0,
        end: 1.0,
      ).chain(CurveTween(curve: AppMotion.curve)),
      weight: 45,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 0.0,
      ).chain(CurveTween(curve: AppMotion.curve)),
      weight: 55,
    ),
  ]);

  // ---- Leaving --------------------------------------------------------------

  /// The button: whoever is in the middle teaches from now on.
  Future<void> _choose() async {
    if (_leaving) return;
    unawaited(HapticFeedback.mediumImpact());
    final chosen = widget.tutors[_middle];
    if (chosen == widget.current) return _goBack();
    await _clearAway(_middle);
    if (mounted) widget.onChosen(chosen);
  }

  /// Back with whoever teaches already.
  Future<void> _goBack() async {
    final current = widget.current;
    if (current == null || _leaving) return;
    _backing = true;
    await _clearAway(widget.tutors.indexOf(current));
    if (mounted) widget.onBack!();
  }

  /// The page leaves but for the tutor at [i], who comes to the middle if they
  /// aren't there: no voice, no nudge, the others out to the sides, the words
  /// up and away. They go over to the next page as they are.
  Future<void> _clearAway(int i) async {
    _greetTimer?.cancel();
    _nudgeTimer?.cancel();
    _nudging = false;
    _lean.stop();
    if (_speaker != null) _hush();
    final seat = _seats[i];
    setState(() {
      _leaving = true;
      _dragging = false;
      seat.mood = TutorMood.neutral;
      seat.player.spoken.whole(seat.line);
    });
    // Their eyes were on the finger: up to the learner, and they stay.
    seat.presence.look.tapped(duration: _eyesUp);
    final there = _goTo(i);
    if (context.reduceMotion) {
      _leave.value = 1;
    } else {
      try {
        await _leave.forward().orCancel;
      } on TickerCanceled {
        return;
      }
    }
    await there;
    if (!mounted) return;
    _at.value = i.toDouble();
    seat.presence.look
      ..release()
      ..interestIn(null);
    seat.presence.lipSync.stop();
    seat.presence.handedOverMood = seat.mood;
  }

  /// A finger anywhere aims whoever is in the middle, as on the sign-in page.
  void _pointAt(Offset position) {
    if (_leaving) return;
    final box = _faceKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    _seats[_middle].presence.look.pointAt(
      position,
      box.localToGlobal(Offset.zero) & box.size,
      MediaQuery.sizeOf(context),
    );
  }

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _greetTimer?.cancel();
    _nudgeTimer?.cancel();
    _light.dispose();
    for (final seat in _seats) {
      seat.dispose();
      // They live on on the next page: not with their mouth stuck mid-word.
      seat.presence.lipSync.stop();
    }
    _at.dispose();
    _in.dispose();
    _names.dispose();
    _rest.dispose();
    _leave.dispose();
    _fade.dispose();
    _lean.dispose();
    super.dispose();
  }

  // ---- The page -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final page = PopScope(
      canPop: widget.onBack == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_goBack());
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => _pointAt(e.position),
        onPointerMove: (e) => _pointAt(e.position),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          // Screen readers have the row itself to adjust ([_row]).
          excludeFromSemantics: true,
          onHorizontalDragStart: _dragStart,
          onHorizontalDragUpdate: _dragUpdate,
          onHorizontalDragEnd: _dragEnd,
          onHorizontalDragCancel: _dragCancel,
          onTapUp: _tapAside,
          child: TutorStage(
            faceKey: _faceKey,
            bandRises: true,
            top: widget.onBack == null ? null : _backBar(),
            nico: _row(context),
            band: _band(context),
          ),
        ),
      ),
    );
    return page;
  }

  Widget _backBar() => _Leaves(
    leave: _leaveEase,
    child: Rise(
      progress: _restIn,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.sm),
          child: IconButton(
            tooltip: 'Zurück',
            onPressed: _leaving ? null : () => unawaited(_goBack()),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
        ),
      ),
    ),
  );

  /// The tutors, side by side, and the light behind whoever is in the middle.
  Widget _row(BuildContext context) {
    AttributedString place(int i) =>
        german(_seats[i].tutor.placeOf(i + 1, _seats.length));
    final i = _middle;
    return Semantics(
      container: true,
      attributedValue: place(i),
      attributedIncreasedValue: i < _last ? place(i + 1) : null,
      attributedDecreasedValue: i > 0 ? place(i - 1) : null,
      onIncrease: i < _last && !_leaving ? () => _stepTo(i + 1) : null,
      onDecrease: i > 0 && !_leaving ? () => _stepTo(i - 1) : null,
      child: AmbientGlow(
        drift: _light.drift,
        level: _light.level,
        reveal: _glowIn,
        child: Rise(
          progress: _tutorIn,
          rise: 20,
          child: FadeTransition(
            opacity: _fade.drive(Tween(begin: 1 / 255, end: 1.0)),
            child: TutorCarousel(
              at: _at,
              middle: _middle,
              page: _page,
              leaving: _leaveEase,
              arrivals: {
                for (final (i, seat) in _seats.indexed)
                  if (i != widget.first || _sidesIn) i: seat.arrival,
              },
              faces: {
                for (final (i, seat) in _seats.indexed)
                  if (_here(i)) i: _face(i, seat),
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _face(int i, _Seat seat) => TutorCharacter(
    key: seat.presence.face,
    figure: seat.tutor.figure,
    talking: false,
    mood: seat.mood,
    gestures: seat.gestures.stream,
    look: seat.presence.look,
    lipSync: seat.presence.lipSync,
    // The whole page tracks touches, so a face only reacts to taps, and only
    // the one in the middle: a tap on another brings them over.
    onTapReact: i == _middle && !_leaving,
    onShown: () => _shown(i),
    // Login's manner: calm blinks, one gesture at a time.
    calm: true,
    handingOver: _leaving,
    travels: true,
  );

  Widget _band(BuildContext context) => SizedBox.expand(
    child: Padding(
      // As on the sign-in page: the greeting and the name stay where they are
      // when it takes over.
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
      child: Column(
        children: [
          _Leaves(
            leave: _leaveEase,
            leaves: _backing,
            child: Rise(
              progress: _namesIn,
              rise: 8,
              child: _each(
                (seat) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GreetingWord(
                      text: _greetingOf(seat),
                      said: seat.player.spoken.of(seat.line),
                    ),
                    const SizedBox(height: Space.xs),
                    Introduction(
                      name: seat.tutor.name,
                      said: _Further(
                        seat.player.spoken.of(seat.line),
                        _greetingOf(seat).split(' ').length,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _Leaves(
              leave: _leaveEase,
              child: Rise(progress: _restIn, rise: 12, child: _below(context)),
            ),
          ),
        ],
      ),
    ),
  );

  /// "Hallo!", without "Ich bin Nico.".
  String _greetingOf(_Seat seat) =>
      seat.line.text.replaceFirst(' Ich bin ${seat.tutor.name}.', '');

  /// How they teach, where the learner is in the row, and the button: spread
  /// out over the room under the name, and shrunk to it if it must be (large
  /// text on a small phone).
  Widget _below(BuildContext context) => LayoutBuilder(
    builder: (context, room) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: room.maxWidth,
          maxWidth: room.maxWidth,
          minHeight: room.maxHeight,
        ),
        child: IntrinsicHeight(
          child: Column(
            children: [
              const SizedBox(height: Space.md),
              _each((seat) => _Teaches(tutor: seat.tutor)),
              const SizedBox(height: Space.md),
              const Spacer(flex: 2),
              ProgressDots(
                marks: [
                  for (var i = 0; i <= _last; i++)
                    i == _middle ? StepMark.current : StepMark.waiting,
                ],
              ),
              const SizedBox(height: Space.md),
              _ChooseButton(
                tutor: _seats[_middle].tutor,
                stays: widget.tutors[_middle] == widget.current,
                onPressed: _leaving ? null : () => unawaited(_choose()),
              ),
              const Spacer(flex: 3),
              const SizedBox(height: Space.md),
            ],
          ),
        ),
      ),
    ),
  );

  /// [words] of each tutor in one place: those of whoever is in the middle,
  /// giving way to the next one's as the row moves.
  Widget _each(Widget Function(_Seat seat) words) => Stack(
    alignment: Alignment.topCenter,
    clipBehavior: Clip.none,
    children: [
      for (final (i, seat) in _seats.indexed)
        if ((i - _middle).abs() <= 1)
          _GivesWay(
            key: ValueKey(i),
            place: i,
            at: _at,
            fade: _fade,
            speaks: i == _middle,
            child: words(seat),
          ),
    ],
  );
}

/// The light of whoever is in the middle, shared out between two while the row
/// moves: how their voice lights it and how it leans with their eyes, so that
/// at rest it is exactly that tutor's own, as on every other page.
class _SharedLight {
  _SharedLight(this._at, this._tutors) {
    _heard = Listenable.merge([
      _at,
      for (final t in _tutors) ...[t.voiceGlow, t.glowDrift],
    ])..addListener(_mix);
    _mix();
  }

  final Animation<double> _at;
  final List<TutorPresence> _tutors;
  late final Listenable _heard;

  final level = ValueNotifier<double>(0);
  final drift = ValueNotifier<Offset>(Offset.zero);

  void _mix() {
    var voice = 0.0;
    var lean = Offset.zero;
    for (final (i, tutor) in _tutors.indexed) {
      final share = math.max(0.0, 1 - (i - _at.value).abs());
      voice += tutor.voiceGlow.value * share;
      lean += tutor.glowDrift.value * share;
    }
    level.value = voice;
    drift.value = lean;
  }

  void dispose() {
    _heard.removeListener(_mix);
    level.dispose();
    drift.dispose();
  }
}

/// One count, from [_after] on: "Ich bin Emma." starts where the greeting's
/// words end.
class _Further implements ValueListenable<int> {
  const _Further(this._count, this._after);

  final ValueListenable<int> _count;
  final int _after;

  @override
  int get value => math.max(0, _count.value - _after);

  @override
  void addListener(VoidCallback listener) => _count.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _count.removeListener(listener);

  // The same words counted from the same place: a rebuild changes nothing.
  @override
  bool operator ==(Object other) =>
      other is _Further && other._count == _count && other._after == _after;

  @override
  int get hashCode => Object.hash(_count, _after);
}

/// Words that go up and out as the page leaves, unless they stay for the next
/// one ([leaves] false).
class _Leaves extends StatelessWidget {
  const _Leaves({required this.leave, required this.child, this.leaves = true});

  final Animation<double> leave;
  final bool leaves;
  final Widget child;

  @override
  Widget build(BuildContext context) => Rise(
    progress: leaves ? ReverseAnimation(leave) : kAlwaysCompleteAnimation,
    rise: -6,
    child: child,
  );
}

/// A tutor's words while the row moves: gone before the tutor is half way
/// out, so two names are never read over each other.
class _GivesWay extends StatelessWidget {
  const _GivesWay({
    super.key,
    required this.place,
    required this.at,
    required this.fade,
    required this.speaks,
    required this.child,
  });

  final int place;
  final Animation<double> at, fade;

  /// Whether screen readers hear them.
  final bool speaks;
  final Widget child;

  /// They move this much of the way with their tutor.
  static const _drift = 56.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    excluding: !speaks,
    child: AnimatedBuilder(
      animation: Listenable.merge([at, fade]),
      child: child,
      builder: (context, child) {
        final away = place - at.value;
        final ink = (1 - away.abs() * 2.2).clamp(0.0, 1.0) * fade.value;
        return Visibility.maintain(
          visible: ink > 0,
          child: Opacity(
            opacity: ink,
            child: Transform.translate(
              offset: Offset(away * _drift, 0),
              child: child,
            ),
          ),
        );
      },
    ),
  );
}

/// How a tutor teaches, and the same in English: nobody has said yet how much
/// German they read.
class _Teaches extends StatelessWidget {
  const _Teaches({required this.tutor});

  final Tutor tutor;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(
        attributedLabel: german(tutor.teaches),
        excludeSemantics: true,
        child: Text(
          tutor.teaches,
          textAlign: TextAlign.center,
          style: context.text.bodyLarge,
        ),
      ),
      Semantics(
        attributedLabel: english(tutor.teachesEn),
        excludeSemantics: true,
        child: Text(
          tutor.teachesEn,
          textAlign: TextAlign.center,
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ),
    ],
  );
}

/// The page's one button: "Mit Emma lernen", or "Bei Nico bleiben" with
/// whoever teaches already, and the same in English. The app's soft pill
/// (`ContinueButton`); its words change with the tutor in the middle.
class _ChooseButton extends StatelessWidget {
  const _ChooseButton({
    required this.tutor,
    required this.stays,
    required this.onPressed,
  });

  final Tutor tutor;
  final bool stays;
  final VoidCallback? onPressed;

  static const _height = 56.0;

  @override
  Widget build(BuildContext context) {
    final text = stays ? tutor.stayWith : tutor.learnWith;
    final hint = stays ? tutor.stayWithEn : tutor.learnWithEn;
    final ink = context.colors.onPrimaryContainer;
    final words = Column(
      key: ValueKey(text),
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text, maxLines: 1),
        Text(
          hint,
          maxLines: 1,
          style: context.text.bodySmall?.copyWith(
            fontSize: 12,
            height: 1.25,
            color: ink,
          ),
        ),
      ],
    );
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: context.colors.primaryContainer,
        foregroundColor: ink,
        // Leaving, it goes as it is.
        disabledBackgroundColor: context.colors.primaryContainer,
        disabledForegroundColor: ink,
        elevation: 0,
        minimumSize: const Size(0, _height),
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      ),
      child: Semantics(
        attributedLabel: german(text) + english(', $hint'),
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.md,
          children: [
            if (context.reduceMotion)
              words
            else
              // (Changing size with reduce motion, it would lay itself out
              // again in the middle of its own layout.)
              AnimatedSize(
                duration: AppMotion.standard,
                curve: AppMotion.curve,
                child: AnimatedSwitcher(
                  duration: AppMotion.standard,
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      for (final gone in previous) Positioned(child: gone),
                      ?current,
                    ],
                  ),
                  child: words,
                ),
              ),
            const Icon(Icons.arrow_forward_rounded, size: 20),
          ],
        ),
      ),
    );
  }
}
