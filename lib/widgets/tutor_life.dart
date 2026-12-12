import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/animation.dart' show Cubic, Curves;

import 'tutor_character.dart' show TutorGesture, TutorMood;
import 'tutor_lip_sync.dart' show TutorLipSync, TutorViseme;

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

  /// The calm blinks of login and intro (the user's brief, 2026-12-08):
  /// the next one comes this long after the last blink of any kind, at
  /// random in between.
  static const calmMinGap = Duration(milliseconds: 3000);
  static const calmMaxGap = Duration(milliseconds: 6000);

  /// Calm: never two blinks closer than this, whoever sends them (a blink
  /// at a pause in his line).
  static const calmSpacing = Duration(milliseconds: 2000);

  /// Calm: a blink that came due while held comes this long after the hold
  /// ends, at random: not on the very frame his voice or a gesture stops,
  /// and soon enough to fall in the quiet between two of his lines (1.35 s
  /// at the shortest, less [VoiceActivity.tail]).
  static const calmAfterHold = (
    Duration(milliseconds: 100),
    Duration(milliseconds: 300),
  );

  /// Calm: as a hold ends (his line, a gesture), a blink is owed if this
  /// long has gone by since the last, and comes [calmAfterHold] later: people
  /// blink as they finish speaking. Without it, lines and gestures back to
  /// back could keep his eyes open 7 s and more.
  static const calmCatchUp = Duration(milliseconds: 2500);

  /// Calm: a blink held this long after the last comes on the first frame it
  /// may, with no moment's wait: between a gesture and his next line there
  /// may be less than [calmAfterHold] (0.18 s once), and the eyes would stay
  /// open through that line too.
  static const calmOverdue = Duration(milliseconds: 5000);

  /// Leaving calm while a blink is owed in a hold (the intro handing him to
  /// the home page, `TutorCharacter.handingOver`): it comes this long after,
  /// at random, once the next page has him and its controls are in; not the
  /// full wait, and not with the switch (2026-12-08: the owed blink used to
  /// land right on it).
  static const afterHandOver = (
    Duration(milliseconds: 800),
    Duration(milliseconds: 1000),
  );

  final math.Random _random;
  Duration _left = Duration.zero;
  Duration _since = const Duration(days: 1);
  bool _due = false;
  bool _held = false;

  /// The blink owed as calm ended ([afterHandOver]): a single one, as calm's
  /// are, not a pair or a partial one.
  bool _single = false;

  /// Login and intro's blinks (2026-12-08): single ones only, the next
  /// [calmMinGap] to [calmMaxGap] after the last, and one that comes due
  /// while they're held ([advance]'s `hold`: he speaks, a gesture plays)
  /// waits and comes a moment after they aren't ([calmAfterHold]). Off,
  /// they're as before.
  bool get calm => _calm;
  bool _calm = false;
  set calm(bool on) {
    if (on == _calm) return;
    // Calm ends with a blink owed in a hold (as when the intro hands him
    // over): it comes a moment after ([afterHandOver]).
    final owed = _calm && _held && (_due || _since >= calmCatchUp);
    _calm = on;
    _due = false;
    _held = false;
    _single = owed;
    _schedule();
    if (owed) {
      final (least, most) = afterHandOver;
      _left = least + (most - least) * _random.nextDouble();
    }
  }

  /// How long ago the last blink was (one of these or one played by
  /// someone else).
  Duration get sinceLast => _since;

  /// A blink, wink or double blink was played by someone else: the next
  /// random one waits its full turn.
  void played() {
    _since = Duration.zero;
    _due = false;
    _single = false;
    _schedule();
  }

  /// He has taken on [mood]. The warm smile brings a double blink of its own
  /// as it comes, which counts as one played: a random one on top of it would
  /// make three or four in a row. (Moods whose pose closes the eyes are held,
  /// see [advance].) Not when [calm]: Welcome no longer blinks by itself
  /// (2026-12-08).
  void took(TutorMood mood) {
    if (!_calm && mood == TutorMood.welcome) played();
  }

  /// Moves time on by [elapsed]; returns the blink to play now, if any: a
  /// quick pair ([doubleShare]), a partial one ([halfShare]) or one blink
  /// (only that when [calm]). [hold] (a mood that blinks by itself; when
  /// [calm], also his voice or a gesture) postpones it.
  ({bool twice, bool half})? advance(
    Duration elapsed, {
    bool talking = false,
    bool hold = false,
  }) {
    _since += elapsed;
    _left -= talking ? elapsed * talkingRate : elapsed;
    if (_calm) {
      if (hold) {
        // It stays due, for a moment after the hold ends.
        _held = true;
        if (_left <= Duration.zero) _due = true;
        return null;
      }
      final released = _held;
      _held = false;
      // A blink due in the hold, or one owed as it ends, comes a moment
      // later; at once if it's overdue.
      if (_due || (released && _since >= calmCatchUp)) {
        final due = _due;
        _due = false;
        if (_since >= calmOverdue) {
          _left = Duration.zero;
        } else {
          final (least, most) = calmAfterHold;
          final soon = least + (most - least) * _random.nextDouble();
          if (due || soon < _left) _left = soon;
          return null;
        }
      }
      if (_left > Duration.zero) return null;
      _schedule();
      _since = Duration.zero;
      return (twice: false, half: false);
    }
    if (_left > Duration.zero) return null;
    if (hold) {
      _schedule();
      return null;
    }
    _schedule();
    _since = Duration.zero;
    if (_single) {
      _single = false;
      return (twice: false, half: false);
    }
    final r = _random.nextDouble();
    return (
      twice: r < doubleShare,
      half: r >= doubleShare && r < doubleShare + halfShare,
    );
  }

  void _schedule() {
    if (_calm) {
      _left = calmMinGap + (calmMaxGap - calmMinGap) * _random.nextDouble();
      return;
    }
    // The square leans toward the shorter waits, with a few long ones.
    final t = math.pow(_random.nextDouble(), 1.4).toDouble();
    _left = minGap + (maxGap - minGap) * t;
  }
}

/// How long each gesture plays in the Rive file (its animation, 60 frames a
/// second): `Gesture nod` 78 frames, `Gesture brow flash` 31, `Gesture tilt`
/// 84, `Gesture bounce` 126, `Gesture wink` 18, `Gesture double blink` 27,
/// `Gesture blink` 9, `Gesture half blink` 15, `Nostril flare` 21.
extension TutorGestureLength on TutorGesture {
  Duration get length => switch (this) {
    TutorGesture.nod => const Duration(milliseconds: 1300),
    TutorGesture.browFlash => const Duration(milliseconds: 517),
    TutorGesture.tilt => const Duration(milliseconds: 1400),
    TutorGesture.bounce => const Duration(milliseconds: 2100),
    TutorGesture.wink => const Duration(milliseconds: 300),
    TutorGesture.doubleBlink => const Duration(milliseconds: 450),
    TutorGesture.blink => const Duration(milliseconds: 150),
    TutorGesture.halfBlink => const Duration(milliseconds: 250),
    TutorGesture.flare => const Duration(milliseconds: 350),
  };
}

/// Login and intro's gestures (the user's brief, 2026-12-08): only the ones
/// of the Lesson screen's demo, one at a time. A gesture that moves him (a
/// nod, brow flash, tilt or bounce) waits for none: one sent while another
/// still plays is dropped, as are those he doesn't make there at all (a
/// wink, a double or partial blink, a nostril flare). Feed it the face's
/// clock ([now]).
class GestureTurns {
  GestureTurns(this.now);

  final Duration Function() now;

  /// Not in login or intro: kept for lessons.
  static const banned = {
    TutorGesture.wink,
    TutorGesture.doubleBlink,
    TutorGesture.halfBlink,
    TutorGesture.flare,
  };

  /// The gestures that move him (blinks are life, not gestures).
  static bool moves(TutorGesture gesture) => switch (gesture) {
    TutorGesture.nod ||
    TutorGesture.browFlash ||
    TutorGesture.tilt ||
    TutorGesture.bounce => true,
    _ => false,
  };

  /// What a reaction (to a tap) waits for since the last gesture began, as
  /// the brief asks of all gestures; one timed to his words only waits for
  /// the last to end.
  static const reactionGap = Duration(milliseconds: 1500);

  Duration? _start, _until;

  /// Whether a gesture that moves him is playing now.
  bool get busy {
    final until = _until;
    return until != null && now() < until;
  }

  /// How long ago the last gesture that moves him began.
  Duration get sinceStart {
    final start = _start;
    return start == null ? const Duration(days: 1) : now() - start;
  }

  /// Whether [gesture] may play now.
  bool allows(TutorGesture gesture) =>
      !banned.contains(gesture) && !(moves(gesture) && busy);

  /// Whether a reaction to a tap may play now: as [allows], and
  /// [reactionGap] after the last one began.
  bool allowsReaction(TutorGesture gesture) =>
      allows(gesture) && sinceStart >= reactionGap;

  /// [gesture] plays from now.
  void played(TutorGesture gesture) {
    if (!moves(gesture)) return;
    _start = now();
    _until = _start! + gesture.length;
  }
}

/// Whether he speaks, as far as his face goes (login and intro's blinks,
/// 2026-12-08): from a voice about to speak ([TutorLipSync.expect], for at
/// most [expectFor]) or his mouth moving with a sound, until [tail] after
/// it last moved. The pauses inside a recorded line are shorter (the
/// longest, before "Ich bin Nico." in "Na, noch wach?", 0.75 s, of which
/// the mouth's lead covers 90 ms), and the quiet between two of his lines
/// longer (1.35 s at the shortest): a blink held while he spoke can come in
/// it. A voice that stalls, its shape held and nothing moving, stops
/// counting after [tail]. Feed it frame time ([advance]) and the lip sync's
/// changes ([changed]).
class VoiceActivity {
  static const tail = Duration(milliseconds: 800);
  static const expectFor = Duration(seconds: 1);

  Duration _now = Duration.zero;
  Duration? _moved, _expectedAt;
  int _serial = -1;

  void advance(Duration elapsed) => _now += elapsed;

  /// [lips] changed (its listener).
  void changed(TutorLipSync lips) {
    if (lips.viseme != TutorViseme.rest) _moved = _now;
    if (lips.expected && lips.expectSerial != _serial) {
      _serial = lips.expectSerial;
      _expectedAt = _now;
    }
  }

  /// Whether he speaks now.
  bool speaking(TutorLipSync lips) {
    final moved = _moved;
    if (moved != null && _now - moved < tail) return true;
    final at = _expectedAt;
    return lips.expected && at != null && _now - at < expectFor;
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
  int _shifts = 0;

  /// How many shifts of the eyes have started (for checks).
  int get shifts => _shifts;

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
    _shifts++;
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

/// Gestures a mood makes by itself, so one sent with it would stack on its
/// own: Proud's deep nod (its first [proudOwn]; the user's choice,
/// 2026-12-04), Reassuring's slow slight nod as it comes (its first
/// [reassuringOwn]) and Asking's head tilt, which it holds as long as it lasts
/// (2026-12-08). While a mood makes it, that gesture is skipped; later ones
/// play as usual. Feed it the face's frame time with [advance] and every mood
/// with [moodChanged].
class MoodGestures {
  /// How long Proud's own sequence takes (`Mood proud`: 150 frames). Its
  /// eyes close and open in it, so the random blinks wait too ([ownSequence]).
  static const proudOwn = Duration(milliseconds: 2500);

  /// Reassuring's nod (`Mood reassuring`: down from 0.2 s to 0.9 s, back by
  /// 1.7 s).
  static const reassuringOwn = Duration(milliseconds: 1700);

  TutorMood? _mood;
  Duration _since = Duration.zero;

  /// He has taken on [mood].
  void moodChanged(TutorMood mood) {
    _mood = mood;
    _since = Duration.zero;
  }

  /// Moves time on by [elapsed] (the face's own frames).
  void advance(Duration elapsed) => _since += elapsed;

  /// Whether Proud's own sequence (its eyes closing and opening, its nod) is
  /// playing now.
  bool get ownSequence => _mood == TutorMood.proud && _since < proudOwn;

  /// Whether [gesture] should not be played now.
  bool skips(TutorGesture gesture) => switch (gesture) {
    TutorGesture.nod => switch (_mood) {
      TutorMood.proud => _since < proudOwn,
      TutorMood.reassuring => _since < reassuringOwn,
      _ => false,
    },
    TutorGesture.tilt => _mood == TutorMood.asking,
    _ => false,
  };
}

/// Lids a mood keeps a touch lower (2026-12-08): Reassuring's, soft and calm,
/// about 12 % of their way down (the user asked for 10 to 15 %). The Rive
/// file's upper lids follow the gaze down (`gazeY`, the blink and the mood
/// lids alike, so blinks still close and open from there), so this is a share
/// of a look down that `TutorCharacter` adds to the gaze it writes; the
/// mood's own pose in the file lifts the irises most of the way back, so his
/// eyes stay on the learner and mainly the lids come down. It comes and goes
/// with the mood, over the file's blend into the mood that follows and on the
/// same curve, so lids and irises move as one.
class MoodLids {
  /// The share of a look down each mood keeps (none for the others).
  static const lowered = {TutorMood.reassuring: -0.68};

  /// The Rive file's blend into each mood (Expression layer).
  static Duration blendInto(TutorMood mood) => switch (mood) {
    TutorMood.neutral => const Duration(milliseconds: 1200),
    TutorMood.hello => const Duration(milliseconds: 120),
    TutorMood.attentive ||
    TutorMood.thinking ||
    TutorMood.encouraging ||
    TutorMood.reassuring ||
    TutorMood.asking ||
    TutorMood.proud ||
    TutorMood.welcome => const Duration(milliseconds: 300),
    _ => const Duration(milliseconds: 400),
  };

  /// The file's blends are eased in and out like this.
  static const curve = Cubic(0.42, 0, 0.58, 1);

  double _from = 0, _to = 0;
  Duration _t = Duration.zero;
  Duration _length = const Duration(milliseconds: 300);

  /// He has taken on [mood].
  void moodChanged(TutorMood mood) {
    _from = dy;
    _to = lowered[mood] ?? 0;
    _t = Duration.zero;
    _length = blendInto(mood);
  }

  /// Moves time on by [elapsed] (the face's own frames).
  void advance(Duration elapsed) {
    if (_t < _length) _t += elapsed;
  }

  /// What to add to the gaze's y now (down is negative).
  double get dy {
    final k = (_t.inMicroseconds / _length.inMicroseconds).clamp(0.0, 1.0);
    return _from + (_to - _from) * curve.transform(k);
  }

  /// Where it is going: what a settled face (reduce motion) shows at once.
  double get target => _to;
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

/// What a tap on an answer gets from him besides his glance at it (the
/// user's brief, 2026-12-08): one gesture, a quick brow flash or a small
/// nod, in turn, so no two taps in a row look alike. A "yes" to something he
/// asked always nods. The first one is either, at random.
class TapReactions {
  TapReactions({math.Random? random}) : _random = random ?? math.Random();

  static const nod = [TutorGesture.nod];
  static const brows = [TutorGesture.browFlash];

  final math.Random _random;
  List<TutorGesture>? _last;

  /// The gesture for the next tap, as a list of one. [yes]: the tap says
  /// yes to something he asked, so he nods.
  List<TutorGesture> next({bool yes = false}) {
    final last = _last;
    final kind = yes
        ? nod
        : last == null
        ? (_random.nextBool() ? nod : brows)
        : identical(last, nod)
        ? brows
        : nod;
    return _last = kind;
  }
}
