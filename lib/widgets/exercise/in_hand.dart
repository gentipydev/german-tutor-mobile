import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../edge_fade.dart';
import 'with_paper.dart';

/// What a hand can do with a tile, and what it feels (2026-12-23). The same
/// for everything that is dragged on an exercise's page.
///
/// A tile follows the finger one to one, a little larger, over a deeper
/// shadow. A place draws it from [magnet] away and opens for it. Let go there
/// or thrown at it, the tile docks; let go anywhere else, it goes home. All of
/// it can be done by tapping, too.
abstract final class InHand {
  /// How much larger a tile is in the hand.
  static const lift = 1.04;

  /// A place draws a tile's middle from this far, measured from the middle
  /// line of the place ([Magnet]).
  static const magnet = 72.0;

  /// Let go faster than this (pt/s), a tile is thrown.
  static const flick = 500.0;

  /// A finger that never went further than this has tapped.
  static const slop = kTouchSlop;

  /// A second tap this soon after an answer is a slip. Nothing else ever holds
  /// the next answer up.
  static const slip = Duration(milliseconds: 250);

  /// Something is picked up, or a place opens for it.
  static void felt() => unawaited(HapticFeedback.selectionClick());

  /// It docks.
  static void docked() => unawaited(HapticFeedback.lightImpact());

  /// The answer is right. (Android has a haptic of its own for that only from
  /// its version 11 on.) A wrong one is never felt.
  static void right() => unawaited(
    defaultTargetPlatform == TargetPlatform.iOS
        ? HapticFeedback.successNotification()
        : HapticFeedback.lightImpact(),
  );

  /// Whether something let go at [at] with [speed] was thrown at what lies on
  /// [sheet]: fast enough, and in its direction.
  static bool throwsAt(Rect sheet, Offset at, Offset speed) {
    if (speed.distance < flick || sheet.contains(at)) return false;
    // The stretch of its way on which it is over the sheet.
    var from = 0.0, to = double.infinity;
    for (final (start, way, low, high) in [
      (at.dx, speed.dx, sheet.left, sheet.right),
      (at.dy, speed.dy, sheet.top, sheet.bottom),
    ]) {
      if (way.abs() < 1) {
        if (start < low || start > high) return false;
        continue;
      }
      final a = (low - start) / way, b = (high - start) / way;
      from = math.max(from, math.min(a, b));
      to = math.min(to, math.max(a, b));
    }
    return from <= to;
  }

  /// Which of [places] something let go at [at] with [speed] was thrown at:
  /// the one whose direction is nearest to its own; null: at none, or right
  /// between two of them.
  static int? thrownTo(List<Offset> places, Offset at, Offset speed) {
    if (speed.distance < flick) return null;
    int? nearest;
    var least = _aside, second = double.infinity;
    for (final (i, place) in places.indexed) {
      final off = ((place - at).direction - speed.direction).abs();
      final turn = off > math.pi ? 2 * math.pi - off : off;
      if (turn < least) {
        second = nearest == null ? second : least;
        least = turn;
        nearest = i;
      } else {
        second = math.min(second, turn);
      }
    }
    return second - least < _between ? null : nearest;
  }

  /// Thrown further aside than this, it isn't meant for a place; no more so
  /// than for another one, it isn't clear for which.
  static const _aside = math.pi / 3, _between = math.pi / 30;
}

/// Where a tile is: under the finger that holds it ([follow]), or on its way
/// on the app's one spring ([go]), which begins with the finger's speed. Its
/// size changes on the way.
class TileBody {
  TileBody(TickerProvider vsync)
    : _x = AnimationController.unbounded(vsync: vsync),
      _y = AnimationController.unbounded(vsync: vsync),
      _grown = AnimationController.unbounded(vsync: vsync, value: 1) {
    _x.addListener(_moved);
    _y.addListener(_moved);
  }

  /// The app's one spring (as the tutors' row has it): it never bounces.
  static final spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 170,
    ratio: 1,
  );
  static const _still = Tolerance(distance: 0.05, velocity: 2);
  static const _full = Tolerance(distance: 0.0005, velocity: 0.01);

  /// From this near to its place on, a tile has docked for the hand.
  static const docks = 12.0;

  /// As long as it is further from its place than this it is in the air, where
  /// it catches no touch.
  static const _lands = 48.0;

  final AnimationController _x, _y, _grown;

  /// It moved, or its size did.
  late final Listenable moves = Listenable.merge([_x, _y, _grown]);

  Size _from = Size.zero, _size = Size.zero;
  Offset _to = Offset.zero;
  double _far = 0;
  double _near = docks;
  VoidCallback? _onDock;

  /// Its middle.
  Offset get at => Offset(_x.value, _y.value);

  /// How far it has come from the size it had to the one it has where it goes
  /// (0–1).
  double get grown => _grown.value;
  Size get size => Size.lerp(_from, _size, grown)!;
  Rect get rect =>
      Rect.fromCenter(center: at, width: size.width, height: size.height);

  /// Whether it is on its way, and how far it still is from its place.
  bool get moving => _x.isAnimating || _y.isAnimating;
  Offset get off => at - _to;

  /// How much of its way it has behind it (0–1); 1 where it isn't on one.
  double get way => _far == 0 ? 1 : 1 - (off.distance / _far).clamp(0.0, 1.0);

  /// Whether it flies over others now.
  bool get inTheAir => moving && off.distance > _lands;

  /// It is at [place] at once.
  void stand(Rect place) {
    _onDock = null;
    _to = place.center;
    _far = 0;
    _from = _size = place.size;
    _grown.value = 1;
    _set(place.center);
  }

  /// It stays where it is, as large as it is: a finger has it.
  void hold() {
    _onDock = null;
    _far = 0;
    _from = _size = size;
    _grown.value = 1;
    _set(at);
  }

  /// It is where the finger is.
  void follow(Offset at) => _set(at);

  /// It is [by] further, and so is its place: it goes on as it did.
  void shift(Offset by) {
    if (by == Offset.zero) return;
    final speed = Offset(_x.velocity, _y.velocity), going = moving;
    final dock = _onDock;
    // (Between the two it isn't anywhere where it could dock.)
    _onDock = null;
    _to += by;
    _set(at + by);
    _onDock = dock;
    if (going) _run(speed);
  }

  /// It sets off to [place], with [speed] (pt/s) or as fast as it is.
  /// [onDock]: once, as it docks there, [near] to it.
  void go(
    Rect place, {
    Offset? speed,
    VoidCallback? onDock,
    double near = docks,
  }) {
    final now = speed ?? Offset(_x.velocity, _y.velocity);
    if (place.size != _size) {
      _from = size;
      _size = place.size;
      _grown.value = 0;
      unawaited(
        _grown.animateWith(
          SpringSimulation(spring, 0, 1, 0, tolerance: _full, snapToEnd: true),
        ),
      );
    }
    final same = place.center == _to && speed == null;
    // (On its way to somewhere else, it has as much of that behind it as of the one
    // before.)
    final left = 1 - (moving ? way : 0);
    _to = place.center;
    if (!same) _far = left == 0 ? 0 : off.distance / left;
    if (!same || onDock != null) {
      _onDock = onDock;
      _near = near;
    }
    if (same && (moving || at == _to)) return _moved();
    _run(now);
  }

  void _run(Offset speed) {
    for (final (c, to, v) in [(_x, _to.dx, speed.dx), (_y, _to.dy, speed.dy)]) {
      if ((c.value - to).abs() < _still.distance && v.abs() < _still.velocity) {
        c.value = to;
        continue;
      }
      unawaited(
        c.animateWith(
          SpringSimulation(
            spring,
            c.value,
            to,
            v,
            tolerance: _still,
            snapToEnd: true,
          ),
        ),
      );
    }
    _moved();
  }

  void _set(Offset at) {
    _x.value = at.dx;
    _y.value = at.dy;
  }

  void _moved() {
    final dock = _onDock;
    if (dock == null || off.distance > _near) return;
    _onDock = null;
    dock();
  }

  void dispose() {
    for (final c in [_x, _y, _grown]) {
      c.dispose();
    }
  }
}

/// Something on the app's one spring ([TileBody.spring]), towards a goal that
/// may move at every moment: a simulation would begin again each time, and
/// never get anywhere.
class Sprung {
  Offset at = Offset.zero, speed = Offset.zero;

  static final _fast = math.sqrt(TileBody.spring.stiffness);

  void stand(Offset there) {
    at = there;
    speed = Offset.zero;
  }

  /// [dt] seconds later.
  void goOn(double dt, Offset goal) {
    final off = at - goal, pull = speed + off * _fast;
    final left = math.exp(-_fast * dt);
    at = goal + (off + pull * dt) * left;
    speed = (pull - (off + pull * dt) * _fast) * left;
  }

  bool standsAt(Offset goal) =>
      (at - goal).distance < 0.05 && speed.distance < 2;
}

/// Some numbers at once, each on the app's one spring towards its own goal:
/// from where it is, and as fast as it is.
class SprungRow extends ChangeNotifier {
  SprungRow(TickerProvider vsync) {
    _ticker = vsync.createTicker(_tick);
  }

  late final Ticker _ticker;
  Duration _last = Duration.zero;
  List<double> _to = const [];
  var _now = <Sprung>[];

  /// Where each of them is.
  List<double> get at => [for (final one in _now) one.at.dx];
  bool get moving => _ticker.isActive;

  /// They are [there] at once.
  void stand(List<double> there) {
    _ticker.stop();
    _to = there;
    _now = [for (final at in there) Sprung()..stand(Offset(at, 0))];
    notifyListeners();
  }

  /// They set off to [goals].
  void go(List<double> goals) {
    if (listEquals(goals, _to)) return;
    assert(goals.length == _now.length);
    _to = goals;
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = now;
    if (dt <= 0) return;
    var stands = true;
    for (final (i, one) in _now.indexed) {
      final to = Offset(_to[i], 0);
      one.goOn(dt, to);
      stands = stands && one.standsAt(to);
    }
    if (stands) return stand(_to);
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

/// The places a tile can be let go at, and which of them draws it now. None
/// draws it where it lay ([rest]) nor right beside that, however near they are
/// to each other on a small phone.
@immutable
class Magnet {
  /// Wide places: a tile is at one as soon as its middle is over it. [draws]:
  /// from this far.
  Magnet(this.places, {Offset? rest, double draws = InHand.magnet})
    : reach = [
        draws,
        if (rest != null)
          for (final place in places) _nearer * distance(place, rest),
      ].reduce(math.min);

  /// Places as big as the tile, pills: it is at one when its middle is on the
  /// middle line of that. They are measured as they are with the tile in them,
  /// so that none runs away from it as it opens.
  Magnet.pills(List<Rect> pills, {Offset? rest})
    : this([
        for (final pill in pills)
          pill.deflate(math.min(pill.width, pill.height) / 2),
      ], rest: rest);

  final List<Rect> places;
  final double reach;

  /// It has come this much nearer to a place before that draws it.
  static const _nearer = 0.6;

  /// The place it is drawn to holds it this much longer than the next one
  /// would: between two of them it never flickers.
  static const _holds = 8.0;

  /// The place that draws a tile whose middle is [at], where [now] did so
  /// before; null: none is near enough.
  int? nearest(Offset at, {int? now}) {
    int? nearest;
    var least = double.infinity;
    for (final (i, place) in places.indexed) {
      final far = distance(place, at) - (i == now ? _holds : 0);
      if (far >= math.min(least, reach)) continue;
      least = far;
      nearest = i;
    }
    return nearest;
  }

  /// How far [at] is from [place].
  static double distance(Rect place, Offset at) => Offset(
    math.max(0, math.max(place.left - at.dx, at.dx - place.right)),
    math.max(0, math.max(place.top - at.dy, at.dy - place.bottom)),
  ).distance;
}

/// What a finger does with something it carries.
@immutable
class InFinger {
  const InFinger({
    required this.onTake,
    required this.onMove,
    required this.onLet,
  });

  /// It is picked up.
  final VoidCallback onTake;

  /// The finger's way since then.
  final ValueChanged<Offset> onMove;

  /// It is let go, with the finger's speed (pt/s); null: the finger was taken
  /// from it (a call comes in).
  final ValueChanged<Offset?> onLet;
}

/// Takes hold of what lies under it the moment a finger comes down, before
/// anything that scrolls can. A finger that hardly moved has tapped ([onTap]):
/// what it picked up is let go then, too.
class Grip extends StatelessWidget {
  const Grip({
    super.key,
    required this.hand,
    required this.onTap,
    required this.child,
  });

  final InFinger hand;

  /// Null: there is nothing to pick up or to tap now.
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    gestures: {
      if (onTap != null)
        _GripRecognizer: GestureRecognizerFactoryWithHandlers<_GripRecognizer>(
          () => _GripRecognizer(debugOwner: this),
          (grip) => grip
            ..hand = hand
            ..onTap = onTap,
        ),
    },
    child: child,
  );
}

class _GripRecognizer extends OneSequenceGestureRecognizer {
  _GripRecognizer({super.debugOwner});

  InFinger? hand;
  VoidCallback? onTap;

  /// The finger that holds it, its way since it came down, and the furthest it
  /// was.
  int? _finger;
  Offset _way = Offset.zero;
  double _far = 0;
  VelocityTracker? _speed;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    // (Another finger on the same tile changes nothing.)
    if (_finger != null) return;
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
    _finger = event.pointer;
    _way = Offset.zero;
    _far = 0;
    _speed = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, Offset.zero);
    invokeCallback<void>('onTake', () => hand?.onTake());
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _finger) return;
    switch (event) {
      case PointerMoveEvent():
        _way += event.localDelta;
        _far = math.max(_far, _way.distance);
        _speed?.addPosition(event.timeStamp, _way);
        invokeCallback<void>('onMove', () => hand?.onMove(_way));
      case PointerUpEvent():
        final speed = _speed!.getVelocity().pixelsPerSecond;
        final tapped = _far < InHand.slop;
        _finger = null;
        invokeCallback<void>(
          tapped ? 'onTap' : 'onLet',
          () => tapped ? onTap?.call() : hand?.onLet(speed),
        );
      case PointerCancelEvent():
        _finger = null;
        invokeCallback<void>('onLet', () => hand?.onLet(null));
      default:
    }
    stopTrackingIfPointerNoLongerDown(event);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'grip';
}

/// A tile in a [Stack], where its [body] is; on a paper that is scrolled it
/// goes along with it ([WithPaper]). In the air it catches no touch.
class CarriedTile extends StatelessWidget {
  const CarriedTile({
    super.key,
    required this.body,
    required this.child,
    this.scroll,
    this.from = 0,
    this.window,
    this.goal,
  });

  final TileBody body;
  final Widget child;

  /// See [WithPaper].
  final ScrollController? scroll;
  final double from;

  /// The paper's window, in the stack; null: all of the tile shows.
  final Rect? window;

  /// Where a tile goes that comes onto the paper, from the foot or the hand: there it
  /// shows as far as the paper does, and until then more of it, all of it where it sets
  /// off. Null: it is on the paper, and wherever it goes it shows as far as that does.
  /// (Until 2026-12-29 every one showed as far as at its goal, from the start: a word
  /// that went to a place out of sight was gone at once.)
  final Offset? goal;

  Rect? _seen(Rect rect) {
    final goal = this.goal, window = this.window;
    if (window == null || goal == null) return window?.shift(-rect.topLeft);
    final there = window.shift(-goal), way = body.way;
    return Rect.fromLTRB(
      there.left,
      lerpDouble(math.min(there.top, -EdgeFade.reach), there.top, way)!,
      there.right,
      lerpDouble(
        math.max(there.bottom, rect.height + EdgeFade.reach),
        there.bottom,
        way,
      )!,
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: body.moves,
    builder: (context, child) {
      final rect = body.rect;
      return Positioned.fromRect(
        rect: rect,
        child: WithPaper(
          scroll: scroll,
          from: from,
          window: _seen(rect),
          child: IgnorePointer(ignoring: body.inTheAir, child: child),
        ),
      );
    },
    child: child,
  );
}

/// A sentence's places, and who is in them, as tiles are put in, moved and
/// taken out (null: an empty one).
abstract final class TileOrder {
  /// [tiles] without [tile]: those right behind it close up.
  static List<T?> without<T extends Object>(List<T?> tiles, T tile) {
    final now = List.of(tiles);
    var at = now.indexOf(tile);
    if (at < 0) return now;
    for (; at + 1 < now.length && now[at + 1] != null; at++) {
      now[at] = now[at + 1];
    }
    now[at] = null;
    return now;
  }

  /// [tiles] with [tile] at [at]. Who is there makes room: towards the next
  /// empty place behind it, or before it. If there is none, it leaves.
  static List<T?> put<T extends Object>(List<T?> tiles, T tile, int at) {
    final now = List.of(tiles);
    final behind = now.indexOf(null, at);
    final before = behind < 0 ? now.lastIndexOf(null, at) : -1;
    if (behind >= 0) {
      now.setRange(at + 1, behind + 1, List.of(now.getRange(at, behind)));
    } else if (before >= 0) {
      now.setRange(before, at, List.of(now.getRange(before + 1, at + 1)));
    }
    now[at] = tile;
    return now;
  }
}
