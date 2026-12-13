import 'dart:math' as math;
import 'dart:ui' show Offset;

/// Where his head is in the Rive file's drawing, in its units: the place of
/// the file's `Turn` node, which everything that moves his head moves (a
/// turn, a nod, a mood's tilt, the breath).
class HeadPose {
  const HeadPose(this.xx, this.xy, this.yx, this.yy, this.tx, this.ty);

  /// The head at rest.
  static const rest = HeadPose(1, 0, 0, 1, 199, 292);

  /// The node's world matrix, as Rive gives it.
  final double xx, xy, yx, yy, tx, ty;

  /// The top of his hair, and the height of his eyes on the head's axis (so
  /// a lean to either side lowers it alike), from the node.
  static const crown = Offset(-9, -252);
  static const eyes = Offset(0, -36);

  /// Where a point of the head is in the drawing now.
  Offset at(Offset point) => Offset(
    xx * point.dx + yx * point.dy + tx,
    xy * point.dx + yy * point.dy + ty,
  );

  /// The point of the head that is at [place] in the drawing now: the other
  /// way round.
  Offset from(Offset place) {
    final x = place.dx - tx, y = place.dy - ty;
    final det = xx * yy - xy * yx;
    return Offset((yy * x - yx * y) / det, (xx * y - xy * x) / det);
  }

  /// How far the head leans, in degrees: to the right as seen is positive.
  double get lean => math.atan2(xy, xx) * 180 / math.pi;
}

/// What hangs on his head or carries it, and so comes a moment after it: his
/// hair trails the head and settles, his shoulders answer a tilt or a nod
/// (2026-12-13). It works from where the head really is ([HeadPose]), so it
/// goes with every gesture, mood, glance and touch without any of them
/// knowing. Feed it the face's frames with [advance]; `TutorCharacter`
/// writes the four numbers to the Rive file, which holds what a 1 means in
/// each place (the quiff 3.2 units, the curl at the side 4.2, a shoulder 4).
///
/// Reduce motion doesn't use it ([reset]).
class HeadFollow {
  HeadFollow({this.strength = 1});

  /// How much of it all shows: 1 as designed, 0 none.
  final double strength;

  /// The hair's own swing: how often a second, and how soon it dies down
  /// (1 would be no swing at all). Short hair with some hold: one small
  /// swing past and it rests, half a second after the head.
  static const hairRate = 2.4;
  static const hairDamping = 0.5;

  /// How much of the tips' lag shows, sideways and up and down. Up and down
  /// more: a nod moves the crown only half as far as it would in real life.
  static const hairSway = 0.62;
  static const hairLift = 1.0;

  /// The most the tips trail, in units (approached softly, never passed).
  static const hairReachX = 3.2;
  static const hairReachY = 2.2;

  /// The shoulders, in units: up on the side he leans to and down on the
  /// other, per degree; down on both per unit his head goes down.
  static const shoulderUp = 0.36;
  static const shoulderDown = 0.16;
  static const shoulderGive = 0.10;
  static const shoulderReach = 4.0;

  /// How long after the head the shoulders come (63 % of the way).
  static const shoulderEase = 0.24;

  /// A frame this late is a pause (the app was away), not a motion: the hair
  /// and shoulders start again from rest where the head is now.
  static const pause = 0.25;

  static const _step = 1 / 240;

  Offset? _crown;
  double _eyesY = 0;
  final _x = _Trail(), _y = _Trail();
  final _left = _Ease(), _right = _Ease();

  /// The hair's tips against his head: sideways (right is positive) and up,
  /// −1..1.
  double get hairX => _soft(_x.offset * hairSway * strength, hairReachX);
  double get hairY => -_soft(_y.offset * hairLift * strength, hairReachY);

  /// How far each shoulder is up (as seen), −1..1.
  double get shoulderL => _shoulder(_left.value);
  double get shoulderR => _shoulder(_right.value);

  double _shoulder(double units) =>
      (units * strength / shoulderReach).clamp(-1.0, 1.0);

  static double _soft(double units, double reach) {
    final x = units / reach;
    final e = math.exp(2 * x.clamp(-8.0, 8.0));
    return (e - 1) / (e + 1); // tanh
  }

  /// Moves on by [seconds], the head now at [head].
  void advance(double seconds, HeadPose head) {
    final crown = head.at(HeadPose.crown);
    final eyesY = head.at(HeadPose.eyes).dy;
    final was = _crown;
    final wasY = _eyesY;
    _crown = crown;
    _eyesY = eyesY;
    final lean = head.lean;
    final down = eyesY - HeadPose.rest.at(HeadPose.eyes).dy;
    final give = -down * shoulderGive;
    final right = (lean > 0 ? lean * shoulderUp : lean * shoulderDown) + give;
    final left = (lean < 0 ? -lean * shoulderUp : -lean * shoulderDown) + give;
    if (was == null || seconds > pause) {
      _x.rest();
      _y.rest();
      _left.rest(left);
      _right.rest(right);
      return;
    }
    if (seconds <= 0) return;
    final steps = math.max(1, (seconds / _step).ceil());
    final dt = seconds / steps;
    _x.go((crown.dx - was.dx) / seconds, dt, steps);
    _y.go((eyesY - wasY) / seconds, dt, steps);
    _left.go(left, dt, steps);
    _right.go(right, dt, steps);
  }

  /// Everything at rest, as with reduce motion.
  void reset() {
    _crown = null;
    _x.rest();
    _y.rest();
    _left.rest(0);
    _right.rest(0);
  }
}

/// A tip that trails what carries it, on one axis: a spring pulls it along,
/// and it is slowed by its own weight and the air.
class _Trail {
  /// Where the tip is against its place.
  double offset = 0;
  double _speed = 0, _carrier = 0;

  static const _w = 2 * math.pi * HeadFollow.hairRate;
  static const _drag = 2 * HeadFollow.hairDamping * _w;

  /// The carrier moves at [speed] for [steps] steps of [dt] seconds.
  void go(double speed, double dt, int steps) {
    _speed -= speed - _carrier; // the tip keeps its own speed at first
    _carrier = speed;
    for (var i = 0; i < steps; i++) {
      _speed -= (_w * _w * offset + _drag * (_speed + speed)) * dt;
      offset += _speed * dt;
    }
  }

  void rest() {
    offset = 0;
    _speed = 0;
    _carrier = 0;
  }
}

/// A value that comes after its target without passing it (a critically
/// damped spring).
class _Ease {
  double value = 0;
  double _speed = 0;

  static const _w = 2.146 / HeadFollow.shoulderEase;

  void go(double target, double dt, int steps) {
    for (var i = 0; i < steps; i++) {
      _speed += (_w * _w * (target - value) - 2 * _w * _speed) * dt;
      value += _speed * dt;
    }
  }

  void rest(double at) {
    value = at;
    _speed = 0;
  }
}

/// One of his ears, as seen.
enum TutorEar { left, right }

/// A tap on one of his ears: it wiggles ([length]), three quick swings that
/// fade. The Rive file turns the ear about its root by [left] / [right]
/// (1 is 4.5 degrees). Only ever from a tap: ears hardly move on people, and
/// on this face they would look odd in a conversation (the user's choice,
/// 2026-12-13).
class EarWiggle {
  static const length = Duration(milliseconds: 600);
  static const swings = 3;

  /// The ears in his drawing at rest, with room for a finger round them:
  /// from outside the drawing's edge to a little past the ear's root.
  static const _top = 226.0, _bottom = 352.0;
  static const _leftEnds = 60.0, _rightStarts = 324.0;
  static const _outside = 34.0;

  TutorEar? _ear;
  double _t = 0;

  /// The ear at [point] of his drawing, with the head at [head], or null.
  static TutorEar? at(Offset point, HeadPose head) {
    final p = head.from(point) + const Offset(199, 292);
    if (p.dy < _top || p.dy > _bottom) return null;
    if (p.dx < _leftEnds && p.dx > 8 - _outside) return TutorEar.left;
    if (p.dx > _rightStarts && p.dx < 372 + _outside) return TutorEar.right;
    return null;
  }

  /// Whether one is wiggling now.
  bool get playing => _ear != null;

  void start(TutorEar ear) {
    _ear = ear;
    _t = 0;
  }

  void advance(double seconds) {
    if (_ear == null) return;
    _t += seconds / (length.inMilliseconds / 1000);
    if (_t >= 1) _ear = null;
  }

  void reset() => _ear = null;

  double _of(TutorEar ear) {
    if (_ear != ear) return 0;
    final fade = 1 - _t;
    return math.sin(2 * math.pi * swings * _t) * fade * math.sqrt(fade);
  }

  double get left => _of(TutorEar.left);

  /// The right ear's swing is the left one's in the mirror.
  double get right => -_of(TutorEar.right);
}
