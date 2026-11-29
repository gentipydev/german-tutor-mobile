import 'dart:math' as math;

import '../widgets/tutor_lip_sync.dart';

/// What a demo step feeds the face's lip sync (Phase 3). There's no voice
/// stream yet, so the demo makes up speech-like input.
enum LipSyncDemo {
  /// The mood's own mouth.
  none,

  /// Loudness only: `open`, with a syllable-rate level and short pauses.
  loudness,

  /// Every viseme in turn, as in "Mama, Bitte, schön, Musik".
  visemes,

  /// The rounded *ü / ö* mouth, held for the student to copy.
  roundHold,

  /// The Phase 5 shapes, as in "Fisch, Wolle, Tal, Liebe, schön".
  newVisemes,

  /// Loudness with the continuous mouth on (Phase 5): the jaw follows the
  /// level inside each band and the width breathes slowly.
  smooth,

  /// Loudness from a real recording (`assets/audio`). The lesson screen
  /// drives it with `AudioLipSyncPlayer`, so [apply] leaves it alone.
  audio;

  /// Writes the input for [t] seconds into the step to [lipSync].
  void apply(TutorLipSync lipSync, double t) {
    switch (this) {
      case none:
        lipSync.smooth = false;
        lipSync.stop();
      case loudness:
        lipSync.set(
          viseme: TutorViseme.open,
          level: speechLevel(t),
          held: false,
        );
      case visemes:
        final (viseme, level) = syllable(t);
        lipSync.set(viseme: viseme, level: level, held: false);
      case roundHold:
        lipSync.set(viseme: TutorViseme.round, level: 0.6, held: true);
      case newVisemes:
        lipSync.smooth = false;
        lipSync.width = 0;
        final (viseme, level) = syllable(t, _newScript, _newScriptLength);
        lipSync.set(viseme: viseme, level: level, held: false);
      case smooth:
        lipSync.smooth = true;
        lipSync.width = 0.35 * math.sin(2 * math.pi * 0.6 * t);
        lipSync.set(
          viseme: TutorViseme.open,
          level: speechLevel(t),
          held: false,
        );
      case audio:
        break;
    }
  }

  /// A speech-like loudness: about 4 syllables a second, uneven stress, and
  /// a 0.45 s pause every 2.4 s (where the mouth closes).
  static double speechLevel(double t) {
    final phrase = t % 2.4;
    if (phrase > 1.95) return 0;
    // Mid-phrase the level dips between syllables but rarely reaches 0, as
    // real voice loudness does, so the jaw moves and the lips only swap at
    // pauses (fewer cross-fades).
    final syllable = 0.5 + 0.5 * math.sin(2 * math.pi * 4.1 * t);
    final stress = 0.6 + 0.4 * math.sin(2 * math.pi * 0.9 * t + 1.3);
    return ((0.2 + 0.8 * syllable) * stress).clamp(0.0, 1.0).toDouble();
  }

  /// "Ma-ma, Bit-te, schön, Mu-sik": (viseme, peak level, seconds). Gaps
  /// between words are `open` at level 0 (relaxed closed lips), not `rest`,
  /// so the talking cycle never shows mid-phrase.
  static const _script = [
    (TutorViseme.closed, 0.0, 0.12),
    (TutorViseme.open, 0.85, 0.22),
    (TutorViseme.closed, 0.0, 0.10),
    (TutorViseme.open, 0.6, 0.22),
    (TutorViseme.open, 0.0, 0.30),
    (TutorViseme.closed, 0.0, 0.10),
    (TutorViseme.wide, 0.55, 0.22),
    (TutorViseme.wide, 0.3, 0.20),
    (TutorViseme.open, 0.0, 0.30),
    (TutorViseme.round, 0.7, 0.40),
    (TutorViseme.open, 0.0, 0.30),
    (TutorViseme.closed, 0.0, 0.10),
    (TutorViseme.round, 0.45, 0.20),
    (TutorViseme.wide, 0.55, 0.26),
    (TutorViseme.open, 0.0, 0.50),
  ];

  static final double _scriptLength = _script.fold(0, (sum, s) => sum + s.$3);

  /// "Fisch, Wol-le, Tal, Lie-be, schön": the Phase 5 shapes in context.
  static const _newScript = [
    (TutorViseme.fv, 0.35, 0.16),
    (TutorViseme.ee, 0.5, 0.18),
    (TutorViseme.sh, 0.55, 0.26),
    (TutorViseme.open, 0.0, 0.30),
    (TutorViseme.fv, 0.4, 0.14),
    (TutorViseme.round, 0.6, 0.20),
    (TutorViseme.tongue, 0.45, 0.14),
    (TutorViseme.wide, 0.4, 0.18),
    (TutorViseme.open, 0.0, 0.30),
    (TutorViseme.tongue, 0.5, 0.14),
    (TutorViseme.open, 0.85, 0.24),
    (TutorViseme.tongue, 0.4, 0.16),
    (TutorViseme.open, 0.0, 0.30),
    (TutorViseme.tongue, 0.45, 0.12),
    (TutorViseme.ee, 0.55, 0.22),
    (TutorViseme.bmp, 0.0, 0.12),
    (TutorViseme.wide, 0.4, 0.18),
    (TutorViseme.open, 0.0, 0.30),
    (TutorViseme.sh, 0.5, 0.18),
    (TutorViseme.round, 0.55, 0.26),
    (TutorViseme.tongue, 0.35, 0.14),
    (TutorViseme.open, 0.0, 0.50),
  ];

  static final double _newScriptLength = _newScript.fold(
    0,
    (sum, s) => sum + s.$3,
  );

  /// The scripted syllable at [t], with the level shaped like a syllable.
  static (TutorViseme, double) syllable(
    double t, [
    List<(TutorViseme, double, double)> script = _script,
    double? scriptLength,
  ]) {
    var at = t % (scriptLength ?? _scriptLength);
    for (final (viseme, peak, length) in script) {
      if (at < length) {
        final shape = math.sin(math.pi * at / length);
        return (viseme, peak * (0.45 + 0.55 * shape));
      }
      at -= length;
    }
    return (TutorViseme.rest, 0);
  }
}
