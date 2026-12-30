import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:rive/rive.dart';

import '../theme/theme_context.dart';
import '../tutors/tutor_figure.dart';
import 'tutor_follow.dart';
import 'tutor_life.dart';
import 'tutor_lip_sync.dart';
import 'tutor_look.dart';
import 'tutor_mouth.dart';

export 'tutor_lip_sync.dart'
    show TutorLipSync, TutorViseme, VisemeSpan, germanVisemes, visemesForSound;
export 'tutor_look.dart' show TutorLook, TutorLookSource;

enum TutorMood {
  neutral,
  attentive,
  thinking,
  happy,
  encouraging,
  explaining,
  reassuring,
  asking,
  delighted,
  amused,
  proud,
  greeting,

  /// Meeting someone for the first time (the sign-in screen), set the moment
  /// the face notices them: a brow flash, a smile that grows, "Hal-lo!",
  /// then the smile settles slowly back to rest behind a relaxed blink. A
  /// 4.6 s one-shot that ends on the neutral pose, so returning to
  /// [neutral] afterwards changes nothing on screen.
  hello,

  /// Welcoming a learner who just signed in: delighted's eyes, brows and
  /// head, but the lips stay closed in a smile (no open grin). The corners
  /// sit exactly where the lip-sync `wide` shape puts them, so a welcome
  /// spoken into that shape hands the mouth over without a jump, and
  /// returning to [neutral] only relaxes the corners.
  welcome,
}

enum TutorGesture {
  nod,
  browFlash,
  wink,
  doubleBlink,
  bounce,
  tilt,

  /// One natural blink, e.g. with a large gaze shift (people blink as their
  /// eyes and head turn far). Restarts the idle blink pattern.
  blink,

  /// A partial blink: the upper lids come half way down and back (0.25 s),
  /// as people now and then blink. Some of the random blinks are these.
  halfBlink,

  /// His nostrils widen a touch and relax (0.35 s), as with a breath in
  /// before he speaks, or on a word he leans on. Too small to be seen as a
  /// gesture; it plays under any other.
  flare,
}

class TutorCharacter extends StatefulWidget {
  const TutorCharacter({
    super.key,
    required this.talking,
    this.figure = TutorFigure.nico,
    this.mood = TutorMood.neutral,
    this.gestures,
    this.lipSync,
    this.look,
    this.followTouch = false,
    this.onTapReact = false,
    this.onShown,
    this.calm = false,
    this.handingOver = false,
    this.travels = false,
  });

  /// Login and intro's manner (the user's brief, 2026-12-08), for the
  /// sign-in and onboarding pages; the tutor and Lesson pages keep the
  /// lesson's. His eyes stay open almost all the time: single blinks only
  /// ([TutorBlinks.calm]: every 3 to 6 s at random, never two within
  /// [TutorBlinks.calmSpacing]), none while he speaks but the one a page
  /// sends at a pause in his line, none while a gesture plays, and a blink
  /// with a big eye jump only 3 s or more after the last. One gesture at a
  /// time, and none of those the Lesson screen's demo doesn't make there:
  /// no wink, double or partial blink, no nostril flare ([GestureTurns]). A
  /// tap on his face gets a brow flash or a nod, in turn, not while he
  /// speaks.
  final bool calm;

  /// The page is handing him to the next one (its words leaving): with
  /// [calm], blinks wait, so none lands on the switch; one owed comes a
  /// moment after the next page has him ([TutorBlinks.afterHandOver]). The
  /// onboarding sets it after its closing line (2026-12-08).
  final bool handingOver;

  /// The page moves and scales him (the carousel): his picture is drawn at
  /// the size he's laid out at and only scaled on screen. Otherwise Rive
  /// makes it anew for every size he passes through.
  final bool travels;

  /// Checks only: what the face does, as it does it ("mood asking", "fire
  /// nod", "skip wink (calm)", "blink random", "idle shift"…).
  @visibleForTesting
  static void Function(String event)? debugFaceLog;

  /// The Rive artboard's size: the face is drawn to fit its box at this
  /// aspect, centred (`Fit.contain`).
  static const artboard = Size(400, 584);

  /// Whether faces load here at all: not where Rive can't run (widget
  /// tests), so nothing there waits for one.
  static bool get loads => debugLoads ?? RiveNative.isInitialized;

  /// Tests set this to have pages behave as if faces loaded ([loads]).
  @visibleForTesting
  static bool? debugLoads;

  /// How long a face that has loaded is drawn before it counts as shown
  /// ([onShown]). The first time, its drawing takes a moment: on a cold
  /// start the app stalled for up to 0.33 s, or the face came 0.2 s late
  /// (iPhone 17 Pro Max simulator, debug build, 2026-12-02).
  static const shownAfter = Duration(milliseconds: 300);

  /// Whether the face behind [face] (the `key` of a [TutorCharacter]) is
  /// shown ([onShown]).
  static bool shownAt(GlobalKey face) {
    final state = face.currentState;
    return state is _TutorCharacterState && state._shown;
  }

  final bool talking;

  /// Whose face it is. The same one for the face's whole life: another tutor
  /// is another face, with a key of its own (`TutorPresence`).
  final TutorFigure figure;
  final TutorMood mood;
  final Stream<TutorGesture>? gestures;

  /// Live mouth shape and openness (Phase 3). Null keeps the mood's own mouth.
  final TutorLipSync? lipSync;

  /// Head turn (Phase 5): idle glances, touch, device tilt and UI events.
  /// Null keeps the head facing forward.
  final TutorLook? look;

  /// Turn toward taps and drags on the face. Needs [look].
  final bool followTouch;

  /// React to a tap on the face with a friendly gesture (brow flash, wink,
  /// nod in turn; an ear wiggles), at most every 3 s and never while
  /// talking. Needs [followTouch].
  final bool onTapReact;

  /// Called once the face has loaded and been drawn for [shownAfter], so
  /// it shows as it should from now on: for a page whose first moments with
  /// him shouldn't pass before he can be seen. Only a face that is drawn
  /// gets there: one under an opacity of 0 isn't, so such a page lets it be
  /// drawn unseen (an opacity just above 0) until then. Not called again for
  /// a face that moves to another page as it is (`TutorPresence`): see
  /// [shownAt].
  final VoidCallback? onShown;

  @override
  State<TutorCharacter> createState() => _TutorCharacterState();
}

class _TutorCharacterState extends State<TutorCharacter>
    with SingleTickerProviderStateMixin {
  static const _artboard = ArtboardNamed('Character ');
  static const _stateMachine = StateMachineNamed('State Machine 1');

  static const _settleSeconds = 10.0;

  late final FileLoader _loader = FileLoader.fromAsset(
    widget.figure.asset,
    riveFactory: Factory.rive,
  );

  RiveWidgetController? _controller;

  /// How much wider the drawing is than the face's box, on each side, in
  /// points ([TutorFigure.beside]).
  double _room = 0;
  ViewModelInstanceBoolean? _isTalking;
  ViewModelInstanceEnum? _mood;
  ViewModelInstanceEnum? _viseme;
  ViewModelInstanceNumber? _lookX;
  ViewModelInstanceNumber? _lookY;
  ViewModelInstanceNumber? _gazeX;
  ViewModelInstanceNumber? _gazeY;
  ViewModelInstanceBoolean? _appBlinks;

  // The flex mouth: the one mouth he speaks with, moved by three numbers.
  ViewModelInstanceNumber? _jawOpen;
  ViewModelInstanceNumber? _lipShape;
  ViewModelInstanceNumber? _lipRelax;
  final _flex = FlexMouth();
  bool _motion = true;

  final _blinks = TutorBlinks();
  final _idle = TutorIdle();

  /// The eyes' small dip with a nod; the gestures a mood makes by itself
  /// (Proud's and Reassuring's nods, Asking's tilt), which one sent with it
  /// would stack on; Reassuring's lids, a touch lower.
  final _nodGaze = NodGaze();
  final _moodGestures = MoodGestures();
  final _moodLids = MoodLids();

  final _tap = TutorTapReaction();

  // His hair and shoulders, which come after the head (wherever it is, from
  // the file's `Turn` node), and an ear that was tapped. Older assets have
  // none of these.
  Component? _turn;
  ViewModelInstanceNumber? _hairX;
  ViewModelInstanceNumber? _hairY;
  ViewModelInstanceNumber? _shoulderL;
  ViewModelInstanceNumber? _shoulderR;
  ViewModelInstanceNumber? _earL;
  ViewModelInstanceNumber? _earR;
  final _follow = HeadFollow();
  final _ears = EarWiggle();

  /// Where his head is drawn now.
  HeadPose get _head {
    final m = _turn?.worldTransform;
    return m == null
        ? HeadPose.rest
        : HeadPose(m[0], m[1], m[2], m[3], m[4], m[5]);
  }

  // The face's own clock (the look's frames), for [calm]'s turns and holds.
  Duration _clock = Duration.zero;
  late final _turns = GestureTurns(() => _clock);
  final _voice = VoiceActivity();
  int _shifts = 0;

  /// The mood his face shows: [TutorCharacter.mood], except that, calm,
  /// Proud's own sequence (its eyes closing and opening again) plays out
  /// before he takes on the next ([_moodDeferred]): left while its lids are
  /// closed, they would blend away half transparent.
  late TutorMood _moodOnFace = widget.mood;
  bool _moodDeferred = false;

  static void _debug(String event) => TutorCharacter.debugFaceLog?.call(event);

  /// Whether he speaks now, as far as his face goes ([VoiceActivity]).
  bool get _speaking {
    final lips = widget.lipSync;
    return lips != null && _voice.speaking(lips);
  }

  /// Calm: whether a gesture plays now, his own or a mood's own nod
  /// (Proud's, Reassuring's).
  bool get _gesturing => _turns.busy || _moodGestures.skips(TutorGesture.nod);

  // Drawn for [TutorCharacter.shownAfter] since it loaded ([_noteDrawn]).
  bool _shown = false;
  Stopwatch? _drawing;
  int _drawnFrames = 0;

  /// Share of the gaze range left by moods whose own pose moves the irises
  /// (Rive: up to 3 px up, 4.5 px aside, 4 px down with the lids following;
  /// the moods use up to 2.8 / 4, never down). They don't look down: their
  /// irises sit higher, so the following lids would cover too much of them.
  static const _eyeBudget = {
    TutorMood.thinking: (x: 0.3, up: 0.1, down: 0.0),
    TutorMood.explaining: (x: 0.4, up: 0.6, down: 0.0),
    TutorMood.asking: (x: 1.0, up: 0.65, down: 0.0),
    TutorMood.amused: (x: 0.5, up: 0.65, down: 0.0),
  };
  late final Ticker _lookTicker = createTicker(_tickLook);
  Duration _lastTick = Duration.zero;
  Map<TutorGesture, ViewModelInstanceTrigger?> _triggers = const {};
  StreamSubscription<TutorGesture>? _gestureSubscription;
  StreamSubscription<void>? _cueSubscription;

  /// "Look at this" ([TutorLook.present]) starts with a brow lift.
  void _listenCues() {
    _cueSubscription?.cancel();
    _cueSubscription = widget.look?.cues.listen(
      (_) => _play(TutorGesture.browFlash),
    );
  }

  @override
  void initState() {
    super.initState();
    _blinks.calm = widget.calm;
    _moodGestures.moodChanged(widget.mood);
    _moodLids.moodChanged(widget.mood);
    _gestureSubscription = widget.gestures?.listen(_play);
    widget.lipSync?.addListener(_syncLipSync);
    _listenCues();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = !context.reduceMotion;
    _syncMotion();
  }

  @override
  void didUpdateWidget(TutorCharacter oldWidget) {
    super.didUpdateWidget(oldWidget);
    assert(
      widget.figure == oldWidget.figure,
      'A face stays the same tutor: give another one its own key.',
    );
    // Another page has him (TutorPresence): its manner from now on.
    if (widget.calm != oldWidget.calm) _blinks.calm = widget.calm;
    if (widget.gestures != oldWidget.gestures) {
      _gestureSubscription?.cancel();
      _gestureSubscription = widget.gestures?.listen(_play);
    }
    if (widget.lipSync != oldWidget.lipSync) {
      oldWidget.lipSync?.removeListener(_syncLipSync);
      widget.lipSync?.addListener(_syncLipSync);
    }
    if (widget.look != oldWidget.look) {
      oldWidget.look?.reset();
      _listenCues();
      _syncLookTicker();
    }
    if (widget.mood != oldWidget.mood) {
      if (widget.calm &&
          _moodOnFace == TutorMood.proud &&
          _moodGestures.ownSequence &&
          !context.reduceMotion) {
        // Proud's eyes are closing or closed: the next mood waits for them.
        _moodDeferred = true;
      } else {
        _takeOn(widget.mood);
      }
    }
    _sync();
  }

  /// His face takes on [mood].
  void _takeOn(TutorMood mood) {
    _moodDeferred = false;
    final was = _moodOnFace;
    if (mood == was) return;
    _moodOnFace = mood;
    _blinks.took(mood);
    _moodGestures.moodChanged(mood);
    _moodLids.moodChanged(mood);
    _flex.moodChanged(was, mood);
    // A settled face (no look ticker) still shows the mood's lids.
    if (!_lookTicker.isActive) _writeLook(0, 0);
  }

  void _onLoaded(RiveLoaded state) {
    final vmi = state.viewModelInstance;
    _controller = state.controller;
    _isTalking = vmi?.boolean('isTalking');
    _mood = vmi?.enumerator('mood');
    _viseme = vmi?.enumerator('viseme');
    _lookX = vmi?.number('lookX');
    _lookY = vmi?.number('lookY');
    _gazeX = vmi?.number('gazeX');
    _gazeY = vmi?.number('gazeY');
    _appBlinks = vmi?.boolean('appBlinks');
    _jawOpen = vmi?.number('jawOpen');
    _lipShape = vmi?.number('lipShape');
    _lipRelax = vmi?.number('lipRelax');
    _hairX = vmi?.number('hairX');
    _hairY = vmi?.number('hairY');
    _shoulderL = vmi?.number('shoulderL');
    _shoulderR = vmi?.number('shoulderR');
    _earL = vmi?.number('earL');
    _earR = vmi?.number('earR');
    _turn?.dispose();
    _turn = state.controller.artboard.component('Turn');
    _follow.reset();
    final controller = state.controller;
    if (controller is _FaceController) controller.onFrame = _onFrame;
    _triggers = {
      for (final gesture in TutorGesture.values)
        gesture: vmi?.trigger(gesture.name),
    };
    assert(
      _isTalking != null,
      'The Rive file has no "isTalking" view model property.',
    );
    assert(_mood != null, 'The Rive file has no "mood" view model property.');
    assert(
      _viseme != null &&
          _jawOpen != null &&
          _lipShape != null &&
          _lipRelax != null,
      'The Rive file has no flex mouth ("viseme", "jawOpen", "lipShape", '
      '"lipRelax").',
    );
    assert(
      !_triggers.containsValue(null),
      'The Rive file is missing a gesture trigger.',
    );
    assert(
      _lookX != null && _lookY != null,
      'The Rive file has no Phase 5 "lookX" / "lookY" property.',
    );
    _sync();
    _syncMotion();
  }

  /// Eases the head turn every frame while a [TutorLook] is attached and
  /// motion is allowed; stops when it has settled.
  void _syncLookTicker() {
    // Only once the face has loaded: without it there's nothing to turn,
    // and an endless ticker would keep tests from settling.
    final run =
        widget.look != null && _controller != null && !context.reduceMotion;
    if (run && !_lookTicker.isActive) {
      _lastTick = Duration.zero;
      _lookTicker.start();
    } else if (!run && _lookTicker.isActive) {
      _lookTicker.stop();
      _nodGaze.reset();
    }
    // The Rive file blinks only while nothing here does.
    if (_appBlinks?.value != run) _appBlinks?.value = run;
    if (!run) _writeLook(0, 0);
  }

  void _tickLook(Duration elapsed) {
    final look = widget.look;
    if (look == null) return;
    final dt = elapsed - _lastTick;
    _lastTick = elapsed;
    _clock += dt;
    _voice.advance(dt);
    // Proud's own sequence is over: the mood asked for in it comes now.
    if (_moodDeferred && !_moodGestures.ownSequence) {
      _takeOn(widget.mood);
      _sync();
    }
    look.advance(dt);
    _blinkOnGlance(look.target);
    // Never quite still: a slow sway of his head and small shifts of his
    // eyes, on top of wherever the look has them. Listening (attentive), his
    // gaze stays on the learner; calm (login and intro), the small shifts go
    // on in it too, as the brief asks of every moment between gestures.
    _idle.advance(
      dt,
      eyesFree:
          !look.aimed && (widget.calm || _moodOnFace != TutorMood.attentive),
      interest: look.interest,
    );
    if (_idle.shifts != _shifts) {
      _shifts = _idle.shifts;
      _debug('idle shift');
    }
    _nodGaze.advance(dt);
    _writeLook(
      (look.x + _idle.sway).clamp(-1.0, 1.0),
      look.y,
      look.eyeX + _idle.eyes.dx,
      look.eyeY + _idle.eyes.dy + _nodGaze.dy,
    );
    _tickLife(dt);
  }

  /// Random blinks.
  void _tickLife(Duration dt) {
    final calm = widget.calm;
    // Calm: Proud's own closing of the eyes counts as a blink, so the next
    // comes a while after they open again.
    if (calm && _moodGestures.ownSequence) _blinks.played();
    final blink = _blinks.advance(
      dt,
      talking: widget.talking,
      hold:
          _blinksItself ||
          (calm && (_speaking || _gesturing || widget.handingOver)),
    );
    // Older assets have no "appBlinks": there the Rive pattern blinks.
    if (blink != null && _appBlinks != null) {
      // (an asset without the partial blink blinks fully instead)
      final gesture = blink.twice
          ? TutorGesture.doubleBlink
          : blink.half && _triggers[TutorGesture.halfBlink] != null
          ? TutorGesture.halfBlink
          : TutorGesture.blink;
      _debug('blink random ${gesture.name}');
      _triggers[gesture]?.trigger();
    }
  }

  /// People blink as their eyes jump far: a jump of the eyes' target this
  /// big (share of the gaze's range) brings a blink with it, unless one was
  /// played in the last [_glanceBlinkGap] (a page that blinks with its own
  /// glance, as the sign-in and onboarding do, keeps its one blink). Calm:
  /// not while he speaks or a gesture plays, and not within
  /// [TutorBlinks.calmCatchUp] of the last.
  static const _glanceBlinkJump = 0.6;
  static const _glanceBlinkGap = Duration(milliseconds: 1500);
  Offset _eyeTarget = Offset.zero;

  void _blinkOnGlance(Offset target) {
    final jump = (target - _eyeTarget).distance;
    _eyeTarget = target;
    if (jump < _glanceBlinkJump || _appBlinks == null) return;
    if (_blinksItself) return;
    if (widget.calm) {
      if (_speaking || _gesturing || widget.handingOver) return;
      if (_blinks.sinceLast < TutorBlinks.calmCatchUp) return;
      // Not for a finger: a tap's own gesture comes a moment later.
      if (widget.look?.activeSource == TutorLookSource.touch) return;
    } else if (_blinks.sinceLast < _glanceBlinkGap) {
      return;
    }
    _fire(TutorGesture.blink, from: 'glance');
  }

  /// Whether the mood's own pose closes the eyes now: a random blink on top
  /// would stutter. Proud only while its own sequence plays (its eyes close
  /// and open in it), then it blinks as usual; Thinking keeps its eyes open
  /// and blinks as usual (2026-12-08).
  bool get _blinksItself => switch (_moodOnFace) {
    TutorMood.proud => _moodGestures.ownSequence,
    TutorMood.delighted ||
    TutorMood.amused ||
    TutorMood.greeting ||
    TutorMood.hello => true,
    _ => false,
  };

  void _writeLook(double x, double y, [double? eyeX, double? eyeY]) {
    if (_lookX?.value != x) _lookX?.value = x;
    if (_lookY?.value != y) _lookY?.value = y;
    // Older assets have no gaze inputs; the eyes then just stay put.
    // Moods that already move the eyes leave less room, so the two never
    // stack into an iris cut at the corner or rolled under the lid.
    final budget = _eyeBudget[_moodOnFace] ?? (x: 1.0, up: 1.0, down: 1.0);
    final ex = (eyeX ?? x).clamp(-budget.x, budget.x);
    // The mood's own lids (Reassuring's, a touch lower) come on top, eased
    // with the face; a settled face (no look ticker) shows them at once.
    final lids = _lookTicker.isActive ? _moodLids.dy : _moodLids.target;
    final ey = (eyeY ?? y).clamp(-budget.down, budget.up) + lids;
    if (_gazeX?.value != ex) _gazeX?.value = ex;
    if (_gazeY?.value != ey) _gazeY?.value = ey;
  }

  void _onPointerDown(PointerDownEvent e, Size size) {
    final look = widget.look;
    if (look == null) return;
    _tap.down(e.localPosition, DateTime.now());
    if (widget.followTouch) look.touch(e.localPosition, size);
  }

  void _onPointerMove(PointerMoveEvent e, Size size) {
    if (widget.followTouch) widget.look?.touch(e.localPosition, size);
  }

  void _onPointerUp(PointerUpEvent e, Size size) {
    if (!widget.onTapReact || widget.look == null) return;
    final ear = _earAt(e.localPosition, size);
    final gesture = _tap.up(
      e.localPosition,
      DateTime.now(),
      talking: widget.talking || (widget.calm && _speaking),
      calm: widget.calm,
      ear: ear != null,
    );
    if (gesture == null) return;
    // Calm: a reaction waits its turn, 1.5 s after the last gesture began.
    if (widget.calm && (!_turns.allowsReaction(gesture) || _gesturing)) {
      _debug('skip ${gesture.name} (face tap, too soon)');
      return;
    }
    if (ear != null && !context.reduceMotion) {
      _debug('ear ${ear.name}');
      _ears.start(ear);
      _controller?.scheduleRepaint();
    }
    _play(gesture);
  }

  /// The ear under a finger at [position] in the face's box of [size], or
  /// null: also where the file has no ears that move.
  TutorEar? _earAt(Offset position, Size size) {
    if (_earL == null || _earR == null || size.isEmpty) return null;
    const art = TutorCharacter.artboard;
    final scale = math.min(size.width / art.width, size.height / art.height);
    final corner = size.center(Offset.zero) - art.center(Offset.zero) * scale;
    return EarWiggle.at((position - corner) / scale, _head);
  }

  void _sync() {
    final mood = _moodOnFace.name;
    if (_mood != null && _mood?.value != mood) _debug('mood $mood');
    final changed = _isTalking?.value != widget.talking || _mood?.value != mood;
    _isTalking?.value = widget.talking;
    _mood?.value = mood;
    final lipChanged = _applyLipSync();
    // A grin that begins comes by way of the smile with teeth: that picture
    // goes out with the mood, so the two arrive in the same frame.
    if (_motion && widget.lipSync != null && _flex.showing) {
      _writeMouth();
      _controller?.scheduleRepaint();
    }
    if ((changed || lipChanged) && context.reduceMotion) _settle();
  }

  void _syncLipSync() {
    if (!mounted) return;
    final lips = widget.lipSync;
    if (lips != null) _voice.changed(lips);
    if (_applyLipSync() && context.reduceMotion) _settle();
  }

  /// Brings the mouth up to date with the lip sync; returns whether anything
  /// written to Rive changed. With motion on, the frame hook moves the mouth
  /// ([_onFrame]). With reduce motion on, live loudness would be continuous
  /// motion: only a held pose (a drill's rounded mouth) shows, at once and
  /// still.
  bool _applyLipSync() {
    final lipSync = widget.lipSync;
    if (lipSync != null && _motion) {
      // A face at rest may not be drawn every frame: wake it for his first
      // sound, or for a voice that is about to come.
      if (lipSync.viseme != TutorViseme.rest || lipSync.expected) {
        _controller?.scheduleRepaint();
      }
      return false;
    }
    if (lipSync == null) {
      _flex.reset();
    } else {
      _flex.hold(lipSync);
    }
    return _writeMouth();
  }

  /// Writes the mouth to Rive (which picture, and the three numbers);
  /// returns whether anything changed.
  bool _writeMouth() {
    final viseme = _flex.visemeName;
    final changed =
        _viseme?.value != viseme ||
        _jawOpen?.value != _flex.jawOpen ||
        _lipShape?.value != _flex.lipShape ||
        _lipRelax?.value != _flex.lipRelax;
    if (_viseme?.value != viseme) _viseme?.value = viseme;
    if (_jawOpen?.value != _flex.jawOpen) _jawOpen?.value = _flex.jawOpen;
    if (_lipShape?.value != _flex.lipShape) _lipShape?.value = _flex.lipShape;
    if (_lipRelax?.value != _flex.lipRelax) _lipRelax?.value = _flex.lipRelax;
    return changed;
  }

  /// Once per drawn frame, before the face advances: moves the flex mouth
  /// on by the frame's [seconds] and writes it. Returns whether it is
  /// showing, so the face keeps being drawn.
  bool _onFrame(double seconds) {
    if (!mounted) return false;
    _noteDrawn();
    // The mood's own nod and lids run on the face's frames, as the Rive file
    // plays them.
    final frame = Duration(microseconds: (seconds * 1e6).round());
    _moodGestures.advance(frame);
    _moodLids.advance(frame);
    _tickFollow(seconds);
    final lipSync = widget.lipSync;
    if (lipSync == null || !_motion) return false;
    _flex.advance(seconds, lipSync, _moodOnFace);
    _writeMouth();
    return _flex.showing;
  }

  /// His hair, shoulders and ears for this frame, from where the head was
  /// drawn in the last one. With reduce motion they rest.
  void _tickFollow(double seconds) {
    if (_motion) {
      if (_turn != null) _follow.advance(seconds, _head);
      _ears.advance(seconds);
    } else {
      _follow.reset();
      _ears.reset();
    }
    void write(ViewModelInstanceNumber? number, double value) {
      if (number != null && number.value != value) number.value = value;
    }

    write(_hairX, _follow.hairX);
    write(_hairY, _follow.hairY);
    write(_shoulderL, _follow.shoulderL);
    write(_shoulderR, _follow.shoulderR);
    write(_earL, _ears.left);
    write(_earR, _ears.right);
  }

  /// Counts the frames the face is drawn in, from the first: once it has
  /// been drawn for [TutorCharacter.shownAfter] (and in a few frames), it is
  /// shown. Called as the face paints, so the page hears of it after the
  /// frame.
  void _noteDrawn() {
    if (_shown) return;
    final drawing = _drawing ??= Stopwatch()..start();
    if (++_drawnFrames < 3 || drawing.elapsed < TutorCharacter.shownAfter) {
      return;
    }
    _shown = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onShown?.call();
    });
  }

  void _play(TutorGesture gesture) {
    if (!mounted || context.reduceMotion) return;
    if (gesture == TutorGesture.nod || gesture == TutorGesture.tilt) {
      // A mood set in the same moment (Proud with a lesson's `correct`,
      // Asking with a question's tilt) reaches the face only with this
      // frame's rebuild: decide after it, as the mood may make the gesture
      // itself ([MoodGestures]).
      SchedulerBinding.instance
        ..addPostFrameCallback((_) => _fire(gesture))
        ..ensureVisualUpdate();
      return;
    }
    _fire(gesture);
  }

  /// Plays [gesture] now, unless something keeps it back. [from] says who
  /// sent a blink, for checks.
  void _fire(TutorGesture gesture, {String from = 'sent'}) {
    if (!mounted || context.reduceMotion) return;
    // Proud and Reassuring nod by themselves, Asking tilts its head: one sent
    // with them would stack on theirs (the user's choice for Proud,
    // 2026-12-04).
    if (_moodGestures.skips(gesture)) {
      _debug('skip ${gesture.name} (the mood makes it)');
      return;
    }
    if (widget.calm) {
      if (GestureTurns.banned.contains(gesture)) {
        _debug('skip ${gesture.name} (not in login or intro)');
        return;
      }
      // A blink at a pause in his line: not right after another, not in a
      // gesture, not while the mood closes the eyes itself.
      if (gesture == TutorGesture.blink &&
          (_blinks.sinceLast < TutorBlinks.calmSpacing ||
              _gesturing ||
              _blinksItself ||
              widget.handingOver)) {
        _debug('skip blink $from (${_gesturing ? 'gesture' : 'too soon'})');
        return;
      }
      // One at a time: also not in a mood's own nod (Proud's, Reassuring's).
      if (!_turns.allows(gesture) ||
          (GestureTurns.moves(gesture) &&
              _moodGestures.skips(TutorGesture.nod))) {
        _debug('skip ${gesture.name} (one at a time)');
        return;
      }
    }
    if (gesture
        case TutorGesture.blink ||
            TutorGesture.halfBlink ||
            TutorGesture.doubleBlink ||
            TutorGesture.wink) {
      _blinks.played();
    }
    final trigger = _triggers[gesture];
    if (trigger == null) return;
    trigger.trigger();
    _turns.played(gesture);
    _debug(
      gesture == TutorGesture.blink ? 'blink $from' : 'fire ${gesture.name}',
    );
    if (gesture == TutorGesture.nod) _nodGaze.start();
  }

  void _syncMotion() {
    _syncLookTicker();
    final controller = _controller;
    if (controller == null) return;
    final active = !context.reduceMotion;
    if (controller.active == active) return;
    controller.active = active;
    _applyLipSync();
    if (!active) {
      // The hair and shoulders rest before the face is held still.
      _tickFollow(0);
      _settle();
    }
  }

  void _settle() {
    final controller = _controller;
    if (controller == null) return;
    // A value just written to the view model reaches the state machine's
    // conditions on an advance, and the transition it takes starts on the
    // next: a second jump lets a mood or a mouth that has just changed finish
    // its blend (2026-12-08: with one, a settled face kept the mood before).
    // Every loop in the file is at rest at 20 s as at 10 s.
    controller.stateMachine
      ..advanceAndApply(0)
      ..advanceAndApply(_settleSeconds)
      ..advanceAndApply(_settleSeconds);
    controller.scheduleRepaint();
  }

  @override
  void dispose() {
    _gestureSubscription?.cancel();
    _cueSubscription?.cancel();
    widget.lipSync?.removeListener(_syncLipSync);
    _lookTicker.dispose();
    _turn?.dispose();
    _loader.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!RiveNative.isInitialized) return const SizedBox.expand();

    final face = RiveWidgetBuilder(
      fileLoader: _loader,
      controller: (file) => _FaceController(
        file,
        room: () => _room,
        artboardSelector: _artboard,
        stateMachineSelector: _stateMachine,
      ),
      dataBind: DataBind.auto(),
      onLoaded: _onLoaded,
      builder: (context, state) => switch (state) {
        RiveLoaded(:final controller) => RiveWidget(
          controller: controller,
          fit: Fit.contain,
          renderResolution: widget.travels
              ? const RenderResolution.layout()
              : null,
        ),
        RiveLoading() || RiveFailed() => const SizedBox.expand(),
      },
    );

    // The same tree around the face whatever the flags, so changing them
    // never rebuilds the face itself (it would reload and lose its
    // expression), e.g. when another page takes it over (TutorPresence).
    // Without a look, or with neither flag, the handlers do nothing.
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) => _placed(
          constraints.biggest,
          Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) => _onPointerDown(e, constraints.biggest),
            onPointerUp: (e) => _onPointerUp(e, constraints.biggest),
            onPointerMove: (e) => _onPointerMove(e, constraints.biggest),
            child: _withRoom(context, constraints.biggest, face),
          ),
        ),
      ),
    );
  }

  /// [face] in a box of [size], drawn past its sides, too, if its
  /// [TutorFigure] reaches out there. For all else it is as big as its box:
  /// where it stands, how big it is drawn, and what a touch hits.
  Widget _withRoom(BuildContext context, Size size, Widget face) {
    final figure = widget.figure;
    if (figure.beside == 0) return face;
    _room = figure.roomIn(
      size,
      TutorCharacter.artboard,
      MediaQuery.devicePixelRatioOf(context),
    );
    final width = size.width + 2 * _room;
    return OverflowBox(minWidth: width, maxWidth: width, child: face);
  }

  /// [face] where and as big as its [TutorFigure] says in a box of [size]
  /// (touches with it, so its ears stay where they're drawn); as it is for a
  /// figure drawn to fit.
  Widget _placed(Size size, Widget face) {
    final figure = widget.figure;
    if (figure.asDrawn) return face;
    const art = TutorCharacter.artboard;
    final unit = math.min(size.width / art.width, size.height / art.height);
    return Transform.translate(
      offset: figure.offset * unit,
      child: Transform.scale(scale: figure.scale, child: face),
    );
  }
}

final class _FaceController extends RiveWidgetController {
  _FaceController(
    super.file, {
    required this.room,
    super.artboardSelector,
    super.stateMachineSelector,
  });

  /// How much of what is drawn is room beside the face's box, on each side,
  /// in points.
  final double Function() room;

  /// Called once per drawn frame with the frame's seconds, before the face
  /// advances; returns whether it wants the next frame drawn too.
  bool Function(double seconds)? onFrame;

  @override
  bool advance(double elapsedSeconds) {
    final seconds = active ? elapsedSeconds : 0.0;
    final more = onFrame?.call(seconds) ?? false;
    return super.advance(seconds) || (more && active);
  }

  /// The artboard is fitted in the face's box, as without the [room] beside it.
  @override
  void paint(Renderer renderer, Size size, double paintPixelRatio) {
    final room = this.room();
    if (room == 0) return super.paint(renderer, size, paintPixelRatio);
    renderer
      ..save()
      ..translate(room, 0);
    super.paint(
      renderer,
      Size(size.width - 2 * room, size.height),
      paintPixelRatio,
    );
    renderer.restore();
  }
}

/// Decides whether a pointer-up is a tap that earns a gesture (Phase 5b,
/// after the 2.5D example's tap listener): short and nearly still, at most
/// one every [throttle], never while talking. Gestures take turns.
class TutorTapReaction {
  static const gestures = [
    TutorGesture.browFlash,
    TutorGesture.wink,
    TutorGesture.nod,
  ];

  /// Login and intro's: no wink (the user's brief, 2026-12-08).
  static const calmGestures = [TutorGesture.browFlash, TutorGesture.nod];
  static const throttle = Duration(seconds: 3);
  static const maxTapTime = Duration(milliseconds: 250);
  static const maxTapMove = 12.0;

  int _next = 0;
  DateTime? _last;
  Offset? _downAt;
  DateTime? _downTime;

  void down(Offset position, DateTime time) {
    _downAt = position;
    _downTime = time;
  }

  /// The gesture to play for this pointer-up, or null. [calm]: login and
  /// intro's ([calmGestures]). [ear]: one of his ears was tapped, which
  /// wiggles (`EarWiggle`); his brows go up with it, and the turns stay as
  /// they are.
  TutorGesture? up(
    Offset position,
    DateTime time, {
    required bool talking,
    bool calm = false,
    bool ear = false,
  }) {
    final downAt = _downAt, downTime = _downTime;
    _downAt = null;
    _downTime = null;
    if (talking || downAt == null || downTime == null) return null;
    final isTap =
        time.difference(downTime) < maxTapTime &&
        (position - downAt).distance < maxTapMove;
    if (!isTap) return null;
    final last = _last;
    if (last != null && time.difference(last) < throttle) return null;
    _last = time;
    if (ear) return TutorGesture.browFlash;
    final turns = calm ? calmGestures : gestures;
    final gesture = turns[_next % turns.length];
    _next = (_next + 1) % turns.length;
    return gesture;
  }
}
