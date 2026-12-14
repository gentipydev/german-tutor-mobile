import '../widgets/tutor_lip_sync.dart';
import 'voice_analyzer.dart';

/// Where a voice's vowels lie in its spectrum: what
/// [VisemeEstimator.classify] tells them apart by. The defaults are Nico's
/// (`cedar`), measured on real German recordings; another voice brings its
/// own (`TutorVoice.vowels`), as a higher one carries its energy higher up.
class VowelBands {
  const VowelBands({this.open = 0.3, this.spread = 0.45, this.round = 0.12});

  /// The first formant's energy (600–1300 Hz) against the band under it,
  /// from which a vowel is an open one (a, ä).
  final double open;

  /// The second formant's energy (1500–3000 Hz) against the first's: from
  /// [spread] up a vowel is a spread i, under [round] a round o or u.
  final double spread, round;
}

/// Guesses a mouth shape for each 10 ms voice frame from its spectrum,
/// without phonemes (GPT-Live sends none).
///
/// The audio arrives before it's played, so the estimator can look a few
/// frames ahead: lips close *before* a b/m/p burst, and the shape can lead
/// the sound slightly, as real mouths do.
///
/// Call [next] with frames in playback order; it keeps the hysteresis state.
class VisemeEstimator {
  VisemeEstimator({this.vowels = const VowelBands()});

  /// The voice it listens to.
  final VowelBands vowels;

  /// Frames a new shape must persist before it shows (debounce).
  static const confirmFrames = 2;

  /// Minimum time a shape stays once shown, in frames.
  static const holdFrames = 5;

  /// A quiet gap shorter than this keeps the lips together (closed);
  /// longer, the mood's own mouth comes back (rest).
  static const restAfterFrames = 45;

  TutorViseme _shown = TutorViseme.rest;
  TutorViseme? _candidate;
  int _candidateFrames = 0;
  int _shownFrames = 0;
  int _silentFrames = restAfterFrames;

  TutorViseme get current => _shown;

  /// The shape for [frame]; [ahead] holds the frames that follow it (may be
  /// empty at the end of the buffer).
  TutorViseme next(VoiceFrame frame, List<VoiceFrame> ahead) {
    final raw = classify(
      frame,
      ahead,
      silentFor: _silentFrames,
      vowels: vowels,
    );
    _silentFrames = frame.level <= 0 ? _silentFrames + 1 : 0;
    _shownFrames++;

    // Closures are short: they show at once, never debounced.
    final instant = raw == TutorViseme.bmp || raw == TutorViseme.rest;
    if (raw == _shown) {
      _candidate = null;
      _candidateFrames = 0;
    } else if (instant || _shownFrames >= holdFrames) {
      if (raw == _candidate) {
        _candidateFrames++;
      } else {
        _candidate = raw;
        _candidateFrames = 1;
      }
      if (instant || _candidateFrames >= confirmFrames) {
        _shown = raw;
        _shownFrames = 0;
        _candidate = null;
        _candidateFrames = 0;
      }
    }
    return _shown;
  }

  void reset() {
    _shown = TutorViseme.rest;
    _candidate = null;
    _candidateFrames = 0;
    _shownFrames = 0;
    _silentFrames = restAfterFrames;
  }

  /// Stateless rule set. Exposed for tests and tuning.
  static TutorViseme classify(
    VoiceFrame f,
    List<VoiceFrame> ahead, {
    int silentFor = 0,
    VowelBands vowels = const VowelBands(),
  }) {
    final b = f.bands;
    if (f.level <= 0) {
      // Silence inside speech. If a voiced, very low-heavy onset follows
      // within 30 ms, it's a b/m/p: press the lips now, before the sound.
      if (silentFor >= 2 && silentFor < restAfterFrames) {
        for (final a in ahead.take(3)) {
          if (a.level > 0) {
            final f1High = a.bands[1] / (a.bands[0] + a.bands[1] + 1e-9);
            if (a.voiced &&
                f1High < 0.2 &&
                a.bands[2] < 0.08 &&
                a.bands[3] + a.bands[4] < 0.06) {
              return TutorViseme.bmp;
            }
            break;
          }
        }
      }
      return silentFor + 1 >= restAfterFrames
          ? TutorViseme.rest
          : TutorViseme.closed;
    }

    final hiss = b[3] + b[4];
    // Fricatives. Strong hiss counts even when voicing is detected (German
    // voiced s is [z]); weaker hiss only when unvoiced. s/z/ß/tz hiss
    // highest, sch lower down, f/v weak and flatter.
    if (hiss > 0.6 || (!f.voiced && hiss > 0.5)) {
      if (b[3] > b[4] && b[3] > 0.35) return TutorViseme.sh;
      if (f.level < 0.35 && b[4] < 0.55) return TutorViseme.fv;
      return TutorViseme.tongue;
    }

    // Vowels. Measured on real German recordings: the voice's fundamental
    // fills band 0 for every vowel, so compare the bands above it.
    // - f1High: F1 energy (600–1300 Hz) against band 0: open vowels (a, ä).
    // - front: F2 energy (1500–3000 Hz) against F1: spread vowels (i, e).
    final f1High = b[1] / (b[0] + b[1] + 1e-9);
    final front = b[2] / (b[1] + b[2] + 1e-9);

    // Humming nasal (m, n): voiced, quiet, nothing above the fundamental.
    if (f.voiced && f.level < 0.15 && f1High < 0.08 && b[2] < 0.015) {
      return TutorViseme.bmp;
    }
    if (f1High >= vowels.open) return TutorViseme.open;
    if (front >= vowels.spread) return TutorViseme.ee;
    if (front < vowels.round) return TutorViseme.round;
    return TutorViseme.wide;
  }
}
