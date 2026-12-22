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
/// (`minutes_gift`), picked from five with faster-whisper and the aligner's
/// letter scores (tools/face_check/voice_clean_2026_12_10/audit.py). The
/// mouth comes from tools/voice_timing (MMS letters snapped to the clip's
/// frames, the 78 timed lines as the sounds' models), short shapes dropped,
/// every m and p with its lips together, the line ending in his smile.
abstract final class MinutesLines {
  /// "Ich schenke dir jeden Tag zehn Minuten mit mir. Tipp einfach aufs
  /// Mikro!" (4.68 s)
  ///
  /// He gives the minutes gladly: encouraging, a nod on "zehn", a blink in
  /// the pause; the page lights the minutes on "zehn" and he glances at the
  /// orb on "Mikro" (`LiveTutorScreen`, by the words' times).
  static const gift = OnboardingLine(
    text:
        'Ich schenke dir jeden Tag zehn Minuten mit\u00A0mir. '
        'Tipp einfach aufs Mikro!',
    hint: 'Every day I give you ten minutes with me. Just tap the mic!',
    clip: 'audio/minutes/gift.m4a',
    end: 4590,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(1800, gesture: TutorGesture.nod), // ZEHN
      FaceCue(2950, gesture: TutorGesture.blink), // the pause
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.wide), // i
      (110, TutorViseme.ee), // ch
      (140, TutorViseme.sh), // sch
      (290, TutorViseme.wide), // e
      (380, TutorViseme.tongue), // n, k
      (500, TutorViseme.wide), // e
      (630, TutorViseme.ee), // i
      (800, TutorViseme.ee), // j
      (1010, TutorViseme.wide), // e
      (1070, TutorViseme.tongue), // d, e, n, t
      (1300, TutorViseme.open), // a, g
      (1720, TutorViseme.tongue), // z
      (1830, TutorViseme.wide), // e
      (1970, TutorViseme.bmp), // m
      (2020, TutorViseme.ee), // i
      (2070, TutorViseme.tongue), // n
      (2120, TutorViseme.round), // u
      (2250, TutorViseme.tongue), // t, e, n
      (2350, TutorViseme.bmp), // m
      (2380, TutorViseme.wide), // i
      (2440, TutorViseme.tongue), // t
      (2520, TutorViseme.bmp), // m
      (2580, TutorViseme.ee), // i
      (2680, TutorViseme.open), // r
      (2780, TutorViseme.closed), // the pause
      (2930, TutorViseme.rest), // his smile
      (3300, TutorViseme.tongue), // t
      (3350, TutorViseme.wide), // i
      (3470, TutorViseme.bmp), // pp
      (3520, TutorViseme.open), // ei
      (3590, TutorViseme.tongue), // n
      (3640, TutorViseme.fv), // f
      (3710, TutorViseme.open), // a, ch, a
      (4070, TutorViseme.round), // u
      (4120, TutorViseme.fv), // f
      (4150, TutorViseme.tongue), // s
      (4240, TutorViseme.bmp), // m
      (4350, TutorViseme.ee), // i, k, r
      (4480, TutorViseme.round), // o
      (4590, TutorViseme.wide), // his smile
    ]),
  );

  static const script = MinutesScript(gift: gift, period: MinutesPeriod.day);
}

/// When each word of the gift is heard, in ms into its clip (the MMS
/// aligner's first letter of each word, as spoken_words.dart has the
/// others'): `TutorLines.words`.
const minutesWordStarts = <String, List<int>>{
  'audio/minutes/gift.m4a': [
    80,
    221,
    603,
    904,
    1246,
    1769,
    2010,
    2372,
    2552,
    3316,
    3537,
    4060,
    4281,
  ],
};
