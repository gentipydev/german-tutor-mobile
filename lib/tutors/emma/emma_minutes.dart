// Timed as Nico's MinutesLines (lib/screens/minutes_lines.dart): the MMS
// letters of her take of 2026-12-22 snapped to its frames
// (tools/voice_timing, her 79 other lines as the sounds' models), each key
// then moved to its sound on the clip's spectrogram, every m and p with its
// lips together, ending in her smile.
import '../../course/allowance.dart';
import '../../live/viseme_track.dart';
import '../../screens/onboarding_lines.dart';
import '../../widgets/tutor_character.dart';
import '../tutor_lines.dart';

/// What Emma says of the learner's minutes on the tutor page.
const emmaMinutes = MinutesScript(gift: _gift, period: MinutesPeriod.week);

/// "Ich schenke dir jede Woche zehn Minuten mit mir. Tipp einfach aufs
/// Mikro!" (5.70 s)
const _gift = OnboardingLine(
  text:
      'Ich schenke dir jede Woche zehn Minuten mit\u00A0mir. '
      'Tipp einfach aufs Mikro!',
  hint: 'Every week I give you ten minutes with me. Just tap the mic!',
  clip: 'audio/emma/minutes/gift.m4a',
  end: 5560,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(2250, gesture: TutorGesture.nod), // ZEHN
    FaceCue(3660, gesture: TutorGesture.blink), // the pause
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.wide), // i
    (190, TutorViseme.ee), // ch
    (340, TutorViseme.sh), // sch
    (480, TutorViseme.wide), // e
    (530, TutorViseme.tongue), // n, k
    (710, TutorViseme.wide), // e
    (770, TutorViseme.tongue), // d
    (830, TutorViseme.ee), // i
    (960, TutorViseme.open), // r
    (1080, TutorViseme.ee), // j
    (1190, TutorViseme.wide), // e
    (1390, TutorViseme.tongue), // d
    (1440, TutorViseme.wide), // e
    (1640, TutorViseme.fv), // w
    (1720, TutorViseme.round), // o, ch
    (1940, TutorViseme.wide), // e
    (2050, TutorViseme.tongue), // z
    (2300, TutorViseme.wide), // e
    (2460, TutorViseme.tongue), // n
    (2550, TutorViseme.bmp), // m
    (2610, TutorViseme.ee), // i
    (2680, TutorViseme.tongue), // n
    (2750, TutorViseme.round), // u
    (2870, TutorViseme.tongue), // t, e, n
    (3110, TutorViseme.bmp), // m
    (3170, TutorViseme.wide), // i
    (3230, TutorViseme.tongue), // t
    (3340, TutorViseme.bmp), // m
    (3400, TutorViseme.ee), // i
    (3530, TutorViseme.open), // r
    (3650, TutorViseme.closed), // the pause
    (3810, TutorViseme.tongue), // t
    (3870, TutorViseme.wide), // i
    (3930, TutorViseme.bmp), // pp
    (4040, TutorViseme.closed), // the pause
    (4210, TutorViseme.open), // ei
    (4350, TutorViseme.tongue), // n
    (4400, TutorViseme.fv), // f
    (4490, TutorViseme.open), // a, ch, a
    (4800, TutorViseme.round), // u
    (4870, TutorViseme.fv), // f
    (4940, TutorViseme.tongue), // s
    (5100, TutorViseme.bmp), // m
    (5210, TutorViseme.ee), // i, k, r
    (5480, TutorViseme.round), // o
    (5560, TutorViseme.wide), // her smile
  ]),
);

/// When each word of her gift is heard (`TutorLines.words`).
const emmaMinutesWordStarts = <String, List<int>>{
  'audio/emma/minutes/gift.m4a': [
    100,
    401,
    802,
    1123,
    1685,
    2227,
    2588,
    3149,
    3370,
    3832,
    4273,
    4794,
    5176,
  ],
};
