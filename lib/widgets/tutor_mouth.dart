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
  static const guessedShare = 0.6;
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
      _shapeTarget * (timed ? 1 : guessedShare),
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

/// One of the eight mouth pictures (the set of 2026-12-03). The Rive file
/// shows exactly one at a time and swaps them in one frame.
enum MouthPicture {
  /// Closed, relaxed: silence and m, b, p.
  rest('flex'),

  /// Slightly open: most speech sounds.
  halfOpen('half_open'),

  /// Fully open: a.
  openAh('open_ah'),

  /// Upper teeth on the lower lip: f, v, w.
  fv('fv'),

  /// Lightly rounded: sch, and an o or u on its way in and out.
  halfRound('half_round'),

  /// Fully rounded: o, ö, ü, u.
  roundO('round_o'),

  /// A smile with the teeth together.
  smileTeeth('smile_teeth'),

  /// An open smile.
  smileOpen('smile_open');

  const MouthPicture(this.visemeName);

  /// The value of the Rive file's `viseme` that shows this picture while he
  /// speaks. The resting mouth's is `flex`, from the mouth these pictures
  /// replaced: "speaking, lips closed".
  final String visemeName;

  /// The pictures this one is swapped with directly. Any other change goes
  /// by way of one of these, so the mouth never jumps between two shapes
  /// that have nothing in common. (The set's own order, and one bridge
  /// between the half shapes so an *a* can turn into an *o* without the
  /// lips closing.)
  Set<MouthPicture> get next => switch (this) {
    rest => const {halfOpen, halfRound, fv, smileTeeth},
    halfOpen => const {rest, openAh, halfRound, fv},
    openAh => const {halfOpen},
    fv => const {rest, halfOpen},
    halfRound => const {rest, roundO, halfOpen},
    roundO => const {halfRound},
    smileTeeth => const {rest, smileOpen},
    smileOpen => const {smileTeeth},
  };

  /// The first step from this picture toward [to]: along the shortest way
  /// that doesn't close the lips in between, if there is one (an f turns
  /// into an o by the half open mouth, not by the closed one).
  MouthPicture toward(MouthPicture to) {
    if (to == this || next.contains(to)) return to;
    return _firstStep(to, closing: false) ??
        _firstStep(to, closing: true) ??
        to;
  }

  // Breadth first over eight pictures.
  MouthPicture? _firstStep(MouthPicture to, {required bool closing}) {
    final from = <MouthPicture, MouthPicture>{};
    final queue = [this];
    for (var i = 0; i < queue.length; i++) {
      for (final n in queue[i].next) {
        if (n == this || from.containsKey(n)) continue;
        if (n == rest && n != to && !closing) continue;
        from[n] = queue[i];
        if (n == to) {
          var step = n;
          while (from[step] != this) {
            step = from[step]!;
          }
          return step;
        }
        queue.add(n);
      }
    }
    return null;
  }
}

/// Picks the picture for what [MouthMixer] is doing: the mixer keeps all of
/// the timing (when the jaw opens and closes, when the lips round), this
/// only names the drawing that shows it.
///
/// - Below [opens] the mouth is the resting one, so the lips part and meet
///   on the same frames as the mixer's opening crosses that line.
/// - Open, it is *half open*; an *a* that opens wide is *open ah*; rounded
///   lips are *half round* and, for an o or u that is held, *round o*; an
///   f, v or w is *fv*.
/// - In a mood that grins it is the two smiles instead.
/// - A change goes through neighbouring pictures ([MouthPicture.next]), each
///   kept for at least [_kept] seconds. Closing is never held back.
class MouthPictures {
  /// The opening above which the lips have parted, and the one below which
  /// they have met again: either side of where the bending mouth these
  /// pictures replaced read as open in a recording (0.11: 6 px of gap on
  /// the sign-in page), so openings and closings land on the frames they
  /// did. Between the two the mouth stays as it is: a quiet t or sch hovers
  /// there and would flicker.
  static const opens = 0.115;
  static const stays = 0.09;

  // An a opens wide above the first and stays so down to the second.
  static const _wide = 0.55;
  static const _wideStays = 0.45;

  // The lips count as rounded from the first (where the rounded picture
  // came in until now) back to the second.
  static const _rounds = -0.26;
  static const _roundStays = -0.2;

  // An o is fully rounded from this share of its lip shape on, with the jaw
  // this far open; and stays so down to the second pair.
  static const _deep = 0.7;
  static const _deepOpen = 0.30;
  static const _deepStays = 0.6;
  static const _deepOpenStays = 0.22;

  // An open smile from this opening, back to a smile with teeth below the
  // second.
  static const _smiles = 0.25;
  static const _smileStays = 0.18;

  // How long an f, v, w has to be the sound before its picture comes (a
  // w that is only passed through stays the mouth around it).
  static const _fvAfter = 0.03;

  // The shortest time a picture is kept before the next may come, and the
  // shortest the lips stay met (lips that met for one frame would flicker;
  // longer would hold an opening back).
  static const _kept = 0.05;
  static const _met = 0.03;

  MouthPicture _picture = MouthPicture.rest;
  double _since = _kept;
  double _fvFor = 0;
  bool _oNotSch = false;

  /// The picture that shows.
  MouthPicture get picture => _picture;

  /// The picture a still pose asks for, with nothing before it.
  static MouthPicture still(
    TutorViseme viseme,
    double open,
    double shape, {
    bool grin = false,
  }) {
    if (viseme == TutorViseme.rest || viseme == TutorViseme.bmp) {
      return MouthPicture.rest;
    }
    if (grin) {
      return open >= _smiles ? MouthPicture.smileOpen : MouthPicture.smileTeeth;
    }
    if (viseme == TutorViseme.fv) return MouthPicture.fv;
    if (viseme == TutorViseme.round) return MouthPicture.roundO;
    if (shape <= _rounds) return MouthPicture.halfRound;
    if (open < opens) return MouthPicture.rest;
    return viseme == TutorViseme.open && open >= _wide
        ? MouthPicture.openAh
        : MouthPicture.halfOpen;
  }

  /// Moves on by [seconds]: the sound is [viseme], the mixer's jaw is at
  /// [open] and its lips at [shape]. [timed] as for [MouthMixer.advance];
  /// [grin] in a mood whose own mouth is a grin.
  MouthPicture advance(
    double seconds,
    TutorViseme viseme,
    double open,
    double shape, {
    required bool timed,
    bool grin = false,
  }) {
    _since += seconds;
    _fvFor = viseme == TutorViseme.fv ? _fvFor + seconds : 0;
    if (viseme == TutorViseme.round) _oNotSch = true;
    if (viseme == TutorViseme.sh) _oNotSch = false;
    final want = _want(viseme, open, shape, timed: timed, grin: grin);
    if (want == _picture) return _picture;
    // The lips close at once, on the frame the mixer says. Every other
    // change takes one step and waits its turn: a picture is kept for a
    // moment, the closed mouth too (lips that met for one frame flicker).
    final step = want == MouthPicture.rest && !_smiling
        ? want
        : _picture.toward(want);
    final kept = _picture == MouthPicture.rest ? _met : _kept;
    if (step != MouthPicture.rest && _since < kept) return _picture;
    _picture = step;
    _since = 0;
    return _picture;
  }

  bool get _smiling =>
      _picture == MouthPicture.smileOpen || _picture == MouthPicture.smileTeeth;

  MouthPicture _want(
    TutorViseme viseme,
    double open,
    double shape, {
    required bool timed,
    required bool grin,
  }) {
    final wasOpen = _picture != MouthPicture.rest;
    if (grin) {
      // The lips meet on an m, b, p; everything else is one of the smiles.
      if (viseme == TutorViseme.bmp && open < opens) return MouthPicture.rest;
      final wide = _picture == MouthPicture.smileOpen
          ? open >= _smileStays
          : open >= _smiles;
      return wide ? MouthPicture.smileOpen : MouthPicture.smileTeeth;
    }
    if (open < (wasOpen ? stays : opens)) return MouthPicture.rest;
    final rounded =
        _picture == MouthPicture.halfRound || _picture == MouthPicture.roundO;
    if (shape <= (rounded ? _roundStays : _rounds)) {
      final depth = -shape / (timed ? 1 : MouthMixer.guessedShare);
      final held = _picture == MouthPicture.roundO;
      final deep =
          _oNotSch &&
          depth >= (held ? _deepStays : _deep) &&
          open >= (held ? _deepOpenStays : _deepOpen);
      return deep ? MouthPicture.roundO : MouthPicture.halfRound;
    }
    if (viseme == TutorViseme.fv &&
        (_picture == MouthPicture.fv || _fvFor >= _fvAfter)) {
      return MouthPicture.fv;
    }
    if (viseme == TutorViseme.open &&
        open >= (_picture == MouthPicture.openAh ? _wideStays : _wide)) {
      return MouthPicture.openAh;
    }
    return MouthPicture.halfOpen;
  }

  /// Takes [picture] at once.
  void set(MouthPicture picture) {
    _picture = picture;
    _since = 0;
  }

  /// The resting mouth again, at once.
  void reset() {
    _picture = MouthPicture.rest;
    _since = _kept;
    _fvFor = 0;
    _oNotSch = false;
  }
}

/// What the face is sent, frame by frame: whether the speaking mouth shows
/// ([showing]) or the mood's own mouth, which of the eight pictures it is
/// ([picture], the Rive viseme [visemeName]), and the three numbers the
/// head's jaw and the mouth's corners still follow.
///
/// It shows from his first sound until his mouth has closed. The speaking
/// mouth and the mood's swap in one frame, which can't be seen when both
/// are the resting mouth. So when the mood's own mouth is something else:
///
/// - **a grin**: he speaks with the two smiles, and when he has finished
///   the smile with teeth hands over to the mood's open smile; a grin that
///   begins while he is silent comes by way of the smile with teeth too;
/// - **the hello's smile, or a grin that is fading**: the speaking mouth
///   stays, closed, until the mood's mouth is the resting one again.
class FlexMouth {
  /// Moods whose own mouth is a grin while he isn't speaking.
  static const grins = {
    TutorMood.happy,
    TutorMood.delighted,
    TutorMood.amused,
    TutorMood.greeting,
  };

  // How long the mood's own mouth is still something other than the
  // resting mouth: after a grin mood ends (the Rive file's smile fade: the
  // open smile, the smile with teeth, 0.6 s together), from the start of
  // the hello (its smiles, 3.33 s of its 4.6), and after a hello is dropped.
  static const _grinFade = 0.7;
  static const _helloSmile = 3.4;
  static const _helloSettle = 0.3;

  // The pose speech starts from out of a grin: an open smile.
  static const _grinOpen = 0.27;
  static const _grinShape = 0.0;

  // How long the smile with teeth shows on the way into a grin, and on the
  // way back to the mood's open smile after he has spoken.
  static const _through = 0.085;

  /// How long the mouth is kept for a voice that was announced
  /// ([TutorLipSync.expect]) and hasn't made a sound.
  static const _expectFor = 1.0;

  final _mixer = MouthMixer();
  final _pictures = MouthPictures();
  bool _showing = false;
  double _fading = 0;
  double _hello = 0;
  double _expecting = 0;
  int _expectSerial = 0;
  double _onset = 0;
  double _handing = 0;

  /// Whether the speaking mouth is the one showing.
  bool get showing => _showing;

  /// The picture the speaking mouth is, while it shows.
  MouthPicture get picture => _pictures.picture;

  /// The Rive file's `viseme`: the picture's value while the speaking mouth
  /// shows, `rest` while the mood's own mouth does.
  String get visemeName =>
      _showing ? _pictures.picture.visemeName : TutorViseme.rest.name;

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
    final grinned = grins.contains(from);
    final grinning = grins.contains(to);
    if (grinned && !grinning) _fading = _grinFade;
    if (grinning && !grinned && !_showing) {
      // The mood's open smile comes by way of the smile with teeth.
      _pictures.set(MouthPicture.smileTeeth);
      _onset = _through;
      _showing = true;
    }
  }

  /// Moves the mouth on by [seconds] toward what [lipSync] says, in [mood].
  void advance(double seconds, TutorLipSync lipSync, TutorMood mood) {
    final dt = seconds.clamp(0.0, 0.1);
    if (_fading > 0) _fading -= dt;
    if (_hello > 0) _hello -= dt;
    final grin = grins.contains(mood);
    final viseme = lipSync.viseme;
    if (viseme != TutorViseme.rest && !_mixer.active && grin) {
      // His first sound opens from the mood's own mouth, the open smile.
      _mixer.startFrom(open: _grinOpen, shape: _grinShape);
      _pictures.set(MouthPicture.smileOpen);
    }
    final ahead = lipSync.ahead;
    // A held pose is deliberate: its shape shows fully, as a timed one.
    final timed = ahead != null || lipSync.held;
    _mixer.advance(
      dt,
      viseme,
      lipSync.opening,
      ahead: ahead,
      timed: timed,
      warmth: flexWarmth(mood),
    );
    // A voice that is about to speak takes the mouth at once, closed: the
    // speaking mouth at rest is the resting mouth, so nothing shows, and
    // the mood's own mouth can't start something his first word would cut
    // off. Not out of a grin: there the first sound opens from the grin
    // itself.
    if (!lipSync.expected) {
      _expecting = 0;
    } else if (lipSync.expectSerial != _expectSerial) {
      _expectSerial = lipSync.expectSerial;
      _expecting = _expectFor;
    } else if (_expecting > 0) {
      _expecting -= dt;
    }
    final waiting = _expecting > 0 && !grin;
    final moodsOwn = _fading > 0 || _hello > 0;
    if (_mixer.active) {
      _pictures.advance(
        dt,
        viseme,
        _mixer.open,
        _mixer.shape,
        timed: timed,
        grin: grin,
      );
      _showing = true;
      _onset = 0;
      _handing = 0;
    } else if (_onset > 0) {
      _onset -= dt;
      if (_onset <= 0 || !grin) _release();
    } else if (_showing && grin) {
      // He has finished speaking in a grin: the smile with teeth, a moment,
      // then the mood's own open smile.
      final picture = _pictures.advance(
        dt,
        TutorViseme.closed,
        0,
        0,
        timed: true,
        grin: true,
      );
      if (picture == MouthPicture.smileTeeth) _handing += dt;
      if (_handing >= _through) _release();
    } else {
      _pictures.advance(dt, TutorViseme.rest, 0, 0, timed: true);
      _showing = waiting || (_showing && moodsOwn);
      if (!_showing) _pictures.reset();
    }
  }

  void _release() {
    _showing = false;
    _onset = 0;
    _handing = 0;
    _pictures.reset();
  }

  /// With reduce motion: the pose [lipSync] holds (a drill's rounded mouth),
  /// at once and still; anything not held is the mood's own mouth.
  void hold(TutorLipSync lipSync) {
    if (!lipSync.held || lipSync.viseme == TutorViseme.rest) {
      reset();
      return;
    }
    _mixer.hold(lipSync.viseme, lipSync.opening);
    _pictures.set(
      MouthPictures.still(lipSync.viseme, _mixer.open, _mixer.shape),
    );
    _onset = 0;
    _handing = 0;
    _showing = true;
  }

  /// The mood's own mouth again, at once.
  void reset() {
    _mixer.reset();
    _release();
    _expecting = 0;
  }
}
