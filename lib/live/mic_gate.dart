import 'dart:math' as math;

/// What to do with one piece of the microphone's sound ([MicGate.hear]).
enum MicPiece {
  /// It goes to the tutor: none of his voice is in it, or it's the learner's
  /// turn.
  open,

  /// It goes to the tutor although he is talking: too loud to be his echo.
  through,

  /// The learner has been talking over him for long enough: he stops.
  bargeIn,

  /// Silence goes in its place: it holds the tutor's own voice.
  silence,
}

/// Keeps the tutor's voice, out of the phone's speaker and back into its
/// microphone, from reaching the tutor as if the learner had said it, and
/// lets every word of the learner's through that it can.
///
/// While his voice may be in the microphone, silence is sent instead, except:
///
/// - **The learner was speaking first.** His "Mhm" within their sentence takes
///   no word from it: the microphone stays open for [overlap], or until they
///   stop.
/// - **It is louder than his echo gets.** After [bargeInFor] of that, the
///   learner is talking over him.
/// - **They wear headphones** ([headphones]), and none of it comes back.
///
/// Each piece is decided on as it comes and keeps its length: sound held back
/// and sent later would move everything after it.
class MicGate {
  /// His voice can be in a piece of the microphone up to this long after he
  /// was heard: through the speaker, the room and the microphone.
  static const echoWithin = Duration(milliseconds: 400);

  static const overlap = Duration(milliseconds: 900);
  static const bargeInFor = Duration(milliseconds: 260);

  /// How far above his usual echo the learner surely is: over his voice, just
  /// after it, and while both may be speaking. Measured with his real voice in
  /// three made rooms (2026-12-22): over his voice, 99 of 100 pieces of the
  /// echo are under 2.4 times the usual; once he has stopped, 97 are under 2.1.
  static const _overHim = 2.5, _afterHim = 2.1, _withHim = 1.6;

  /// Quieter than this, a learner over him isn't told from the room.
  static const _least = 0.03;

  /// He is heard above this. His echo can be measured above [_measurable],
  /// once he has talked for [_arrived]: before, it may still be on its way.
  static const _heard = 0.003, _measurable = 0.01;
  static const _arrived = Duration(milliseconds: 300);

  /// He starts again after a pause this long; in it, the learner has begun if
  /// they were heard for [_aWord], up to [_justNow] ago.
  static const _pause = Duration(milliseconds: 200);
  static const _aWord = Duration(milliseconds: 150);
  static const _justNow = Duration(milliseconds: 250);

  static const _long = Duration(days: 1);

  /// How loud he was heard with each of the last pieces, the newest last.
  final _him = <(double, Duration)>[];

  /// How loud his voice comes back.
  final _echo = _Echo();

  Duration _sinceHim = _long, _sinceLearner = _long;
  Duration _himFor = Duration.zero, _learnerFor = Duration.zero;
  Duration _overHimFor = Duration.zero;
  Duration _overlapLeft = Duration.zero;

  /// How loud the learner has been speaking.
  double _voice = 0;

  /// The learner talked over him: the microphone is theirs until they stop.
  bool get bargedIn => _bargedIn;
  bool _bargedIn = false;

  /// They were heard after he had stopped, so it wasn't his echo.
  bool _wasLearner = false;

  /// Whether the last piece may have held the learner's voice, also one with
  /// silence in its place: it was louder than his echo usually is.
  bool get maybeLearner => _maybeLearner;
  bool _maybeLearner = false;

  /// The learner has stopped speaking (the session's `MicVad`).
  void learnerStopped() {
    if (_bargedIn && !_wasLearner) _echo.forget(); // louder than it was
    _bargedIn = false;
  }

  /// Whether the learner wears headphones, as the phone says (`AudioRoute`).
  /// To the phone, a Bluetooth speaker looks the same: when three pieces in
  /// four hold more of his voice than [_inRoom], that is believed over it.
  /// A learner speaking along with him leaves more gaps.
  bool get headphones => _headphones;
  bool _headphones = false;
  static const _inRoom = 0.05;
  set headphones(bool on) {
    if (on == _headphones) return;
    _headphones = on;
    _echo.forget(); // another way out
  }

  /// What to do with a piece of the microphone of length [dt] and loudness
  /// [rms]. [him] is how loud the tutor was heard since the last piece, and
  /// [speech] how loud the learner is at least in this room
  /// (`MicVad.threshold`).
  MicPiece hear({
    required double rms,
    required Duration dt,
    required double him,
    required double speech,
  }) {
    _him.add((him, dt));
    // Pieces can come two at a time, the second with nothing new heard.
    final now = _loudest(const Duration(milliseconds: 60));
    final lately = _loudest(echoWithin);
    final talking = now > _heard;
    final begins = talking && _sinceHim >= _pause;
    _himFor = begins ? dt : _himFor + dt;
    _sinceHim = talking ? Duration.zero : _sinceHim + dt;

    final echo = (_echo.under(0.5) ?? double.infinity) * lately;
    if (begins && _sinceLearner < _justNow && _learnerFor >= _aWord) {
      _overlapLeft = overlap;
    }
    final both = _overlapLeft > Duration.zero;
    final theirs = rms > math.max(echo * _withHim, speech);
    _maybeLearner = theirs;
    if (now > _measurable && _himFor >= _arrived && !(both && theirs)) {
      final room = speech / 3.5; // its own noise, as MicVad has it
      _echo.add(math.max(0, rms - room) / lately, dt);
    }

    final inEar = _headphones && (_echo.under(0.25) ?? 0) < _inRoom;
    if (lately <= _heard || _bargedIn || inEar) {
      _overHimFor = _overlapLeft = Duration.zero;
      _learner(rms > speech, dt, rms);
      if (rms > speech && lately <= _heard) _wasLearner = true;
      return MicPiece.open;
    }

    if (both) {
      _overlapLeft -= dt;
      _learner(theirs, dt);
      // Under an echo as loud as they are, nobody can say that they stopped.
      final covered = rms > speech && echo * _withHim > _voice * 0.8;
      if (_sinceLearner < _justNow || covered) return MicPiece.open;
      _overlapLeft = Duration.zero; // the rest is his
    }

    final surely = rms > math.max(echo * _overHim, math.max(speech, _least));
    final after = !talking && rms > math.max(echo * _afterHim, speech);
    _learner(surely || after, dt);
    _overHimFor += surely ? dt : -dt ~/ 2; // a word's own gaps are short
    if (_overHimFor < Duration.zero) _overHimFor = Duration.zero;
    if (_overHimFor >= bargeInFor) {
      _bargedIn = true;
      _wasLearner = false;
      _overHimFor = Duration.zero;
      return MicPiece.bargeIn;
    }
    if (after) return MicPiece.open;
    return surely ? MicPiece.through : MicPiece.silence;
  }

  /// How loud he was heard at most within the last pieces up to [ago].
  double _loudest(Duration ago) {
    var loudest = 0.0, age = Duration.zero;
    for (var i = _him.length - 1; i >= 0; i--) {
      if (age >= echoWithin) {
        _him.removeRange(0, i + 1);
        break;
      }
      if (age >= ago) break;
      loudest = math.max(loudest, _him[i].$1);
      age += _him[i].$2;
    }
    return loudest;
  }

  void _learner(bool speaks, Duration dt, [double? alone]) {
    if (speaks) {
      _learnerFor =
          (_sinceLearner < _justNow ? _learnerFor : Duration.zero) + dt;
      _sinceLearner = Duration.zero;
      if (alone != null) {
        final k = 1 - math.exp(-dt.inMicroseconds / 500000);
        _voice += (alone - _voice) * k;
      }
    } else {
      _sinceLearner += dt;
    }
  }

  /// A new conversation. How loud his echo is stays known: it is the same
  /// phone in the same room.
  void reset() {
    _bargedIn = false;
    _him.clear();
    _sinceHim = _sinceLearner = _long;
    _himFor = _learnerFor = _overHimFor = _overlapLeft = Duration.zero;
  }
}

/// How loud his voice comes back, as shares of how loud it plays, over the
/// last [_remembers] of it. Usually it's the middle one: a learner would have
/// to talk through half of that time to change it.
class _Echo {
  static const _remembers = Duration(seconds: 5);

  /// Too little to go by: nobody talks over his first word.
  static const _tooLittle = Duration(seconds: 1);

  final _shares = <(double, Duration)>[];
  Duration _length = Duration.zero;

  void add(double share, Duration dt) {
    _shares.add((share, dt));
    _length += dt;
    while (_length > _remembers) {
      _length -= _shares.removeAt(0).$2;
    }
  }

  /// The share that a [part] of the time stays under; null while unknown.
  double? under(double part) {
    if (_length < _tooLittle) return null;
    final sorted = [..._shares]..sort((a, b) => a.$1.compareTo(b.$1));
    var left = _length * part;
    for (final (share, dt) in sorted) {
      if ((left -= dt) <= Duration.zero) return share;
    }
    return sorted.last.$1;
  }

  void forget() {
    _shares.clear();
    _length = Duration.zero;
  }
}
