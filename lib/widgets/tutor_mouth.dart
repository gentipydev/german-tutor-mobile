import 'dart:math' as math;

import 'tutor_character.dart' show TutorMood;
import 'tutor_lip_sync.dart';

/// Turns what the lip sync says (a shape and how loud the voice is) into one
/// continuously moving mouth: the flex rig's mouth, which bones open, round
/// and spread.
///
/// - **The jaw follows the loudness** ([open]). Each shape only says how
///   much of it shows: an *a* all of it, a *t* a dip.
/// - **The lips meet on every m, b, p**, however short, and in pauses.
/// - **Three lip shapes** ([shape]): rounded (*o*, *u*, *sch*; the Rive file
///   fades the drawn rounded mouth in there), neutral (*a*) and spread (*e*,
///   *i*). Sounds that barely move the lips (*t*,
///   *d*, *n*, *l*, *s*, *f*) keep the shape around them. A shape is kept
///   for a moment before the next may come, and the lips ease from one to
///   the other, so a quick run of sounds reads as one movement.
/// - **The resting smile lets go once** as he starts to speak ([relax]) and
///   comes back when he has finished, not with every syllable. A warm mood
///   keeps more of it.
///
/// Call [advance] once per drawn frame.
class MouthMixer {
  /// How far the jaw is open: 0 closed … 1 wide open. A little below 0
  /// presses the lips together.
  double get open => _open;

  /// How the lips are shaped: −1 rounded … 0 neutral … 1 spread.
  double get shape => _shape;

  /// How far the resting smile has let go: 0 at rest … 1.
  double get relax => _relax;

  /// Whether this mouth is moving or about to: he's speaking, or his mouth
  /// hasn't finished closing and finding its smile again.
  bool get active => _active;

  /// The lips pressed together for m, b, p.
  static const pressed = -0.03;

  /// How far ahead of the sound this mouth wants its shapes. It eases into
  /// each one, so it has to start earlier than a swapped picture to arrive
  /// with the sound.
  static const lead = Duration(milliseconds: 90);

  /// The share of the resting smile that lets go in neutral speech.
  static const letGo = 0.85;

  // The longest step of time taken in one frame.
  static const _longestStep = 1 / 30;

  // How quickly the jaw follows, as the rate of a critically damped spring
  // (it gets 90 % of the way in about 4 / rate seconds): opening, closing,
  // and closing the lips for a sound that needs them shut.
  static const _opening = 40.0;
  static const _closing = 30.0;
  static const _shutting = 46.0;

  // An m, b, p: the lips count as met below this opening and stay met this
  // long; the opening before it already shrinks to this share once the
  // sound is known to be next.
  static const _met = 0.012;
  static const _meetFor = 0.035;
  static const _beforeShut = 0.6;

  // Out of a grin ([startFrom]) the jaw closes gently at first, for this
  // long, so the smile is seen to close into speech.
  static const _fromGrin = 14.0;
  static const _fromGrinFor = 0.25;

  // Lip shapes: how long one is kept at least (timed by hand, or guessed
  // from the sound), how much of a guessed one shows, how quickly the lips
  // move to the next, and the pause after which they go back to neutral.
  static const _keep = 0.08;
  static const _keepGuessed = 0.16;
  static const _guessedShare = 0.6;
  static const _shaping = 20.0;
  static const _pause = 0.15;

  // The smile: how much of it a fully warm mood keeps while he speaks, how
  // quickly it lets go and (slowly) comes back, and how long after the last
  // sound the speaking mouth stays before it does.
  static const _kept = 0.7;
  static const _relaxing = 14.0;
  static const _smiling = 6.0;
  static const _linger = 0.45;

  double _open = 0;
  double _openSpeed = 0;
  double _shape = 0;
  double _shapeSpeed = 0;
  double _shapeTarget = 0;
  double _sinceShape = _keepGuessed;
  double _closedFor = 0;
  double _relax = 0;
  double _relaxSpeed = 0;
  double _idleFor = 0;
  bool _active = false;
  bool _meeting = false;
  double _metFor = 0;
  double _gentleFor = 0;

  /// How much of the loudness-driven opening each shape shows.
  static double _share(TutorViseme viseme) => switch (viseme) {
    TutorViseme.open => 1.0,
    TutorViseme.wide => 0.78,
    TutorViseme.round => 0.75,
    TutorViseme.ee => 0.5,
    TutorViseme.tongue => 0.46,
    TutorViseme.sh => 0.45,
    TutorViseme.fv => 0.24,
    TutorViseme.closed || TutorViseme.bmp || TutorViseme.rest => 0.0,
  };

  /// The lip shape a sound asks for, or null when it keeps the one around
  /// it.
  static double? _wish(TutorViseme viseme) => switch (viseme) {
    TutorViseme.round => -0.85,
    TutorViseme.sh => -0.6,
    TutorViseme.open => 0.0,
    TutorViseme.wide => 0.45,
    TutorViseme.ee => 0.7,
    TutorViseme.rest => 0.0,
    TutorViseme.tongue ||
    TutorViseme.fv ||
    TutorViseme.closed ||
    TutorViseme.bmp => null,
  };

  static double? _wishAt(TutorViseme viseme, bool timed) =>
      timed && viseme == TutorViseme.closed ? 0.0 : _wish(viseme);

  /// The opening for a loudness [level] (0–1), before the shape's share.
  /// Even a quiet vowel opens the mouth clearly: a mouth that only parts
  /// reads as mumbling, and as a small mouth.
  static double _fromLoudness(double level) =>
      level <= 0 ? 0 : 0.24 + 0.76 * math.min(level, 1.0);

  /// Speech is about to start out of a mouth that isn't closed (a grin):
  /// begin from this pose instead of the resting one. Ignored once the
  /// mouth is moving.
  void startFrom({required double open, required double shape}) {
    if (_active) return;
    _open = open.clamp(0.0, 1.0);
    _shape = _shapeTarget = shape.clamp(-1.0, 1.0);
    _gentleFor = _fromGrinFor;
  }

  /// Moves the mouth on by [dt] seconds toward what [viseme] and the
  /// loudness [level] (0–1) ask for.
  ///
  /// - [ahead] is the shape that comes next ([TutorLipSync.aheadBy]
  ///   later), when the driver knows it.
  /// - [timed] says the shapes are timed to the words by hand. Guessed
  ///   from the sound, lip shapes show weaker and are kept longer, and a
  ///   short gap only dips the jaw.
  /// - [warmth] (0–1) is how much of the mood's smile stays in the speaking
  ///   mouth.
  void advance(
    double dt,
    TutorViseme viseme,
    double level, {
    TutorViseme? ahead,
    bool timed = true,
    double warmth = 0,
  }) {
    final speaking = viseme != TutorViseme.rest;
    if (speaking) {
      _active = true;
      _idleFor = 0;
    }
    if (!_active) return;
    // After a late frame the mouth eases on from where it was, a thirtieth
    // of a second's worth, instead of catching up in one step.
    final seconds = dt.clamp(0.0, _longestStep);
    if (!speaking) _idleFor += seconds;

    // The jaw. An m, b, p holds the lips together until they have met and
    // stayed so for a moment, even when its own time is shorter than that
    // takes.
    if (viseme == TutorViseme.bmp) _meeting = true;
    if (_meeting) {
      if (_open <= _met) _metFor += seconds;
      if (!speaking || (viseme != TutorViseme.bmp && _metFor >= _meetFor)) {
        _meeting = false;
        _metFor = 0;
      }
    }
    var target = _meeting ? pressed : _share(viseme) * _fromLoudness(level);
    if (!_meeting && ahead == TutorViseme.bmp) target *= _beforeShut;
    final shut = _meeting || (timed && viseme == TutorViseme.closed);
    final gentle = _gentleFor > 0;
    if (gentle) _gentleFor -= seconds;
    final (open, openSpeed) = _ease(
      _open,
      _openSpeed,
      target,
      _meeting
          ? _shutting
          : target > _open
          ? _opening
          : gentle
          ? _fromGrin
          : shut
          ? _shutting
          : _closing,
      seconds,
    );
    _open = open;
    _openSpeed = openSpeed;

    // The lips run a little ahead of the jaw, as real lips round before
    // the sound: they take the coming shape when it is known. A sound
    // without a shape of its own keeps the one around it. In a pause they
    // go back to neutral: at once when the pause is timed, after a moment
    // when it is guessed (it may only be the gap of a t or a k).
    _closedFor = viseme == TutorViseme.closed ? _closedFor + seconds : 0;
    _sinceShape += seconds;
    var wish =
        (ahead == null ? null : _wishAt(ahead, timed)) ??
        _wishAt(viseme, timed);
    if (_closedFor > _pause) wish = 0;
    if (wish != null &&
        wish != _shapeTarget &&
        _sinceShape >= (timed ? _keep : _keepGuessed)) {
      _shapeTarget = wish;
      _sinceShape = 0;
    }
    final (shape, shapeSpeed) = _ease(
      _shape,
      _shapeSpeed,
      _shapeTarget * (timed ? 1 : _guessedShare),
      _shaping,
      seconds,
    );
    _shape = shape;
    _shapeSpeed = shapeSpeed;

    // The smile lets go for the whole of what he says, pauses included.
    final talking = speaking || _idleFor < _linger;
    final relaxTo = talking
        ? letGo * (1 - _kept * warmth.clamp(0.0, 1.0))
        : 0.0;
    final (relax, relaxSpeed) = _ease(
      _relax,
      _relaxSpeed,
      relaxTo,
      relaxTo > _relax ? _relaxing : _smiling,
      seconds,
    );
    _relax = relax;
    _relaxSpeed = relaxSpeed;

    if (!talking &&
        _open.abs() < 0.008 &&
        _openSpeed.abs() < 0.08 &&
        _shape.abs() < 0.01 &&
        _relax < 0.01) {
      reset();
    }
  }

  /// Takes [viseme], opened by the loudness [level], at once and keeps it:
  /// a still pose for the learner to copy where nothing may move (reduce
  /// motion). [TutorViseme.rest] is the closed resting mouth.
  void hold(TutorViseme viseme, double level) {
    reset();
    if (viseme == TutorViseme.rest) return;
    _open = viseme == TutorViseme.bmp
        ? pressed
        : _share(viseme) * _fromLoudness(level);
    _shape = _shapeTarget = _wish(viseme) ?? 0;
    _relax = letGo;
    _active = true;
  }

  /// A critically damped spring: [value] moving at [speed] goes toward
  /// [target] without overshoot, [rate] being how quickly. Short steps keep
  /// it exact when a frame is late.
  static (double, double) _ease(
    double value,
    double speed,
    double target,
    double rate,
    double seconds,
  ) {
    var left = seconds;
    while (left > 1e-6) {
      final step = math.min(left, 0.008);
      final away = value - target;
      final pull = (speed + rate * away) * step;
      final decay = math.exp(-rate * step);
      value = target + (away + pull) * decay;
      speed = (speed - rate * pull) * decay;
      left -= step;
    }
    return (value, speed);
  }

  /// Back to a closed, resting mouth at once.
  void reset() {
    _open = 0;
    _openSpeed = 0;
    _shape = 0;
    _shapeSpeed = 0;
    _shapeTarget = 0;
    _sinceShape = _keepGuessed;
    _closedFor = 0;
    _relax = 0;
    _relaxSpeed = 0;
    _idleFor = 0;
    _active = false;
    _meeting = false;
    _metFor = 0;
    _gentleFor = 0;
  }
}

/// How much of [mood]'s smile stays in the flex mouth while he speaks, 0–1.
/// Without it a happy face would stop smiling to talk.
double flexWarmth(TutorMood mood) => switch (mood) {
  TutorMood.delighted => 0.75,
  TutorMood.happy || TutorMood.greeting => 0.65,
  TutorMood.amused || TutorMood.proud => 0.55,
  TutorMood.welcome => 0.5,
  TutorMood.encouraging => 0.45,
  TutorMood.hello => 0.3,
  TutorMood.asking => 0.25,
  TutorMood.explaining || TutorMood.reassuring => 0.15,
  TutorMood.neutral || TutorMood.attentive || TutorMood.thinking => 0.0,
};

/// What the face is sent, frame by frame: whether the flex mouth shows
/// ([showing], the Rive viseme [visemeName]) or the mood's own mouth, and the
/// flex mouth's three numbers.
///
/// It shows from his first sound until his mouth has closed and found its
/// smile again. The two mouths swap in one frame, which can't be seen when
/// both are the closed resting mouth. So when the mood's own mouth is
/// something else, a grin or the hello's smile, the flex mouth stays, as a
/// closed smile, until the mood's mouth is the resting one again; and out of
/// a grin it starts as an open smile.
class FlexMouth {
  /// The Rive viseme that shows the flex mouth.
  static const visemeName = 'flex';

  /// Moods whose own mouth is a grin while he isn't speaking.
  static const grins = {
    TutorMood.happy,
    TutorMood.delighted,
    TutorMood.amused,
    TutorMood.greeting,
  };

  // How long the mood's own mouth is still something other than the
  // resting mouth: after a grin mood ends (the Rive file's smile fade, 1.77
  // s, and its blend), from the start of the hello (its smile with teeth,
  // 3.8 s of its 4.6), and after a hello is dropped (its settle).
  static const _grinFade = 2.0;
  static const _helloSmile = 3.9;
  static const _helloSettle = 0.3;

  // The pose speech starts from out of a grin: an open smile.
  static const _grinOpen = 0.27;
  static const _grinShape = 1.0;

  /// How long the mouth is kept for a voice that was announced
  /// ([TutorLipSync.expect]) and hasn't made a sound.
  static const _expectFor = 1.0;

  final _mixer = MouthMixer();
  bool _showing = false;
  double _fading = 0;
  double _hello = 0;
  double _expecting = 0;
  int _expectSerial = 0;

  /// Whether the flex mouth is the one showing.
  bool get showing => _showing;

  double get jawOpen => _mixer.open;
  double get lipShape => _mixer.shape;
  double get lipRelax => _mixer.relax;

  /// He has gone from one mood to another.
  void moodChanged(TutorMood from, TutorMood to) {
    if (to == TutorMood.hello) {
      _hello = _helloSmile;
    } else if (from == TutorMood.hello) {
      _hello = math.min(_hello, _helloSettle);
    }
    if (grins.contains(from) && !grins.contains(to)) _fading = _grinFade;
  }

  /// Moves the mouth on by [seconds] toward what [lipSync] says, in [mood].
  void advance(double seconds, TutorLipSync lipSync, TutorMood mood) {
    final dt = seconds.clamp(0.0, 0.1);
    if (_fading > 0) _fading -= dt;
    if (_hello > 0) _hello -= dt;
    final viseme = lipSync.viseme;
    if (viseme != TutorViseme.rest && !_showing && grins.contains(mood)) {
      _mixer.startFrom(open: _grinOpen, shape: _grinShape);
    }
    final ahead = lipSync.ahead;
    _mixer.advance(
      dt,
      viseme,
      lipSync.opening,
      ahead: ahead,
      // A held pose is deliberate: its shape shows fully, as a timed one.
      timed: ahead != null || lipSync.held,
      warmth: flexWarmth(mood),
    );
    // A voice that is about to speak takes the mouth at once, closed: the
    // flex mouth at rest is the resting mouth, so nothing shows, and the
    // mood's own mouth can't start something his first word would cut off.
    // Not out of a grin: there the first sound opens from the grin itself.
    if (!lipSync.expected) {
      _expecting = 0;
    } else if (lipSync.expectSerial != _expectSerial) {
      _expectSerial = lipSync.expectSerial;
      _expecting = _expectFor;
    } else if (_expecting > 0) {
      _expecting -= dt;
    }
    final waiting = _expecting > 0 && !grins.contains(mood);
    final moodsOwn = grins.contains(mood) || _fading > 0 || _hello > 0;
    _showing = _mixer.active || waiting || (_showing && moodsOwn);
  }

  /// With reduce motion: the pose [lipSync] holds (a drill's rounded mouth),
  /// at once and still; anything not held is the mood's own mouth.
  void hold(TutorLipSync lipSync) {
    if (!lipSync.held || lipSync.viseme == TutorViseme.rest) {
      reset();
      return;
    }
    _mixer.hold(lipSync.viseme, lipSync.opening);
    _showing = true;
  }

  /// The mood's own mouth again, at once.
  void reset() {
    _mixer.reset();
    _showing = false;
    _expecting = 0;
  }
}
