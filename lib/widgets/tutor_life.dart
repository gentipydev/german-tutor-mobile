import 'dart:math' as math;

import 'tutor_character.dart' show TutorMood;
import 'tutor_lip_sync.dart';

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

/// How much wider than its shape the mouth is while he speaks in a warm
/// mood, as a `mouthWide` value (0–1). Lip sync owns the mouth corners while
/// it runs, so without this a happy face would stop smiling to talk.
///
/// Rounded shapes get none: a widened *ü* isn't an *ü*. With
/// [TutorViseme.rest] the mood's own corners show, so it's 0 there too.
double speakingSmile(TutorMood mood, TutorViseme viseme) {
  final warmth = switch (mood) {
    TutorMood.delighted => 0.75,
    TutorMood.happy || TutorMood.greeting => 0.65,
    TutorMood.amused || TutorMood.proud => 0.55,
    TutorMood.encouraging => 0.45,
    TutorMood.asking => 0.25,
    TutorMood.explaining || TutorMood.reassuring => 0.15,
    // hello and welcome are timed to their spoken lines, corners included.
    TutorMood.hello ||
    TutorMood.welcome ||
    TutorMood.neutral ||
    TutorMood.attentive ||
    TutorMood.thinking => 0.0,
  };
  final room = switch (viseme) {
    TutorViseme.open ||
    TutorViseme.tongue ||
    TutorViseme.closed ||
    TutorViseme.bmp => 0.8,
    TutorViseme.fv => 0.6,
    TutorViseme.wide => 0.5,
    TutorViseme.ee => 0.3,
    TutorViseme.round || TutorViseme.sh || TutorViseme.rest => 0.0,
  };
  return warmth * room;
}

/// Eases [from] toward [target] over [elapsed]: in over about 180 ms, out
/// faster, so the mood's own corners don't add to it when a line ends.
double easeSmile(double from, double target, Duration elapsed) {
  final tau = target > from ? 180000 : 90000;
  final next =
      from + (target - from) * (1 - math.exp(-elapsed.inMicroseconds / tau));
  return (next - target).abs() < 0.002 ? target : next;
}
