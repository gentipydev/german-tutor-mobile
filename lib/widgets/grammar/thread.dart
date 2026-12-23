import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../exercise/in_hand.dart';
import 'stage/stage_pose.dart';
import 'stage/stage_timing.dart';

/// A thread that hangs from a word's letters (2026-12-23), to be drawn to
/// another word: at rest a short one, in the hand as long as the finger is
/// away. Its end is where the finger is ([follow]). A word that draws it has it
/// almost where the rule's own line would end there, and what is between hangs
/// a little and comes after, on the app's one spring.
class Thread extends ChangeNotifier {
  Thread(TickerProvider vsync) {
    _ticker = vsync.createTicker(_tick);
  }

  late final Ticker _ticker;
  Duration _last = Duration.zero;

  /// The box of the letters it hangs from.
  Rect _hangs = Rect.zero;

  /// Where its end belongs, and how far it still is from there; the middle of
  /// it, which comes after.
  Offset _place = Offset.zero;
  Offset? _to;
  final _off = _Sprung(), _middle = _Sprung();

  /// Whether a finger has it.
  bool get held => _held;
  bool _held = false;

  /// With less motion it is where it belongs at once.
  bool calm = false;

  /// So far under its letters its end hangs at rest.
  static const rest = 9.0;
  static Offset restOf(Rect letters) =>
      letters.bottomCenter + const Offset(0, RuleLines.gap + rest);

  /// A word has it for so much of the way from the finger to where its line
  /// would end.
  static const _drawn = 0.75;

  /// Its middle comes after by no more than this.
  static const _lag = 28.0;

  Offset get end => _place + _off.at;

  Bow get bow {
    final hangs = hanging(_hangs, end);
    var late = _middle.at - hangs.middle;
    late = late * (_lag / (_lag + late.distance) / 0.75);
    return Bow(hangs.from, hangs.c1 + late, hangs.c2 + late, hangs.to);
  }

  /// A finger takes it at [at]: from now on it hangs from [letters].
  void take(Rect letters, Offset at) {
    final before = _hangs == letters ? end : restOf(letters);
    if (_hangs != letters) {
      _hangs = letters;
      _middle.stand(hanging(letters, before).middle);
    }
    _held = true;
    _to = null;
    _goTo(at, before);
  }

  /// The finger is at [at]; [to]: where the line of the word would end that
  /// draws it.
  void follow(Offset at, {Offset? to}) {
    final place = to == null ? at : Offset.lerp(at, to, _drawn)!;
    if (to == _to) {
      _place = place;
      return _go();
    }
    _to = to;
    _goTo(place, end);
  }

  /// It is let go, with the finger's [speed]: it goes back.
  void let([Offset speed = Offset.zero]) {
    if (!_held) return;
    _held = false;
    _to = null;
    _goTo(restOf(_hangs), end, speed);
  }

  /// It hangs from [letters] at rest.
  void stand(Rect letters) {
    _ticker.stop();
    _held = false;
    _hangs = letters;
    _place = restOf(letters);
    _off.stand(Offset.zero);
    _middle.stand(hanging(letters, _place).middle);
  }

  /// Its end belongs to [place] now, and comes there from [before].
  void _goTo(Offset place, Offset before, [Offset? speed]) {
    _place = place;
    _off.at = calm ? Offset.zero : before - place;
    if (speed != null) _off.speed = speed;
    _go();
  }

  void _go() {
    if (calm) {
      _off.stand(Offset.zero);
      _middle.stand(hanging(_hangs, _place).middle);
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
    notifyListeners();
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = now;
    _off.goOn(dt, Offset.zero);
    final middle = hanging(_hangs, end).middle;
    _middle.goOn(dt, middle);
    if (dt > 0 && _off.standsAt(Offset.zero) && _middle.standsAt(middle)) {
      _ticker.stop();
      _off.stand(Offset.zero);
      _middle.stand(middle);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  /// How a thread hangs between the letters in [letters] and its [end]: from
  /// under them it leaves downwards, and the more level it is, the more it
  /// hangs; to a word over them it leaves upwards.
  static Bow hanging(Rect letters, Offset end) {
    final a = letters.bottomCenter + const Offset(0, RuleLines.gap);
    final way = end - a, wide = way.dx.abs(), low = way.dy;
    final deep = (wide * 0.16 + 8).clamp(10.0, 34.0);
    final level = wide / (wide + low.abs() / 2 + 1);
    final there = (1 - (low > 0 ? low / 20 : -low / 70)).clamp(0.0, 1.0);
    final under = Bow(
      a,
      Offset.lerp(a + way / 3, a + Offset(way.dx * 0.22, deep), level)!,
      Offset.lerp(
        a + way * (2 / 3),
        Offset(end.dx - way.dx * 0.22, math.max(end.dy, a.dy) + deep * there),
        level,
      )!,
      end,
    );
    final up = StageTiming.smooth((letters.top + 4 - end.dy) / 20);
    if (up == 0) return under;
    final b = letters.topCenter - const Offset(0, 1);
    final middle = (b.dy + end.dy) / 2;
    final over = Bow(
      b,
      Offset(b.dx, middle - 6),
      Offset(end.dx, middle + 6),
      end,
    );
    return Bow.lerp(under, over, up);
  }
}

/// Something on the app's one spring (`TileBody.spring`), towards a goal that
/// may move at every moment: a simulation would begin again each time, and
/// never get anywhere.
class _Sprung {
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
