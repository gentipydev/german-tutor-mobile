// Made by tools/timing/make_emma.py of the tutors session from the forced
// alignment of her takes (record_greetings.py --tutor emma), Nico's moments
// moved onto the same words. A re-take needs its line made again;
// the line tests fail until it fits.
import '../../live/viseme_track.dart';
import '../../screens/onboarding_lines.dart';
import '../../widgets/tutor_character.dart';
import '../tutor_lines.dart';

/// What Emma says on the mic page.
const emmaMic = MicScript(
  ask: _ask,
  say: _say,
  heard: _heard,
  quiet: _quiet,
  denied: _denied,
  off: _off,
);

/// "Gleich sprechen wir zusammen… dafür brauche ich dein Mikrofon." (3.94 s)
const _ask = OnboardingLine(
  text: 'Gleich sprechen wir zusammen… dafür brauche ich dein Mikrofon.',
  hint: "We'll talk in a moment… for that I need your microphone.",
  clip: 'audio/emma/mic/ask.wav',
  chipsAt: 3260,
  end: 3880,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(1510, gesture: TutorGesture.blink), // the "…" pause
    FaceCue(3550, gesture: TutorGesture.nod), // MikroFON
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.tongue), // G, l
    (130, TutorViseme.open), // e
    (220, TutorViseme.wide), // i, ch
    (300, TutorViseme.ee), // ch
    (390, TutorViseme.sh), // s
    (460, TutorViseme.bmp), // p
    (500, TutorViseme.wide), // r, e
    (640, TutorViseme.ee), // ch, e
    (740, TutorViseme.tongue), // n, w
    (850, TutorViseme.ee), // i
    (910, TutorViseme.open), // r
    (960, TutorViseme.tongue), // z
    (1070, TutorViseme.round), // u
    (1120, TutorViseme.tongue), // s
    (1180, TutorViseme.open), // a
    (1250, TutorViseme.bmp), // mm
    (1320, TutorViseme.wide), // e
    (1370, TutorViseme.tongue), // e, n
    (1490, TutorViseme.closed), // the "…" pause
    (1650, TutorViseme.rest), // her smile
    (1940, TutorViseme.tongue), // d
    (1980, TutorViseme.open), // a
    (2110, TutorViseme.fv), // f
    (2210, TutorViseme.round), // ü
    (2330, TutorViseme.open), // r
    (2380, TutorViseme.bmp), // b
    (2410, TutorViseme.open), // r, a
    (2570, TutorViseme.round), // u, ch
    (2700, TutorViseme.wide), // e, i
    (2860, TutorViseme.ee), // ch
    (2950, TutorViseme.tongue), // d
    (3040, TutorViseme.open), // e
    (3180, TutorViseme.tongue), // n
    (3260, TutorViseme.bmp), // M
    (3310, TutorViseme.wide), // i, k
    (3420, TutorViseme.open), // r
    (3500, TutorViseme.round), // o
    (3550, TutorViseme.fv), // f
    (3650, TutorViseme.round), // o
    (3810, TutorViseme.tongue), // n
    (3880, TutorViseme.wide), // her smile
  ]),
);

/// "Sag mal: „Hallo, Emma!“" (2.00 s)
const _say = OnboardingLine(
  text: 'Sag mal: „Hallo, Emma!“',
  hint: 'Say: “Hallo, Emma!”',
  clip: 'audio/emma/mic/say.wav',
  end: 1940,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(640, gesture: TutorGesture.blink), // the colon's pause
    FaceCue(1030, gesture: TutorGesture.browFlash), // HALlo
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.tongue), // S
    (110, TutorViseme.open), // a, g
    (300, TutorViseme.bmp), // m
    (340, TutorViseme.open), // a
    (510, TutorViseme.tongue), // l
    (630, TutorViseme.closed), // the colon's pause
    (1010, TutorViseme.open), // H, a
    (1200, TutorViseme.tongue), // ll
    (1320, TutorViseme.round), // o
    (1630, TutorViseme.wide), // e
    (1700, TutorViseme.bmp), // mm
    (1760, TutorViseme.open), // a
    (1940, TutorViseme.wide), // her smile
  ]),
);

/// "Super… ich höre dich gut!" (2.44 s)
const _heard = OnboardingLine(
  text: 'Super… ich höre dich gut!',
  hint: 'Great… I can hear you well!',
  clip: 'audio/emma/mic/heard.wav',
  end: 2360,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(710, gesture: TutorGesture.blink), // the "…" pause
    FaceCue(1930, gesture: TutorGesture.nod), // GUT
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.tongue), // S
    (210, TutorViseme.round), // u
    (320, TutorViseme.bmp), // p
    (410, TutorViseme.open), // e, r
    (630, TutorViseme.closed), // the "…" pause
    (870, TutorViseme.wide), // i
    (980, TutorViseme.ee), // ch
    (1160, TutorViseme.round), // h, ö
    (1430, TutorViseme.open), // r
    (1470, TutorViseme.wide), // e, d, i
    (1590, TutorViseme.tongue), // d
    (1640, TutorViseme.wide), // i
    (1790, TutorViseme.ee), // ch
    (1930, TutorViseme.round), // g, u
    (2200, TutorViseme.tongue), // t
    (2360, TutorViseme.wide), // her smile
  ]),
);

/// "Hmm… ich höre dich noch nicht. Versuche es noch einmal!" (3.90 s)
const _quiet = OnboardingLine(
  text: 'Hmm… ich höre dich noch nicht. Versuche es noch einmal!',
  hint: "Hmm… I can't hear you yet. Try again!",
  clip: 'audio/emma/mic/quiet.wav',
  chipsAt: 2520,
  end: 3840,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(2090, gesture: TutorGesture.blink), // the "." pause
    FaceCue(2670, gesture: TutorGesture.nod), // verSUche
  ],
  mouth: VisemeTrack([
    (40, TutorViseme.bmp), // h
    (390, TutorViseme.closed), // by hand
    (890, TutorViseme.wide), // i
    (960, TutorViseme.ee), // ch
    (1080, TutorViseme.round), // h, ö
    (1220, TutorViseme.open), // r
    (1260, TutorViseme.wide), // r, e, d, i
    (1350, TutorViseme.tongue), // d
    (1380, TutorViseme.wide), // i
    (1470, TutorViseme.ee), // ch
    (1540, TutorViseme.tongue), // n
    (1580, TutorViseme.round), // o, ch
    (1710, TutorViseme.tongue), // n
    (1760, TutorViseme.wide), // i
    (1830, TutorViseme.ee), // ch, t
    (1930, TutorViseme.tongue), // t
    (2020, TutorViseme.closed), // pause
    (2180, TutorViseme.rest), // her smile
    (2520, TutorViseme.fv), // V
    (2590, TutorViseme.wide), // e, r
    (2660, TutorViseme.tongue), // s
    (2730, TutorViseme.round), // u, ch
    (2900, TutorViseme.wide), // e, e
    (3070, TutorViseme.tongue), // s, n
    (3240, TutorViseme.round), // o, ch
    (3360, TutorViseme.open), // e, i
    (3480, TutorViseme.ee), // i
    (3530, TutorViseme.tongue), // n
    (3590, TutorViseme.bmp), // m
    (3640, TutorViseme.open), // a
    (3710, TutorViseme.tongue), // l
    (3840, TutorViseme.wide), // her smile
  ]),
);

/// "Kein Problem! Du kannst das Mikrofon später in den Einstellungen erlauben." (4.72 s)
const _denied = OnboardingLine(
  text:
      'Kein Problem! Du kannst das Mikrofon später in den '
      'Einstellungen erlauben.',
  hint: 'No problem! You can allow the microphone later in Settings.',
  clip: 'audio/emma/mic/denied.wav',
  chipsAt: 3390,
  end: 4660,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(540, gesture: TutorGesture.nod), // ProBLEM
    FaceCue(960, gesture: TutorGesture.blink), // the "!" pause
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.open), // K, e, i
    (210, TutorViseme.ee), // i
    (260, TutorViseme.tongue), // n
    (320, TutorViseme.bmp), // p
    (380, TutorViseme.round), // r, o
    (520, TutorViseme.bmp), // b
    (560, TutorViseme.tongue), // l
    (700, TutorViseme.wide), // e
    (750, TutorViseme.bmp), // m
    (940, TutorViseme.closed), // pause
    (1100, TutorViseme.rest), // her smile
    (1460, TutorViseme.round), // u
    (1540, TutorViseme.open), // k, a
    (1660, TutorViseme.tongue), // nn, s, t, d
    (1850, TutorViseme.open), // a
    (1910, TutorViseme.tongue), // s
    (1990, TutorViseme.bmp), // M
    (2120, TutorViseme.wide), // i, k
    (2170, TutorViseme.open), // r
    (2270, TutorViseme.round), // o
    (2330, TutorViseme.fv), // f
    (2440, TutorViseme.round), // o
    (2550, TutorViseme.tongue), // n
    (2630, TutorViseme.sh), // s
    (2720, TutorViseme.bmp), // p
    (2800, TutorViseme.wide), // ä
    (2950, TutorViseme.tongue), // t
    (3020, TutorViseme.wide), // e
    (3190, TutorViseme.tongue), // n, d
    (3280, TutorViseme.wide), // e
    (3330, TutorViseme.tongue), // n
    (3390, TutorViseme.open), // E
    (3550, TutorViseme.tongue), // n
    (3610, TutorViseme.sh), // s
    (3670, TutorViseme.tongue), // t
    (3740, TutorViseme.wide), // e
    (3790, TutorViseme.tongue), // ll
    (3860, TutorViseme.round), // u, n, g
    (4030, TutorViseme.tongue), // n
    (4100, TutorViseme.wide), // e, r
    (4220, TutorViseme.tongue), // l
    (4270, TutorViseme.open), // a
    (4380, TutorViseme.round), // u
    (4440, TutorViseme.bmp), // b
    (4510, TutorViseme.tongue), // e, n
    (4660, TutorViseme.wide), // her smile
  ]),
);

/// "Dein Mikrofon ist noch aus… du kannst es in den Einstellungen anschalten." (5.34 s)
const _off = OnboardingLine(
  text:
      'Dein Mikrofon ist noch aus… du kannst es in den Einstellungen '
      'anschalten.',
  hint: 'Your microphone is still off… you can turn it on in Settings.',
  clip: 'audio/emma/mic/off.wav',
  chipsAt: 3860,
  end: 5280,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(1360, gesture: TutorGesture.nod), // AUS
    FaceCue(1960, gesture: TutorGesture.blink), // the "…" pause
  ],
  mouth: VisemeTrack([
    (40, TutorViseme.open), // D, e, i
    (200, TutorViseme.tongue), // n
    (280, TutorViseme.bmp), // M
    (400, TutorViseme.wide), // i, k
    (480, TutorViseme.open), // r
    (600, TutorViseme.round), // o
    (660, TutorViseme.fv), // f
    (750, TutorViseme.round), // o
    (890, TutorViseme.tongue), // n
    (950, TutorViseme.wide), // i
    (1000, TutorViseme.tongue), // s, t, n
    (1230, TutorViseme.round), // o, ch
    (1360, TutorViseme.open), // a
    (1560, TutorViseme.round), // u
    (1690, TutorViseme.tongue), // s
    (1920, TutorViseme.closed), // pause
    (2330, TutorViseme.tongue), // d
    (2360, TutorViseme.round), // u
    (2500, TutorViseme.open), // k, a
    (2760, TutorViseme.tongue), // nn, s, t
    (3040, TutorViseme.wide), // e
    (3160, TutorViseme.tongue), // s
    (3310, TutorViseme.wide), // i
    (3420, TutorViseme.tongue), // n, d
    (3580, TutorViseme.wide), // e
    (3670, TutorViseme.tongue), // n
    (3860, TutorViseme.open), // E, i
    (3910, TutorViseme.ee), // i
    (4000, TutorViseme.tongue), // n
    (4100, TutorViseme.sh), // s
    (4190, TutorViseme.tongue), // t
    (4250, TutorViseme.wide), // e
    (4320, TutorViseme.tongue), // ll
    (4360, TutorViseme.round), // u, n, g
    (4480, TutorViseme.wide), // e
    (4520, TutorViseme.tongue), // n
    (4570, TutorViseme.open), // a
    (4690, TutorViseme.tongue), // n
    (4780, TutorViseme.sh), // sch
    (4880, TutorViseme.open), // a
    (5030, TutorViseme.tongue), // l, t, e, n
    (5180, TutorViseme.wide), // e
    (5240, TutorViseme.tongue), // n
    (5280, TutorViseme.wide), // her smile
  ]),
);
