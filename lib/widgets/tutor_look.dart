import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Where a [TutorLook] target came from. Higher sources win while active.
enum TutorLookSource { auto, tilt, touch, event }

/// Head-turn input for `TutorCharacter` (Phase 5).
///
/// The face turns toward a point in −1..1 on both axes: x is left (−1) to
/// right (+1) from the viewer's side, y is down (−1) to up (+1). The Rive
/// file fakes depth by sliding the nose, moustache and mouth further than the
/// brows and the head (parallax). The eyes follow sideways, up and down;
/// looking down, the upper lids follow the irises as real lids do (Phase 6).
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
  TutorLook({this._autoGlances = true, math.Random? random})
    : _random = random ?? math.Random();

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
  /// turns with [headEase] when given, instead of [ease] / [easeHome].
  void lookAt(Offset point, {Duration duration = hold, Duration? headEase}) {
    _script.clear();
    _aims[TutorLookSource.event] = _Aim(
      _inCircle(point),
      _clock + duration,
      headEase: headEase,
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
  }) {
    final p = _inCircle(point);
    final nudge = _inCircle(p * (1 + presentOvershoot));
    final settle = _clock + presentNudge;
    final eyesBack = settle + dwell;
    final end = eyesBack + presentEyesBack;
    _script
      ..clear()
      ..addAll([
        (_clock, _Aim(p, end, head: nudge)),
        (settle, _Aim(p, end)),
        (eyesBack, _Aim(Offset.zero, end, head: p)),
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
  }) {
    final point = _screenRelative(key, faceKey);
    if (point != null) present(point, dwell: dwell, browLift: browLift);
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

  static Offset? _screenRelative(GlobalKey key, GlobalKey faceKey) {
    final context = key.currentContext;
    final target = context?.findRenderObject() as RenderBox?;
    final face = faceKey.currentContext?.findRenderObject() as RenderBox?;
    if (context == null || target == null || face == null) return null;
    if (!target.hasSize || !face.hasSize) return null;
    final faceRect = face.localToGlobal(Offset.zero) & face.size;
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
    _current = Offset.zero;
    _eyes = Offset.zero;
    notifyListeners();
  }

  /// Advances the easing and idle glances by [elapsed]; returns whether the
  /// shown value changed. Called by `TutorCharacter` once per frame.
  bool advance(Duration elapsed) {
    _clock += elapsed;
    _runScript();
    _aims.removeWhere((_, aim) => aim.until != null && aim.until! <= _clock);
    if (_autoGlances && _clock >= _nextGlance) _glance();
    if (!_autoGlances) _aims.remove(TutorLookSource.auto);

    final head = _step(
      _current,
      headTarget,
      elapsed,
      _winner?.headEase ?? (headTarget == Offset.zero ? easeHome : ease),
    );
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

  void _aim(TutorLookSource source, Offset point, Duration duration) {
    _aims[source] = _Aim(_inCircle(point), _clock + duration);
  }

  static Offset? _relative(GlobalKey key, GlobalKey faceKey) {
    final target = key.currentContext?.findRenderObject() as RenderBox?;
    final face = faceKey.currentContext?.findRenderObject() as RenderBox?;
    if (target == null || face == null || !target.hasSize || !face.hasSize) {
      return null;
    }
    final faceCentre = face.localToGlobal(face.size.center(Offset.zero));
    final targetCentre = target.localToGlobal(target.size.center(Offset.zero));
    final delta = targetCentre - faceCentre;
    // A full turn at about one face-width away.
    final reach = face.size.shortestSide;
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
