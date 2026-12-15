import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Where a [TutorLook] target came from. Higher sources win while active.
enum TutorLookSource { auto, tilt, touch, event }

/// Head-turn input for `TutorCharacter` (Phase 5).
///
/// The face turns toward a point in −1..1 on both axes: x is left (−1) to
/// right (+1) from the viewer's side, y is down (−1) to up (+1). The Rive
/// file slides and leans the head as one and, for depth, narrows the ear he
/// turns to and opens the other (2026-12-13); the features of the face keep
/// their places against each other. His hair and shoulders come after the
/// head (`HeadFollow`). The eyes follow sideways, up and down; looking down,
/// the upper lids follow the irises as real lids do (Phase 6).
/// Idle glances and device tilt never lower the eyes: that's for real
/// moments, like the sign-in buttons below the face.
///
/// Several sources can aim at once; the highest active one wins:
/// [TutorLookSource.event] (UI moments, [lookAt] / [lookToward]) over
/// [TutorLookSource.touch] ([touch]) over [TutorLookSource.tilt] (device
/// tilt, [tilt]) over [TutorLookSource.auto] (idle glances, built in).
/// Event and touch targets expire after [hold]; tilt stays until cleared.
///
/// `TutorCharacter` eases [x] / [y] toward [target] every frame, so callers
/// can set targets abruptly. With reduce motion on, the face stays centred.
///
/// Phase 5b (from the 2.5D pointer-tracking example): the eyes ([eyeX] /
/// [eyeY]) lead and the head ([x] / [y]) follows, targets are limited to a
/// circle, the head drifts back to centre more slowly than it turns away, and
/// some idle glances move only the eyes.
class TutorLook extends ChangeNotifier {
  TutorLook({
    this._autoGlances = true,
    math.Random? random,
    bool natural = false,
  }) : _random = random ?? math.Random(),
       // ignore: prefer_initializing_formals
       _natural = natural,
       _naturalTilt = natural;

  /// The natural motion of the Lesson screen's demo (2026-12-08), also on
  /// the sign-in and onboarding pages, which switch it on (the tutor page
  /// switches it off): the eyes lead and the head comes after them
  /// ([headDelay]), eased in and out (a critically damped spring instead of
  /// an exponential ease, so it starts as gently as it arrives); touches and
  /// device tilt turn the head only a share of the eyes' way
  /// ([followShare]); idle glances become a calm look around, two or three
  /// eye moves with a small head follow ([lookAroundShare]), the second one
  /// far enough for a blink.
  ///
  /// Device tilt follows it only on a look made natural (the Lesson
  /// screen's): switched on later (the sign-in and onboarding pages), tilt
  /// keeps today's mapping, the eyes a share of the way and level, so a
  /// change of grip while he waits doesn't take his eyes off the learner.
  bool get natural => _natural;
  bool _natural;
  set natural(bool on) {
    if (on == _natural) return;
    _natural = on;
    // The head carries on from where it is, toward where it is going now:
    // no jump, and no turn still queued from the other motion.
    _headSpeed = Offset.zero;
    _headQueue.clear();
    _headAsked = headTarget;
    _headGoal = headTarget;
    if (!on) _around.clear();
  }

  /// Whether device tilt follows the natural mapping (see [natural]).
  final bool _naturalTilt;

  /// Natural motion: how long after the eyes the head sets off.
  static const headDelay = Duration(milliseconds: 110);

  /// Natural motion: the share of the eyes' way the head turns for a touch or
  /// the device's tilt.
  static const followShare = 0.25;

  /// Natural motion: the share of the eyes' way the head turns looking
  /// around.
  static const lookAroundShare = 0.3;

  /// How long a touch or event target lasts before the face looks back.
  static const hold = Duration(milliseconds: 1500);

  /// Head easing toward a target: calm, not snappy.
  static const ease = Duration(milliseconds: 260);

  /// Head easing back to centre: slower, a drift rather than a snap.
  static const easeHome = Duration(milliseconds: 450);

  /// Eye easing: a glance, so the eyes arrive before the head. Quick, as real
  /// eyes jump (a saccade): 95 % there in about 65 ms (it was 70 ms, 95 % in
  /// about 210 ms, until 2026-12-07).
  static const eyeEase = Duration(milliseconds: 22);

  /// Device tilt is subtle: it never turns the head more than this.
  static const maxTilt = 0.4;

  /// Head easing in [notice]: brisk, as when someone catches your eye.
  static const noticeEase = Duration(milliseconds: 140);

  /// How long [notice] keeps the eyes on the learner before other sources
  /// (touch, tilt, idle glances) may aim the face again.
  static const noticeHold = Duration(milliseconds: 1500);

  /// When idle glances are switched back on, the first one waits this long,
  /// so the face doesn't glance away the moment it's free to.
  static const firstGlance = Duration(milliseconds: 1600);

  /// Idle glances: on when nothing else aims the face.
  bool get autoGlances => _autoGlances;
  bool _autoGlances;
  set autoGlances(bool on) {
    if (on && !_autoGlances) _nextGlance = _clock + firstGlance;
    _autoGlances = on;
  }

  final math.Random _random;
  final Map<TutorLookSource, _Aim> _aims = {};

  Offset _current = Offset.zero;
  Offset _eyes = Offset.zero;

  // Natural motion: the head's speed, where it is going now, and where it is
  // to go once the eyes have had their lead.
  Offset _headSpeed = Offset.zero;
  Offset _headGoal = Offset.zero;
  Offset _headAsked = Offset.zero;
  final List<(Duration, Offset)> _headQueue = [];

  // Natural motion: the steps of a look around, (when, aim), null ends it.
  final List<(Duration, _Aim?)> _around = [];
  Duration _clock = Duration.zero;
  Duration _nextGlance = const Duration(milliseconds: 1200);

  /// The eased value the face shows now.
  double get x => _current.dx;
  double get y => _current.dy;

  /// The eased gaze: leads the head, and also moves alone in eyes-only
  /// glances.
  double get eyeX => _eyes.dx;
  double get eyeY => _eyes.dy;

  /// The point the face is turning toward, from the winning source.
  Offset get target => _winner?.point ?? Offset.zero;

  /// Where the head turns: the target, except during eyes-only glances and
  /// the steps of [present] that aim the head on its own.
  Offset get headTarget {
    final aim = _winner;
    if (aim == null || aim.eyesOnly) return Offset.zero;
    return aim.head ?? aim.point;
  }

  _Aim? get _winner {
    for (final source in TutorLookSource.values.reversed) {
      final aim = _aims[source];
      if (aim != null && (aim.until == null || aim.until! > _clock)) {
        return aim;
      }
    }
    return null;
  }

  /// The winning source, or null when the face is centred.
  TutorLookSource? get activeSource {
    for (final source in TutorLookSource.values.reversed) {
      final aim = _aims[source];
      if (aim != null && (aim.until == null || aim.until! > _clock)) {
        return source;
      }
    }
    return null;
  }

  /// Whether something aims the face now: an idle glance, a touch or a
  /// moment of the page's. Device tilt alone doesn't count (it turns the
  /// head, the eyes stay on the learner).
  bool get aimed {
    final source = activeSource;
    return source != null && source != TutorLookSource.tilt;
  }

  /// Where the page's own things are (a question's answers, the buttons),
  /// for the small idle shifts of his eyes, which sometimes go a little
  /// their way (`TutorIdle`): the widget behind [key], measured on the
  /// screen from the face's [faceKey] as [presentToward] does. Null for
  /// nothing.
  void interestIn(GlobalKey? key, {GlobalKey? faceKey}) {
    _interestKey = key;
    _interestFace = faceKey;
  }

  GlobalKey? _interestKey, _interestFace;

  /// The look point of [interestIn]'s widget now, or null (none, or not
  /// laid out).
  Offset? get interest {
    final key = _interestKey, face = _interestFace;
    if (key == null || face == null) return null;
    return _screenRelative(key, face);
  }

  /// A glance at [point] and back: his eyes go to it for [duration] and
  /// return to the learner; his head stays where it is. Whatever a touch
  /// was holding them on is let go.
  void glanceAt(Offset point, {Duration duration = glance}) {
    _script.clear();
    _aims.remove(TutorLookSource.touch);
    _aims[TutorLookSource.event] = _Aim(
      _inCircle(point),
      _clock + duration,
      eyesOnly: true,
    );
  }

  /// The touch that aims him was a tap on something: his eyes stay on it
  /// for [duration] more and come back to the learner (a finger keeps them
  /// for [hold] otherwise). Without a touch, nothing.
  void tapped({Duration duration = glance}) {
    final aim = _aims[TutorLookSource.touch];
    if (aim != null) glanceAt(aim.point, duration: duration);
  }

  /// How long [glanceAt] stays on its point.
  static const glance = Duration(milliseconds: 300);

  /// Looks at [point] (−1..1 each) for [duration], as a UI event. The head
  /// turns with [headEase] when given, instead of [ease] / [easeHome], and
  /// [headShare] of the eyes' way (all of it unless told).
  void lookAt(
    Offset point, {
    Duration duration = hold,
    Duration? headEase,
    double headShare = 1,
  }) {
    _script.clear();
    final p = _inCircle(point);
    _aims[TutorLookSource.event] = _Aim(
      p,
      _clock + duration,
      headEase: headEase,
      head: headShare == 1 ? null : p * headShare,
    );
  }

  /// Catches the learner's eye: the eyes snap back to them and the head
  /// follows briskly, rather than drifting home as it does after a glance.
  /// Holds the eye contact for [duration].
  void notice({Duration duration = noticeHold}) =>
      lookAt(Offset.zero, duration: duration, headEase: noticeEase);

  /// Looks toward the widget behind [key], relative to the face's [faceKey].
  /// Does nothing if either isn't laid out.
  void lookToward(GlobalKey key, {required GlobalKey faceKey}) {
    final point = _relative(key, faceKey);
    if (point != null) lookAt(point);
  }

  /// "Look at this": draws the learner's attention to [point] the way a
  /// person does, as one natural sequence:
  ///
  /// 1. a brow lift ([cues] fires; `TutorCharacter` plays the brow flash),
  ///    unless [browLift] is off (brows lift oddly over a look down);
  /// 2. the eyes jump there first, and the head follows with a small
  ///    overshoot, a nudge that says "this one";
  /// 3. the head settles and both hold on it for [dwell];
  /// 4. the eyes come back to the learner first, checking they saw it,
  ///    while the head stays turned;
  /// 5. the head drifts home.
  void present(
    Offset point, {
    Duration dwell = presentDwell,
    bool browLift = true,
    double headShare = 1.0,
  }) {
    final p = _inCircle(point);
    final nudge = _inCircle(p * (1 + presentOvershoot)) * headShare;
    final settle = _clock + presentNudge;
    final eyesBack = settle + dwell;
    final end = eyesBack + presentEyesBack;
    _script
      ..clear()
      ..addAll([
        (_clock, _Aim(p, end, head: nudge)),
        (settle, _Aim(p, end, head: p * headShare)),
        (eyesBack, _Aim(Offset.zero, end, head: p * headShare)),
        (end, null),
      ]);
    _runScript();
    if (browLift) _cues.add(null);
  }

  /// [present] toward the widget behind [key] (e.g. a new card), measured
  /// on the screen from the face's [faceKey]: the screen's top corners mean
  /// up-left / up-right, as for touches. Does nothing if either isn't laid
  /// out.
  void presentToward(
    GlobalKey key, {
    required GlobalKey faceKey,
    Duration dwell = presentDwell,
    bool browLift = true,
    double headShare = 1.0,
  }) {
    final point = _screenRelative(key, faceKey);
    if (point != null) {
      present(point, dwell: dwell, browLift: browLift, headShare: headShare);
    }
  }

  /// The calm look around of natural motion's idle glances ([natural]), once
  /// and now, as a moment of the page's (the sign-in intro, 2026-12-08):
  /// [moves] moves of the eyes from one side to the other, each held [hold],
  /// a little up and never down, the head following [lookAroundShare] of
  /// the way; the move across is far enough for a blink (`TutorCharacter`).
  /// Then back to the learner, unless something aims him first ([notice]).
  /// [firstSide] (1 right, -1 left, as seen) picks where it starts; random
  /// without.
  void lookAround({
    int moves = 2,
    Duration hold = const Duration(milliseconds: 900),
    double? firstSide,
  }) {
    final end = _clock + hold * moves;
    var side = firstSide ?? (_random.nextBool() ? 1.0 : -1.0);
    var at = _clock;
    _script.clear();
    for (var i = 0; i < moves; i++) {
      final point = _aroundPoint(side);
      _script.add((at, _Aim(point, end, head: point * lookAroundShare)));
      at += hold;
      side = -side;
    }
    _script.add((end, null));
    _runScript();
  }

  /// Lets go of a UI moment ([lookAt], [notice], [present]) before it ends:
  /// the face eases back home as it would after one, where [reset] snaps.
  void release() {
    _script.clear();
    _aims.remove(TutorLookSource.event);
  }

  /// How long [present] holds on its target.
  static const presentDwell = Duration(milliseconds: 1100);

  /// The head's extra push past the target in [present] (share of it).
  static const presentOvershoot = 0.18;

  /// How long the overshoot lasts before the head settles.
  static const presentNudge = Duration(milliseconds: 320);

  /// How long the eyes are back with the learner before the head follows.
  static const presentEyesBack = Duration(milliseconds: 320);

  /// Fires when [present] starts, for the brow lift.
  Stream<void> get cues => _cues.stream;
  final _cues = StreamController<void>.broadcast();

  /// Timed steps of [present]: (when, aim), null clears the event aim.
  final List<(Duration, _Aim?)> _script = [];

  void _runScript() {
    while (_script.isNotEmpty && _script.first.$1 <= _clock) {
      final (_, aim) = _script.removeAt(0);
      if (aim == null) {
        _aims.remove(TutorLookSource.event);
      } else {
        _aims[TutorLookSource.event] = aim;
      }
    }
  }

  @override
  void dispose() {
    _cues.close();
    super.dispose();
  }

  /// Follows a touch at [local] inside a face box of [size].
  void touch(Offset local, Size size) {
    if (size.isEmpty) return;
    _aim(
      TutorLookSource.touch,
      Offset(local.dx / size.width * 2 - 1, 1 - local.dy / size.height * 2),
      hold,
    );
  }

  /// Follows a pointer anywhere on the screen (Phase 5b+): [position] and
  /// [face] are global. Sideways is measured against half the screen width
  /// and up against the space above the face, so the screen's top corners
  /// mean "up-left" / "up-right".
  void pointAt(Offset position, Rect face, Size screen) {
    if (face.isEmpty || screen.isEmpty) return;
    _aim(TutorLookSource.touch, _onScreen(position, face, screen), hold);
  }

  /// [position] on the screen as a look point for [lookAt], [glanceAt] or
  /// [present], measured from the face's box [face] as [pointAt] measures a
  /// touch: for a spot that isn't one widget (the middle of a page's cards).
  static Offset screenPoint(Offset position, Rect face, Size screen) =>
      _onScreen(position, face, screen);

  /// A screen position as a look point: sideways against half the screen
  /// width, up against the space above the face, down against the space
  /// below it.
  static Offset _onScreen(Offset position, Rect face, Size screen) {
    final c = face.center;
    final dx = (position.dx - c.dx) / (screen.width / 2);
    final above = c.dy, below = screen.height - c.dy;
    final dy = position.dy < c.dy
        ? (c.dy - position.dy) / math.max(above, 1)
        : -(position.dy - c.dy) / math.max(below, 1);
    return Offset(dx, dy);
  }

  /// [box] on the screen as drawn: also when the face is drawn smaller
  /// than it's laid out (the portrait, `TutorPlacement`).
  static Rect drawnRect(RenderBox box) => MatrixUtils.transformRect(
    box.getTransformTo(null),
    Offset.zero & box.size,
  );

  static Offset? _screenRelative(GlobalKey key, GlobalKey faceKey) {
    final context = key.currentContext;
    final target = context?.findRenderObject() as RenderBox?;
    final face = faceKey.currentContext?.findRenderObject() as RenderBox?;
    if (context == null || target == null || face == null) return null;
    if (!target.hasSize || !face.hasSize) return null;
    final faceRect = drawnRect(face);
    final centre = target.localToGlobal(target.size.center(Offset.zero));
    return _onScreen(centre, faceRect, MediaQuery.sizeOf(context));
  }

  /// Device tilt in −1..1 (already low-passed), scaled down to [maxTilt].
  /// The head may dip with it; the eyes stay level, since a look down
  /// lowers the lids, which in idle parallax would read as sleepy. Pass null
  /// to stop following the device.
  void tilt(Offset? amount) {
    if (amount == null) {
      _aims.remove(TutorLookSource.tilt);
      return;
    }
    if (_naturalTilt) {
      // The eyes follow fully (never down: idly that reads sleepy), the
      // head a share of their way.
      final eyes = _inCircle(amount);
      _aims[TutorLookSource.tilt] = _Aim(
        Offset(eyes.dx, math.max(eyes.dy, 0)),
        null,
        head: eyes * followShare,
      );
      return;
    }
    final head = _inCircle(amount) * maxTilt;
    _aims[TutorLookSource.tilt] = _Aim(
      Offset(head.dx, math.max(head.dy, 0)),
      null,
      head: head,
    );
  }

  /// Back to centre (and idle glances), dropping every target.
  void reset() {
    _aims.clear();
    _script.clear();
    _around.clear();
    _current = Offset.zero;
    _eyes = Offset.zero;
    _headSpeed = Offset.zero;
    _headGoal = Offset.zero;
    _headAsked = Offset.zero;
    _headQueue.clear();
    notifyListeners();
  }

  /// Advances the easing and idle glances by [elapsed]; returns whether the
  /// shown value changed. Called by `TutorCharacter` once per frame.
  bool advance(Duration elapsed) {
    _clock += elapsed;
    _runScript();
    _runAround();
    _aims.removeWhere((_, aim) => aim.until != null && aim.until! <= _clock);
    if (_autoGlances && _clock >= _nextGlance) _glance();
    if (!_autoGlances) {
      _aims.remove(TutorLookSource.auto);
      _around.clear();
    }

    final Offset head;
    if (natural) {
      // The head sets off [headDelay] after the eyes, eased in and out.
      final asked = headTarget;
      if (asked != _headAsked) {
        _headAsked = asked;
        _headQueue.add((_clock + headDelay, asked));
      }
      while (_headQueue.isNotEmpty && _headQueue.first.$1 <= _clock) {
        _headGoal = _headQueue.removeAt(0).$2;
      }
      final tau =
          _winner?.headEase ?? (_headGoal == Offset.zero ? easeHome : ease);
      final (next, speed) = _spring(
        _current,
        _headSpeed,
        _headGoal,
        elapsed,
        tau,
      );
      head = next;
      _headSpeed = speed;
    } else {
      head = _step(
        _current,
        headTarget,
        elapsed,
        _winner?.headEase ?? (headTarget == Offset.zero ? easeHome : ease),
      );
    }
    final eyes = _step(_eyes, target, elapsed, eyeEase);
    if (head == _current && eyes == _eyes) return false;
    _current = head;
    _eyes = eyes;
    notifyListeners();
    return true;
  }

  static Offset _step(Offset from, Offset to, Duration dt, Duration tau) {
    final k = 1 - math.exp(-dt.inMicroseconds / tau.inMicroseconds);
    final next = from + (to - from) * k;
    return (next - to).distance < 0.002 ? to : next;
  }

  /// One step of a critically damped spring toward [to] (exact for a target
  /// that holds still): it sets off gently and arrives without overshooting.
  /// Tuned so that, like [_step] with the same [tau], it is 63 % of the way
  /// there after [tau].
  static (Offset, Offset) _spring(
    Offset at,
    Offset speed,
    Offset to,
    Duration dt,
    Duration tau,
  ) {
    final w = 2.146 / (tau.inMicroseconds / 1e6);
    final t = dt.inMicroseconds / 1e6;
    final e = at - to;
    final decay = math.exp(-w * t);
    final c = speed + e * w;
    final next = to + (e + c * t) * decay;
    final nextSpeed = (speed - c * (w * t)) * decay;
    if ((next - to).distance < 0.0005 && nextSpeed.distance < 0.005) {
      return (to, Offset.zero);
    }
    return (next, nextSpeed);
  }

  /// Limits [point] to a rounded square (a superellipse, p = 4): straight
  /// looks reach 1, and a corner still reaches about 0.84 on both axes, so
  /// "up-left" really looks up and left. A plain circle (the example's
  /// distance constraint) left corners at 0.71, too little to read.
  static Offset _inCircle(Offset point) {
    final x = point.dx.abs(), y = point.dy.abs();
    final norm = math.pow(math.pow(x, 4) + math.pow(y, 4), 0.25).toDouble();
    return norm > 1 ? point / norm : point;
  }

  /// A short sideways or upward glance, then back to centre: never down, as
  /// a look down lowers the lids, which idly reads as sleepy.
  void _glance() {
    if (natural) {
      _lookAround();
      return;
    }
    final look = _random.nextDouble() < 0.85;
    if (look) {
      final side = (_random.nextDouble() * 1.8 - 0.9);
      final up = _random.nextDouble() * 0.6;
      // About half the glances move only the eyes: life with less motion.
      final eyesOnly = _random.nextBool();
      _aims[TutorLookSource.auto] = _Aim(
        Offset(side, up),
        _clock +
            Duration(
              milliseconds: eyesOnly
                  ? 500 + _random.nextInt(600)
                  : 900 + _random.nextInt(900),
            ),
        eyesOnly: eyesOnly,
      );
    }
    _nextGlance = _clock + Duration(milliseconds: 2000 + _random.nextInt(2500));
  }

  /// Natural motion's idle glances: a calm look around, two or three moves of
  /// the eyes from one side to the other (a little up, never down), each held
  /// a moment, the head following a small share; the move across is far
  /// enough that a blink comes with it (`TutorCharacter`); then back to the
  /// learner, and a pause.
  void _lookAround() {
    final moves = 2 + _random.nextInt(2);
    var side = _random.nextBool() ? 1.0 : -1.0;
    var at = _clock;
    _around.clear();
    for (var i = 0; i < moves; i++) {
      final point = _aroundPoint(side);
      final hold = Duration(milliseconds: 750 + _random.nextInt(400));
      _around.add((at, _Aim(point, at + hold, head: point * lookAroundShare)));
      at += hold;
      side = -side;
    }
    _around.add((at, null));
    _nextGlance = at + Duration(milliseconds: 2200 + _random.nextInt(1500));
    _runAround();
  }

  /// Where one move of a look around goes, on [side]: 0.35 to 0.55 aside,
  /// 0.05 to 0.25 up.
  Offset _aroundPoint(double side) => Offset(
    side * (0.35 + 0.2 * _random.nextDouble()),
    0.05 + 0.2 * _random.nextDouble(),
  );

  void _runAround() {
    while (_around.isNotEmpty && _around.first.$1 <= _clock) {
      final (_, aim) = _around.removeAt(0);
      if (aim == null) {
        _aims.remove(TutorLookSource.auto);
      } else {
        _aims[TutorLookSource.auto] = aim;
      }
    }
  }

  void _aim(TutorLookSource source, Offset point, Duration duration) {
    final p = _inCircle(point);
    // Natural motion: a touch turns the head a share of the eyes' way.
    _aims[source] = _Aim(
      p,
      _clock + duration,
      head: natural && source == TutorLookSource.touch ? p * followShare : null,
    );
  }

  static Offset? _relative(GlobalKey key, GlobalKey faceKey) {
    final target = key.currentContext?.findRenderObject() as RenderBox?;
    final face = faceKey.currentContext?.findRenderObject() as RenderBox?;
    if (target == null || face == null || !target.hasSize || !face.hasSize) {
      return null;
    }
    final faceRect = drawnRect(face);
    final targetCentre = target.localToGlobal(target.size.center(Offset.zero));
    final delta = targetCentre - faceRect.center;
    // A full turn at about one face-width away.
    final reach = faceRect.shortestSide;
    return Offset(delta.dx / reach, -delta.dy / reach);
  }
}

class _Aim {
  const _Aim(
    this.point,
    this.until, {
    this.eyesOnly = false,
    this.head,
    this.headEase,
  });
  final Offset point;
  final Duration? until;

  /// How fast the head turns for this aim, when it differs from the usual.
  final Duration? headEase;

  /// Where the head turns, when it differs from where the eyes look
  /// ([TutorLook.present]'s overshoot and eyes-first return).
  final Offset? head;

  /// Moves the eyes but leaves the head where it is (centred).
  final bool eyesOnly;
}
