import 'dart:math' as math;

import 'tutor_character.dart' show TutorMood;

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

  final math.Random _random;
  Duration _left = Duration.zero;

  /// A blink, wink or double blink was played by someone else: the next
  /// random one waits its full turn.
  void played() => _schedule();

  /// He has taken on [mood]. The warm smile brings a double blink of its own
  /// as it comes, which counts as one played: a random one on top of it would
  /// make three or four in a row. (Moods whose pose closes the eyes are held,
  /// see [advance].)
  void took(TutorMood mood) {
    if (mood == TutorMood.welcome) played();
  }

  /// Moves time on by [elapsed]; returns the blink to play now, if any.
  /// [hold] (a mood that blinks by itself) postpones it.
  ({bool twice})? advance(
    Duration elapsed, {
    bool talking = false,
    bool hold = false,
  }) {
    _left -= talking ? elapsed * talkingRate : elapsed;
    if (_left > Duration.zero) return null;
    _schedule();
    if (hold) return null;
    return (twice: _random.nextDouble() < doubleShare);
  }

  void _schedule() {
    // The square leans toward the shorter waits, with a few long ones.
    final t = math.pow(_random.nextDouble(), 1.4).toDouble();
    _left = minGap + (maxGap - minGap) * t;
  }
}
