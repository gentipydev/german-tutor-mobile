import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/animation.dart' show Curves;

import 'tutor_character.dart' show TutorGesture, TutorMood;

/// When the face blinks on its own: at random, as people do, instead of in
/// the Rive file's fixed 20 s pattern. Feed it frame time with [advance].
///
/// Reduce motion doesn't use it: there the Rive pattern stays in charge, so
/// a settled face rests with its eyes open.
class TutorBlinks {
  TutorBlinks({math.Random? random}) : _random = random ?? math.Random() {
    _schedule();
  }

  /// Shortest and longest wait between two blinks.
  static const minGap = Duration(milliseconds: 2200);
  static const maxGap = Duration(milliseconds: 6000);

  /// People blink a little more often while they talk.
  static const talkingRate = 1.25;

  /// Share of the blinks that come as a quick pair.
  static const doubleShare = 0.12;

  /// Share of the blinks that stop half way (a partial blink, as people
  /// now and then make; since 2026-12-07).
  static const halfShare = 0.17;

  final math.Random _random;
  Duration _left = Duration.zero;
  Duration _since = const Duration(days: 1);

  /// How long ago the last blink was (one of these or one played by
  /// someone else).
  Duration get sinceLast => _since;

  /// A blink, wink or double blink was played by someone else: the next
  /// random one waits its full turn.
  void played() {
    _since = Duration.zero;
    _schedule();
  }

  /// He has taken on [mood]. The warm smile brings a double blink of its own
  /// as it comes, which counts as one played: a random one on top of it would
  /// make three or four in a row. (Moods whose pose closes the eyes are held,
  /// see [advance].)
  void took(TutorMood mood) {
    if (mood == TutorMood.welcome) played();
  }

  /// Moves time on by [elapsed]; returns the blink to play now, if any: a
  /// quick pair ([doubleShare]), a partial one ([halfShare]) or one blink.
  /// [hold] (a mood that blinks by itself) postpones it.
  ({bool twice, bool half})? advance(
    Duration elapsed, {
    bool talking = false,
    bool hold = false,
  }) {
    _since += elapsed;
    _left -= talking ? elapsed * talkingRate : elapsed;
    if (_left > Duration.zero) return null;
    _schedule();
    if (hold) return null;
    _since = Duration.zero;
    final r = _random.nextDouble();
    return (
      twice: r < doubleShare,
      half: r >= doubleShare && r < doubleShare + halfShare,
    );
  }

  void _schedule() {
    // The square leans toward the shorter waits, with a few long ones.
    final t = math.pow(_random.nextDouble(), 1.4).toDouble();
    _left = minGap + (maxGap - minGap) * t;
  }
}

/// The life in a face that has nothing else to do, so it is never quite
/// still: a slow sway of the head, and small shifts of the eyes that come
/// back to the learner. Both are meant to go unnoticed; what is seen is only
/// that he is alive. Feed it frame time with [advance]; `TutorCharacter`
/// adds [sway] to the head's turn and [eyes] to the gaze.
///
/// Reduce motion doesn't use it.
class TutorIdle {
  TutorIdle({math.Random? random}) : _random = random ?? math.Random() {
    _phaseSlow = _random.nextDouble() * 2 * math.pi;
    _phaseFast = _random.nextDouble() * 2 * math.pi;
    _nextShift = _gap();
  }

  /// The most the head turns either way (share of a full turn; the Rive
  /// file moves the head 12 units for a full one, so about 1.2).
  static const swayReach = 0.1;

  /// The sway is two slow waves of different lengths on top of each other,
  /// so it passes through the centre again and again without repeating.
  static const swaySlow = Duration(milliseconds: 11900);
  static const swayFast = Duration(milliseconds: 7300);
  static const swaySlowShare = 0.6;

  /// It grows from nothing over this long, so a face doesn't start off
  /// centre.
  static const swayIn = Duration(seconds: 2);

  /// A shift of the eyes starts this long after the one before.
  static const minShiftGap = Duration(milliseconds: 1500);
  static const maxShiftGap = Duration(milliseconds: 3000);

  /// How long the eyes stay there before they come back.
  static const minShiftHold = Duration(milliseconds: 300);
  static const maxShiftHold = Duration(milliseconds: 800);

  /// How far a shift goes (share of the eyes' range): aside, up, down.
  static const minShiftSide = 0.1;
  static const maxShiftSide = 0.22;
  static const maxShiftUp = 0.08;
  static const maxShiftDown = 0.03;

  /// Share of the shifts that go toward what is on the page (the question's
  /// answers, the buttons), when the page says where that is; how much of
  /// the way there, and the most that may be (looking down lowers the lids,
  /// which idly reads as sleepy).
  static const interestShare = 0.2;
  static const interestPart = 0.35;
  static const interestReach = 0.3;
  static const interestHold = Duration(milliseconds: 250);

  /// The eyes' easing: a little softer than a glance's ([TutorLook.eyeEase]),
  /// still a quick jump as real eyes make (it was 90 ms until 2026-12-07).
  static const eyeEase = Duration(milliseconds: 25);

  final math.Random _random;
  late final double _phaseSlow, _phaseFast;
  Duration _clock = Duration.zero;
  Duration _nextShift = Duration.zero;
  Duration? _shiftEnds;
  Offset _aim = Offset.zero;
  Offset _eyes = Offset.zero;

  /// What to add to the head's turn (−[swayReach]..[swayReach]).
  double get sway {
    final t = _clock.inMicroseconds;
    double wave(Duration length, double phase) =>
        math.sin(2 * math.pi * t / length.inMicroseconds + phase);
    final grown = (t / swayIn.inMicroseconds).clamp(0.0, 1.0);
    final soft = grown * grown * (3 - 2 * grown);
    final both =
        swaySlowShare * wave(swaySlow, _phaseSlow) +
        (1 - swaySlowShare) * wave(swayFast, _phaseFast);
    return swayReach * soft * both;
  }

  /// What to add to the gaze.
  Offset get eyes => _eyes;

  /// Moves time on by [elapsed]. With [eyesFree] false something else has
  /// his eyes (a glance, a touch, a moment of the page's): the shift ends,
  /// and the next waits its turn from when they are free again. [interest]
  /// is where the page's own things are, as a look point.
  void advance(Duration elapsed, {bool eyesFree = true, Offset? interest}) {
    _clock += elapsed;
    if (!eyesFree) {
      _aim = Offset.zero;
      _shiftEnds = null;
      _nextShift = _clock + _gap();
    } else if (_shiftEnds case final ends? when _clock >= ends) {
      _aim = Offset.zero;
      _shiftEnds = null;
    } else if (_shiftEnds == null && _clock >= _nextShift) {
      _shift(interest);
    }
    final k = 1 - math.exp(-elapsed.inMicroseconds / eyeEase.inMicroseconds);
    final next = _eyes + (_aim - _eyes) * k;
    _eyes = (next - _aim).distance < 0.002 ? _aim : next;
  }

  void _shift(Offset? interest) {
    var hold = _between(minShiftHold, maxShiftHold);
    if (interest != null && _random.nextDouble() < interestShare) {
      final part = interest * interestPart;
      _aim = Offset(
        part.dx.clamp(-interestReach, interestReach),
        part.dy.clamp(-interestReach, interestReach),
      );
      hold += interestHold;
    } else {
      final side =
          minShiftSide + (maxShiftSide - minShiftSide) * _random.nextDouble();
      final up =
          -maxShiftDown + (maxShiftUp + maxShiftDown) * _random.nextDouble();
      _aim = Offset(_random.nextBool() ? side : -side, up);
    }
    _shiftEnds = _clock + hold;
    _nextShift = _clock + _gap();
  }

  Duration _gap() => _between(minShiftGap, maxShiftGap);

  Duration _between(Duration a, Duration b) =>
      a + (b - a) * _random.nextDouble();
}

/// The eyes' share in a nod: they dip a little with the head and come back
/// with it, the way a real nod's gaze follows the pitch. The Rive file's nod
/// moves the head ([down] then [back], eased in and out both ways); this
/// follows the same curve on the gaze, [delay] behind, so the irises, the
/// upper lids and the brows go down a touch (the file's look-down rig).
/// `TutorCharacter` adds [dy] to the gaze it writes; a mood that may not look
/// down ([TutorCharacter]'s eye budget) keeps its eyes where they are.
class NodGaze {
  /// How far the eyes go, as a share of a full look down.
  static const depth = 0.18;

  /// The Rive nod's two halves (`Gesture nod`: 36 + 42 frames at 60 fps).
  static const down = Duration(milliseconds: 600);
  static const back = Duration(milliseconds: 700);

  /// The eyes follow the head a hair later.
  static const delay = Duration(milliseconds: 30);

  static Duration get length => delay + down + back;

  Duration? _t;

  /// Whether the eyes are in a nod now.
  bool get playing => _t != null;

  /// A nod begins. As in the Rive file, a nod while one plays is ignored:
  /// returns false then and changes nothing.
  bool start() {
    if (_t != null) return false;
    _t = Duration.zero;
    return true;
  }

  /// Moves time on by [elapsed].
  void advance(Duration elapsed) {
    final t = _t;
    if (t == null) return;
    final now = t + elapsed;
    _t = now >= length ? null : now;
  }

  void reset() => _t = null;

  /// What to add to the gaze's y now (down is negative).
  double get dy {
    final t = _t;
    if (t == null || t <= delay) return 0;
    final s = (t - delay).inMicroseconds;
    final d = down.inMicroseconds;
    if (s < d) {
      return -depth * Curves.easeInOut.transform(s / d);
    }
    final r = ((s - d) / back.inMicroseconds).clamp(0.0, 1.0);
    return -depth * (1 - Curves.easeInOut.transform(r));
  }
}

/// Proud brings a slow, deep nod of its own (the Rive file's `Mood proud`,
/// its first [own] seconds). A nod sent with it would stack on that one, so
/// while it plays a nod is skipped; later nods play as usual. Feed it the
/// face's frame time with [advance] and every mood with [moodChanged].
class ProudNod {
  /// How long Proud's own sequence takes (`Mood proud`: 156 frames).
  static const own = Duration(milliseconds: 2600);

  Duration? _since;

  /// He has taken on [mood].
  void moodChanged(TutorMood mood) =>
      _since = mood == TutorMood.proud ? Duration.zero : null;

  /// Moves time on by [elapsed] (the face's own frames).
  void advance(Duration elapsed) {
    final since = _since;
    if (since == null) return;
    final now = since + elapsed;
    _since = now >= own ? null : now;
  }

  /// Whether [gesture] should not be played now.
  bool skips(TutorGesture gesture) =>
      gesture == TutorGesture.nod && _since != null;
}

/// When his nostrils may widen ([TutorGesture.flare]): with the breath he
/// takes before he speaks and on a word he leans on, but not more often
/// than every [gap], so not twice in a sentence.
class TutorFlares {
  /// With a [clock] the gap is measured on it (the live lesson's director
  /// has one); without, by a timer, which [dispose] cancels.
  TutorFlares({this._clock});

  static const gap = Duration(milliseconds: 2500);

  /// He breathes in this long before his first word.
  static const inhaleLead = Duration(milliseconds: 250);

  final Duration Function()? _clock;
  Duration? _last;
  Timer? _wait;

  /// Whether one may play now; if so, it counts as played.
  bool take() {
    final clock = _clock;
    if (clock == null) {
      if (_wait?.isActive == true) return false;
      _wait = Timer(gap, () {});
      return true;
    }
    final now = clock();
    final last = _last;
    if (last != null && now - last < gap) return false;
    _last = now;
    return true;
  }

  void dispose() => _wait?.cancel();
}

/// What a tap on an answer gets from him besides his glance at it: a nod, a
/// brow flash, both, or now and then nothing more. Never the same twice
/// running, so no two taps in a row look alike.
class TapReactions {
  TapReactions({math.Random? random}) : _random = random ?? math.Random();

  static const both = [TutorGesture.nod, TutorGesture.browFlash];
  static const nod = [TutorGesture.nod];
  static const brows = [TutorGesture.browFlash];
  static const glanceOnly = <TutorGesture>[];

  /// The kinds and how often each comes (shares of ten).
  static const kinds = [(both, 3), (nod, 3), (brows, 3), (glanceOnly, 1)];

  final math.Random _random;
  List<TutorGesture>? _last;

  /// The gestures for the next tap. [yes]: the tap says yes to something he
  /// asked, so he nods whatever else.
  List<TutorGesture> next({bool yes = false}) {
    final open = [
      for (final (kind, share) in kinds)
        if (!identical(kind, _last) &&
            (!yes || kind.contains(TutorGesture.nod)))
          (kind, share),
    ];
    var at = _random.nextInt(open.fold(0, (sum, k) => sum + k.$2));
    for (final (kind, share) in open) {
      if ((at -= share) < 0) return _last = kind;
    }
    return _last = open.last.$1;
  }
}
