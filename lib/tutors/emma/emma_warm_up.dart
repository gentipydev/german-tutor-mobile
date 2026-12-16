// Made by ~/tools/warmup_session/tools/timing/warmup_lines.py from the forced
// alignment of her takes (record_greetings.py --tutor emma, lines warmup_…),
// as Nico's warm-up lines are (lib/screens/warm_up_lines.dart). A re-take
// needs its line made again; the line tests fail until it fits.
import '../../live/viseme_track.dart';
import '../../screens/onboarding_lines.dart';
import '../../widgets/tutor_character.dart';
import '../tutor_lines.dart';

/// What Emma says around the warm-up before a call.
const emmaWarmUp = WarmUpScript(opening: _opening, go: [_goA, _goB]);

/// "Bevor wir anfangen: ein paar Dinge für heute." (3.49 s)
const _opening = OnboardingLine(
  text: 'Bevor wir anfangen: ein paar Dinge für heute.',
  hint: 'Before we start: a few things for today.',
  clip: 'audio/emma/warmup/opening.m4a',
  end: 3400,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(1220, gesture: TutorGesture.blink), // the colon's pause
    FaceCue(2980, gesture: TutorGesture.browFlash), // HEUte
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.wide), // e
    (120, TutorViseme.fv), // v
    (190, TutorViseme.round), // o
    (370, TutorViseme.fv), // w
    (410, TutorViseme.ee), // i
    (470, TutorViseme.open), // r, a
    (650, TutorViseme.tongue), // n
    (740, TutorViseme.fv), // f
    (840, TutorViseme.open), // a, ng
    (1030, TutorViseme.tongue), // n
    (1210, TutorViseme.closed), // pause
    (1370, TutorViseme.rest), // her smile
    (1710, TutorViseme.open), // e
    (1820, TutorViseme.ee), // i
    (1850, TutorViseme.tongue), // n
    (1970, TutorViseme.bmp), // p
    (2020, TutorViseme.open), // aa, r
    (2390, TutorViseme.tongue), // d
    (2420, TutorViseme.wide), // i, ng, e
    (2720, TutorViseme.fv), // f
    (2870, TutorViseme.round), // ü
    (3210, TutorViseme.tongue), // t
    (3310, TutorViseme.wide), // e
  ]),
);

/// "Bereit? Dann los!" (1.81 s)
const _goA = OnboardingLine(
  text: 'Bereit? Dann los!',
  hint: 'Ready? Then off we go!',
  clip: 'audio/emma/warmup/go_a.m4a',
  end: 1720,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(1390, gesture: TutorGesture.nod), // LOS
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.wide), // e
    (200, TutorViseme.open), // r, e
    (360, TutorViseme.ee), // i
    (460, TutorViseme.tongue), // t
    (610, TutorViseme.closed), // pause
    (770, TutorViseme.rest), // her smile
    (1130, TutorViseme.open), // a
    (1230, TutorViseme.tongue), // nn, l
    (1410, TutorViseme.round), // o
    (1570, TutorViseme.tongue), // s
    (1720, TutorViseme.wide), // her smile
  ]),
);

/// "Gut, fangen wir an!" (1.29 s)
const _goB = OnboardingLine(
  text: 'Gut, fangen wir an!',
  hint: "Good, let's begin!",
  clip: 'audio/emma/warmup/go_b.m4a',
  end: 1230,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(900, gesture: TutorGesture.nod), // AN
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.round), // g, u
    (280, TutorViseme.tongue), // t
    (340, TutorViseme.fv), // f
    (480, TutorViseme.open), // a, ng
    (660, TutorViseme.tongue), // n
    (800, TutorViseme.ee), // i
    (880, TutorViseme.open), // r, a
    (1070, TutorViseme.tongue), // n
    (1230, TutorViseme.wide), // her smile
  ]),
);
