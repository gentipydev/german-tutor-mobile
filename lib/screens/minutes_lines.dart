import '../course/allowance.dart';
import '../live/viseme_track.dart';
import '../tutors/tutor_lines.dart';
import '../widgets/tutor_character.dart';
import 'onboarding_lines.dart';

/// What Nico says of the learner's minutes on the tutor page (2026-12-18, "deine
/// 10 Minuten"): the gift, once, the first time a learner reaches the orb
/// with minutes to give. An [OnboardingLine], timed and checked as the mic
/// page's are (test/screens/minutes_lines_test.dart): its English hint shows
/// under it for A0–A1.
///
/// The clip is a take of his live voice (GPT-Live `gpt-live-1.1`, `cedar`),
/// recorded and levelled by german-tutor-backend/scripts/record_greetings.py
/// (`minutes_gift`), again on 2026-12-22, when the minutes became a week's
/// ([MinutesScript.period]: the page plays it only where its words are
/// true); faster-whisper hears every word of it. The mouth comes from
/// tools/voice_timing (MMS letters snapped to the clip's frames, the 79 other
/// lines as the sounds' models), then each key moved to its sound on the
/// clip's spectrogram, every m and p with its lips together, the line ending
/// in his smile.
abstract final class MinutesLines {
  /// "Ich schenke dir jede Woche zehn Minuten mit mir. Tipp einfach aufs
  /// Mikro!" (6.20 s)
  ///
  /// He gives the minutes gladly: encouraging, a nod on "zehn", a blink in
  /// the pause; the page lights the minutes on "zehn" and he glances at the
  /// orb on "Mikro" (`LiveTutorScreen`, by the words' times).
  static const gift = OnboardingLine(
    text:
        'Ich schenke dir jede Woche zehn Minuten mit\u00A0mir. '
        'Tipp einfach aufs Mikro!',
    hint: 'Every week I give you ten minutes with me. Just tap the mic!',
    clip: 'audio/minutes/gift.m4a',
    end: 6140,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(2400, gesture: TutorGesture.nod), // ZEHN
      FaceCue(3950, gesture: TutorGesture.blink), // the pause
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.wide), // i
      (170, TutorViseme.ee), // ch
      (330, TutorViseme.sh), // sch
      (500, TutorViseme.wide), // e
      (600, TutorViseme.tongue), // n, k
      (750, TutorViseme.wide), // e
      (930, TutorViseme.tongue), // d
      (1100, TutorViseme.ee), // i
      (1290, TutorViseme.open), // r
      (1540, TutorViseme.ee), // j
      (1660, TutorViseme.wide), // e
      (1780, TutorViseme.tongue), // d
      (1820, TutorViseme.wide), // e
      (1880, TutorViseme.fv), // w
      (1950, TutorViseme.round), // o, ch
      (2150, TutorViseme.wide), // e
      (2250, TutorViseme.tongue), // z
      (2440, TutorViseme.wide), // e
      (2600, TutorViseme.tongue), // n
      (2740, TutorViseme.bmp), // m
      (2820, TutorViseme.ee), // i
      (2890, TutorViseme.tongue), // n
      (2970, TutorViseme.round), // u
      (3090, TutorViseme.tongue), // t, e, n
      (3360, TutorViseme.bmp), // m
      (3410, TutorViseme.wide), // i
      (3460, TutorViseme.tongue), // t
      (3550, TutorViseme.bmp), // m
      (3630, TutorViseme.ee), // i
      (3710, TutorViseme.open), // r
      (3790, TutorViseme.closed), // the pause
      (3940, TutorViseme.rest), // his smile
      (4290, TutorViseme.tongue), // t
      (4360, TutorViseme.wide), // i
      (4410, TutorViseme.bmp), // pp
      (4510, TutorViseme.open), // ei
      (4640, TutorViseme.tongue), // n
      (4690, TutorViseme.fv), // f
      (4780, TutorViseme.open), // a, ch
      (4960, TutorViseme.closed), // the pause
      (5260, TutorViseme.open), // a
      (5380, TutorViseme.round), // u
      (5440, TutorViseme.fv), // f
      (5500, TutorViseme.tongue), // s
      (5760, TutorViseme.bmp), // m
      (5830, TutorViseme.ee), // i, k, r
      (6030, TutorViseme.round), // o
      (6140, TutorViseme.wide), // his smile
    ]),
  );

  static const script = MinutesScript(gift: gift, period: MinutesPeriod.week);
}

/// When each word of the gift is heard, in ms into its clip (the MMS
/// aligner's first letter of each word, as spoken_words.dart has the
/// others'): `TutorLines.words`.
const minutesWordStarts = <String, List<int>>{
  'audio/minutes/gift.m4a': [
    100,
    401,
    1063,
    1624,
    1925,
    2367,
    2788,
    3389,
    3590,
    4332,
    4553,
    5335,
    5796,
  ],
};
