// Timed as Nico's MinutesLines (lib/screens/minutes_lines.dart): the MMS
// letters of her take snapped to its frames (tools/voice_timing, her 77
// timed lines as the sounds' models), short shapes dropped, every m and p
// with its lips together, ending in her smile.
import '../../course/allowance.dart';
import '../../live/viseme_track.dart';
import '../../screens/onboarding_lines.dart';
import '../../widgets/tutor_character.dart';
import '../tutor_lines.dart';

/// What Emma says of the learner's minutes on the tutor page.
const emmaMinutes = MinutesScript(gift: _gift, period: MinutesPeriod.day);

/// "Ich schenke dir jeden Tag zehn Minuten mit mir. Tipp einfach aufs
/// Mikro!" (4.84 s)
const _gift = OnboardingLine(
  text:
      'Ich schenke dir jeden Tag zehn Minuten mit\u00A0mir. '
      'Tipp einfach aufs Mikro!',
  hint: 'Every day I give you ten minutes with me. Just tap the mic!',
  clip: 'audio/emma/minutes/gift.m4a',
  end: 4790,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(1620, gesture: TutorGesture.nod), // ZEHN
    FaceCue(3060, gesture: TutorGesture.blink), // the pause
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.wide), // i
    (130, TutorViseme.ee), // ch
    (190, TutorViseme.sh), // sch
    (310, TutorViseme.wide), // e
    (350, TutorViseme.tongue), // n, k
    (520, TutorViseme.wide), // e
    (600, TutorViseme.tongue), // d
    (640, TutorViseme.ee), // i
    (780, TutorViseme.open), // r
    (840, TutorViseme.ee), // j
    (950, TutorViseme.wide), // e
    (980, TutorViseme.tongue), // d, e, n, t
    (1210, TutorViseme.open), // a, g
    (1530, TutorViseme.tongue), // z
    (1670, TutorViseme.wide), // e
    (1760, TutorViseme.tongue), // n
    (1830, TutorViseme.bmp), // m
    (1930, TutorViseme.tongue), // n
    (2070, TutorViseme.round), // u
    (2140, TutorViseme.tongue), // t, e, n
    (2370, TutorViseme.bmp), // m
    (2410, TutorViseme.wide), // i
    (2460, TutorViseme.tongue), // t
    (2540, TutorViseme.bmp), // m
    (2650, TutorViseme.ee), // i
    (2720, TutorViseme.open), // r
    (2890, TutorViseme.closed), // the pause
    (3040, TutorViseme.rest), // her smile
    (3390, TutorViseme.tongue), // t
    (3460, TutorViseme.wide), // i
    (3520, TutorViseme.bmp), // pp
    (3660, TutorViseme.open), // ei
    (3730, TutorViseme.tongue), // n
    (3780, TutorViseme.fv), // f
    (3870, TutorViseme.open), // a, ch, a
    (4210, TutorViseme.round), // u
    (4240, TutorViseme.fv), // f
    (4280, TutorViseme.tongue), // s
    (4370, TutorViseme.bmp), // m
    (4470, TutorViseme.ee), // i, k, r
    (4640, TutorViseme.round), // o
    (4790, TutorViseme.wide), // her smile
  ]),
);

/// When each word of her gift is heard (`TutorLines.words`).
const emmaMinutesWordStarts = <String, List<int>>{
  'audio/emma/minutes/gift.m4a': [
    80,
    221,
    603,
    864,
    1146,
    1588,
    1870,
    2392,
    2573,
    3418,
    3679,
    4182,
    4403,
  ],
};
