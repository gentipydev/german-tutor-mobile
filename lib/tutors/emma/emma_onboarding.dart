// Made by tools/timing/make_emma.py of the tutors session from the forced
// alignment of her takes (record_greetings.py --tutor emma), Nico's moments
// moved onto the same words. A re-take needs its line made again;
// the line tests fail until it fits.
import '../../learner/learner_profile.dart';
import '../../live/viseme_track.dart';
import '../../screens/onboarding_lines.dart';
import '../../widgets/tutor_character.dart';
import '../tutor_lines.dart';

/// What Emma says in onboarding.
const emmaOnboarding = OnboardingScript(
  bridge: _bridge,
  level: _level,
  goals: _goals,
  style: _style,
  levelReplies: {
    CefrLevel.a0: _levelA0,
    CefrLevel.a1: _levelA1,
    CefrLevel.a2: _levelA2,
    CefrLevel.b1: _levelB1,
    CefrLevel.b2: _levelB2,
    CefrLevel.c1: _levelC1,
  },
  goalsReplies: {
    CefrLevel.a0: _goalsReplyA,
    CefrLevel.a1: _goalsReplyA,
    CefrLevel.a2: _goalsReplyA,
    CefrLevel.b1: _goalsReplyB,
    CefrLevel.b2: _goalsReplyB,
    CefrLevel.c1: _goalsReplyC,
  },
  closing: _closing,
  levelClosings: {
    CefrLevel.a0: _closingA0,
    CefrLevel.a1: _closingA1,
    CefrLevel.a2: _closingA2,
    CefrLevel.b1: _closingB1,
    CefrLevel.b2: _closingB2,
    CefrLevel.c1: _closingC1,
  },
);

/// "Bevor wir loslegen: Darf ich dich kurz kennenlernen?" (3.41 s)
const _bridge = OnboardingLine(
  text: 'Bevor wir loslegen: Darf ich dich kurz kennenlernen?',
  hint: 'Before we start: may I get to know you a little?',
  clip: 'audio/emma/onboarding/bridge.wav',
  chipsAt: 1860,
  askAt: 2180,
  end: 3340,
  face: [
    FaceCue(1430, gesture: TutorGesture.blink), // the ":" pause
  ],
  mouth: VisemeTrack([
    (40, TutorViseme.wide), // e
    (130, TutorViseme.fv), // v (said f)
    (260, TutorViseme.round), // o
    (410, TutorViseme.fv), // w
    (490, TutorViseme.ee), // i
    (550, TutorViseme.tongue), // l
    (720, TutorViseme.round), // o
    (790, TutorViseme.tongue), // s, l
    (1060, TutorViseme.wide), // e, g, e
    (1140, TutorViseme.tongue), // n
    (1330, TutorViseme.closed), // pause
    (1490, TutorViseme.rest), // her smile
    (1850, TutorViseme.tongue), // D
    (1880, TutorViseme.open), // a, r
    (2000, TutorViseme.fv), // f
    (2050, TutorViseme.wide), // i
    (2150, TutorViseme.tongue), // d
    (2210, TutorViseme.wide), // i
    (2270, TutorViseme.ee), // ch
    (2310, TutorViseme.round), // k, u, r
    (2560, TutorViseme.tongue), // tz
    (2610, TutorViseme.wide), // k, e
    (2790, TutorViseme.tongue), // nn
    (2830, TutorViseme.wide), // e
    (2870, TutorViseme.tongue), // n, l
    (3000, TutorViseme.wide), // e
    (3140, TutorViseme.tongue), // n, e, n
    (3340, TutorViseme.closed),
  ]),
);

/// "Auf welchem Niveau bist du gerade in Deutsch?" (2.72 s)
const _level = OnboardingLine(
  text: 'Auf welchem Niveau bist du gerade in Deutsch?',
  hint: 'What level is your German at right now?',
  clip: 'audio/emma/onboarding/level.wav',
  askAt: 1705,
  end: 2610,
  mouth: VisemeTrack([
    (50, TutorViseme.open), // Au
    (120, TutorViseme.round), // (u)
    (160, TutorViseme.fv), // f, w
    (250, TutorViseme.wide), // e
    (360, TutorViseme.tongue), // l
    (400, TutorViseme.ee), // ch
    (480, TutorViseme.wide), // e
    (530, TutorViseme.bmp), // m
    (620, TutorViseme.tongue), // N
    (700, TutorViseme.ee), // i
    (790, TutorViseme.fv), // v
    (820, TutorViseme.round), // eau
    (1060, TutorViseme.bmp), // b
    (1120, TutorViseme.wide), // i
    (1190, TutorViseme.tongue), // s, t, d
    (1350, TutorViseme.round), // u
    (1480, TutorViseme.wide), // g, e
    (1600, TutorViseme.open), // r, a
    (1800, TutorViseme.tongue), // d
    (1840, TutorViseme.wide), // e, i
    (2000, TutorViseme.tongue), // n, D
    (2160, TutorViseme.round), // eu
    (2350, TutorViseme.tongue), // t
    (2430, TutorViseme.sh), // sch
    (2610, TutorViseme.closed),
  ]),
);

/// "Wofür möchtest du Deutsch vor allem nutzen?" (2.38 s)
const _goals = OnboardingLine(
  text: 'Wofür möchtest du Deutsch vor allem nutzen?',
  hint: 'What do you mainly want to use German for?',
  clip: 'audio/emma/onboarding/goals.wav',
  askAt: 1435,
  end: 2300,
  mouth: VisemeTrack([
    (70, TutorViseme.fv), // w
    (100, TutorViseme.round), // o
    (220, TutorViseme.fv), // f
    (330, TutorViseme.round), // ü
    (440, TutorViseme.bmp), // m
    (510, TutorViseme.round), // ö
    (590, TutorViseme.ee), // ch
    (630, TutorViseme.tongue), // t
    (700, TutorViseme.wide), // e
    (750, TutorViseme.tongue), // s, t, d
    (900, TutorViseme.round), // u
    (1080, TutorViseme.tongue), // d
    (1110, TutorViseme.round), // eu
    (1270, TutorViseme.tongue), // t
    (1320, TutorViseme.sh), // sch
    (1450, TutorViseme.fv), // v
    (1540, TutorViseme.round), // o
    (1570, TutorViseme.open), // r, a
    (1710, TutorViseme.tongue), // ll
    (1770, TutorViseme.wide), // e
    (1810, TutorViseme.bmp), // m
    (1880, TutorViseme.tongue), // n
    (1920, TutorViseme.round), // u
    (1990, TutorViseme.tongue), // tz, en
    (2300, TutorViseme.closed),
  ]),
);

/// "Wie lernst du am liebsten?" (1.54 s)
const _style = OnboardingLine(
  text: 'Wie lernst du am liebsten?',
  hint: 'How do you like to learn best?',
  clip: 'audio/emma/onboarding/style.wav',
  askAt: 540,
  end: 1480,
  mouth: VisemeTrack([
    (60, TutorViseme.fv), // W
    (110, TutorViseme.ee), // ie
    (250, TutorViseme.tongue), // l
    (320, TutorViseme.wide), // e, r
    (450, TutorViseme.tongue), // n, s, t, d
    (660, TutorViseme.round), // u
    (760, TutorViseme.open), // a
    (850, TutorViseme.bmp), // m
    (980, TutorViseme.tongue), // l
    (1080, TutorViseme.bmp), // b
    (1150, TutorViseme.tongue), // s, t, n
    (1480, TutorViseme.closed),
  ]),
);

/// "Perfekt… dann starten wir ganz entspannt von Grund auf." (3.28 s)
const _levelA0 = OnboardingLine(
  text: 'Perfekt… dann starten wir ganz entspannt von\u00A0Grund\u00A0auf.',
  hint: "Perfect… then we'll start from scratch, nice and relaxed.",
  clip: 'audio/emma/onboarding/level_a0.wav',
  clearAt: 570,
  end: 3070,
  face: [
    FaceCue(870, gesture: TutorGesture.blink), // the "…" pause
    FaceCue(2180, gesture: TutorGesture.nod), // entSPANNT
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.bmp), // P
    (100, TutorViseme.wide), // e, r
    (200, TutorViseme.fv), // f
    (280, TutorViseme.wide), // e, k
    (480, TutorViseme.tongue), // t
    (590, TutorViseme.closed), // the "…" pause
    (750, TutorViseme.rest), // her smile
    (1080, TutorViseme.open), // a
    (1160, TutorViseme.tongue), // nn
    (1230, TutorViseme.sh), // s
    (1300, TutorViseme.tongue), // t
    (1340, TutorViseme.open), // a, r
    (1540, TutorViseme.tongue), // t, en
    (1650, TutorViseme.ee), // i
    (1730, TutorViseme.open), // r, g, a
    (1900, TutorViseme.tongue), // n, z
    (2010, TutorViseme.wide), // e
    (2090, TutorViseme.tongue), // n, t
    (2160, TutorViseme.sh), // s
    (2210, TutorViseme.bmp), // p
    (2260, TutorViseme.open), // a
    (2350, TutorViseme.tongue), // nn, t
    (2440, TutorViseme.fv), // v
    (2520, TutorViseme.round), // o
    (2580, TutorViseme.tongue), // n
    (2680, TutorViseme.round), // G, r, u
    (2820, TutorViseme.tongue), // n, d
    (2910, TutorViseme.open), // a
    (3010, TutorViseme.round), // u
    (3070, TutorViseme.wide), // her smile
  ]),
);

/// "Super… auf deinen Grundlagen bauen wir jetzt Schritt für Schritt auf." (4.63 s)
const _levelA1 = OnboardingLine(
  text:
      'Super… auf deinen Grundlagen bauen wir jetzt '
      'Schritt\u00A0für\u00A0Schritt\u00A0auf.',
  hint: "Great… now we'll build on your basics, step by step.",
  clip: 'audio/emma/onboarding/level_a1.wav',
  clearAt: 530,
  end: 4510,
  face: [
    FaceCue(910, gesture: TutorGesture.blink), // the "…" pause
    FaceCue(3110, gesture: TutorGesture.nod), // SCHRITT
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.tongue), // S
    (150, TutorViseme.round), // u
    (230, TutorViseme.bmp), // p
    (320, TutorViseme.open), // er
    (550, TutorViseme.closed), // the "…" pause
    (710, TutorViseme.rest), // her smile
    (1060, TutorViseme.open), // a
    (1110, TutorViseme.round), // u
    (1140, TutorViseme.fv), // f
    (1190, TutorViseme.tongue), // d
    (1260, TutorViseme.open), // e
    (1360, TutorViseme.ee), // i
    (1400, TutorViseme.tongue), // n, en
    (1570, TutorViseme.round), // G, r, u
    (1720, TutorViseme.tongue), // n, d, l
    (1910, TutorViseme.open), // a, g
    (2100, TutorViseme.tongue), // n
    (2210, TutorViseme.bmp), // b
    (2270, TutorViseme.open), // a
    (2400, TutorViseme.round), // u
    (2430, TutorViseme.tongue), // en
    (2590, TutorViseme.ee), // i
    (2760, TutorViseme.wide), // e
    (2830, TutorViseme.tongue), // t, z, t
    (3060, TutorViseme.sh), // Sch
    (3180, TutorViseme.wide), // r, i
    (3350, TutorViseme.tongue), // tt
    (3430, TutorViseme.fv), // f
    (3610, TutorViseme.round), // ü
    (3800, TutorViseme.sh), // Sch
    (3920, TutorViseme.wide), // r, i
    (4060, TutorViseme.tongue), // tt
    (4230, TutorViseme.open), // a
    (4320, TutorViseme.round), // u
    (4420, TutorViseme.fv), // f
    (4510, TutorViseme.wide),
  ]),
);

/// "Klasse… da können wir gleich mit echten Sätzen anfangen." (3.70 s)
const _levelA2 = OnboardingLine(
  text: 'Klasse… da können wir gleich mit\u00A0echten Sätzen anfangen.',
  clip: 'audio/emma/onboarding/level_a2.wav',
  clearAt: 430,
  end: 3630,
  face: [
    FaceCue(750, gesture: TutorGesture.blink), // the "…" pause
    FaceCue(2255, gesture: TutorGesture.nod), // ECHten
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.tongue), // K, l
    (150, TutorViseme.open), // a
    (230, TutorViseme.tongue), // ss
    (330, TutorViseme.wide), // e
    (450, TutorViseme.closed), // the "…" pause
    (610, TutorViseme.rest), // her smile
    (890, TutorViseme.open), // a
    (1090, TutorViseme.round), // k, ö
    (1220, TutorViseme.tongue), // nn, en
    (1410, TutorViseme.fv), // w
    (1470, TutorViseme.ee), // i
    (1560, TutorViseme.open), // r
    (1650, TutorViseme.tongue), // g, l
    (1760, TutorViseme.open), // e
    (1850, TutorViseme.ee), // i, ch
    (2060, TutorViseme.bmp), // m
    (2110, TutorViseme.wide), // i
    (2150, TutorViseme.tongue), // t
    (2310, TutorViseme.wide), // e
    (2380, TutorViseme.ee), // ch
    (2510, TutorViseme.tongue), // t, en, S
    (2740, TutorViseme.wide), // ä
    (2840, TutorViseme.tongue), // tz, en
    (3160, TutorViseme.open), // a
    (3230, TutorViseme.tongue), // n
    (3300, TutorViseme.fv), // f
    (3390, TutorViseme.open), // a, ng
    (3570, TutorViseme.tongue), // n
    (3630, TutorViseme.wide),
  ]),
);

/// "Stark… ab jetzt bringen wir noch mehr Fluss in deine Gespräche." (4.12 s)
const _levelB1 = OnboardingLine(
  text:
      'Stark… ab jetzt bringen wir noch mehr Fluss '
      'in\u00A0deine\u00A0Gespräche.',
  clip: 'audio/emma/onboarding/level_b1.wav',
  clearAt: 540,
  end: 4060,
  face: [
    FaceCue(910, gesture: TutorGesture.blink), // the "…" pause
    FaceCue(2590, gesture: TutorGesture.nod), // FLUSS
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.sh), // S
    (170, TutorViseme.tongue), // t
    (240, TutorViseme.open), // a, r, k
    (560, TutorViseme.closed), // pause
    (720, TutorViseme.rest), // her smile
    (1050, TutorViseme.open), // a
    (1120, TutorViseme.bmp), // b
    (1210, TutorViseme.ee), // j
    (1270, TutorViseme.wide), // e
    (1360, TutorViseme.tongue), // t, z, t
    (1570, TutorViseme.bmp), // b
    (1610, TutorViseme.wide), // r, i, ng
    (1820, TutorViseme.tongue), // en
    (1910, TutorViseme.fv), // w
    (1940, TutorViseme.ee), // i
    (2000, TutorViseme.tongue), // n
    (2050, TutorViseme.round), // o, ch
    (2210, TutorViseme.bmp), // m
    (2320, TutorViseme.wide), // e
    (2500, TutorViseme.open), // r
    (2530, TutorViseme.fv), // F
    (2670, TutorViseme.tongue), // l
    (2730, TutorViseme.round), // u
    (2810, TutorViseme.tongue), // ss
    (2990, TutorViseme.wide), // i
    (3090, TutorViseme.tongue), // n, d
    (3200, TutorViseme.open), // e
    (3300, TutorViseme.ee), // i
    (3330, TutorViseme.tongue), // n
    (3370, TutorViseme.wide), // e, G, e
    (3510, TutorViseme.sh), // s
    (3590, TutorViseme.bmp), // p
    (3640, TutorViseme.wide), // r, ä
    (3850, TutorViseme.ee), // ch
    (3940, TutorViseme.wide), // e, dying away into her smile
  ]),
);

/// "Sehr gut… dann feilen wir an Ausdruck, Tempo und feinen Nuancen." (4.62 s)
const _levelB2 = OnboardingLine(
  text:
      'Sehr gut… dann feilen wir an\u00A0Ausdruck, Tempo '
      'und\u00A0feinen\u00A0Nuancen.',
  clip: 'audio/emma/onboarding/level_b2.wav',
  clearAt: 530,
  end: 4560,
  face: [
    FaceCue(890, gesture: TutorGesture.blink), // the "…" pause
    FaceCue(2690, gesture: TutorGesture.nod), // TEMpo
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.tongue), // S
    (130, TutorViseme.wide), // e
    (260, TutorViseme.open), // r
    (300, TutorViseme.round), // g, u
    (420, TutorViseme.tongue), // t
    (550, TutorViseme.closed), // the "…" pause
    (710, TutorViseme.rest), // her smile
    (1070, TutorViseme.open), // a
    (1170, TutorViseme.tongue), // nn
    (1250, TutorViseme.fv), // f
    (1390, TutorViseme.open), // e
    (1530, TutorViseme.ee), // i
    (1560, TutorViseme.tongue), // l, en
    (1760, TutorViseme.fv), // w
    (1810, TutorViseme.ee), // i
    (1870, TutorViseme.open), // r, a
    (2010, TutorViseme.tongue), // n
    (2160, TutorViseme.open), // A
    (2250, TutorViseme.round), // u
    (2300, TutorViseme.tongue), // s, d
    (2460, TutorViseme.round), // r, u, ck
    (2710, TutorViseme.tongue), // T
    (2800, TutorViseme.wide), // e
    (2870, TutorViseme.bmp), // m, p
    (3040, TutorViseme.round), // o, u
    (3410, TutorViseme.tongue), // n, d
    (3570, TutorViseme.fv), // f
    (3720, TutorViseme.open), // e
    (3820, TutorViseme.ee), // i
    (3850, TutorViseme.tongue), // n, en, N
    (4090, TutorViseme.round), // u
    (4170, TutorViseme.open), // an
    (4310, TutorViseme.tongue), // c, en
    (4560, TutorViseme.wide), // her smile
  ]),
);

/// "Beeindruckend… da unterhalten wir uns auf Augenhöhe und gehen ins Detail." (4.96 s)
const _levelC1 = OnboardingLine(
  text:
      'Beeindruckend… da unterhalten wir uns auf\u00A0Augenhöhe '
      'und gehen ins\u00A0Detail.',
  clip: 'audio/emma/onboarding/level_c1.wav',
  clearAt: 920,
  end: 4860,
  face: [FaceCue(0, mood: TutorMood.proud)],
  mouth: VisemeTrack([
    (40, TutorViseme.wide), // e
    (120, TutorViseme.open), // e
    (260, TutorViseme.ee), // i
    (310, TutorViseme.tongue), // n, d
    (450, TutorViseme.round), // r, u, ck
    (720, TutorViseme.tongue), // n, d
    (940, TutorViseme.closed), // pause
    (1100, TutorViseme.rest), // her smile
    (1460, TutorViseme.open), // a
    (1630, TutorViseme.round), // u
    (1660, TutorViseme.tongue), // n, t
    (1730, TutorViseme.open), // er, h, a
    (1960, TutorViseme.tongue), // l, t, en
    (2270, TutorViseme.ee), // i
    (2400, TutorViseme.round), // u
    (2500, TutorViseme.tongue), // n, s
    (2660, TutorViseme.open), // a
    (2760, TutorViseme.round), // u
    (2790, TutorViseme.fv), // f
    (2940, TutorViseme.open), // A
    (3040, TutorViseme.round), // u, g
    (3160, TutorViseme.tongue), // en
    (3230, TutorViseme.round), // h, ö
    (3440, TutorViseme.wide), // e
    (3570, TutorViseme.round), // u
    (3600, TutorViseme.tongue), // n, d
    (3770, TutorViseme.wide), // g, e
    (3920, TutorViseme.tongue), // en
    (4100, TutorViseme.wide), // i
    (4140, TutorViseme.tongue), // n, s, D
    (4440, TutorViseme.wide), // e
    (4520, TutorViseme.tongue), // t
    (4660, TutorViseme.open), // a
    (4820, TutorViseme.ee), // i
    (4860, TutorViseme.wide), // her smile
  ]),
);

/// "Super! Dann suche ich passende Themen für dich aus." (3.77 s)
const _goalsReplyA = OnboardingLine(
  text: 'Super! Dann suche ich passende Themen für\u00A0dich\u00A0aus.',
  hint: "Great! Then I'll pick topics for you.",
  clip: 'audio/emma/onboarding/goals_reply_a.wav',
  end: 3690,
  face: [
    FaceCue(10, gesture: TutorGesture.browFlash), // SUper
    FaceCue(920, gesture: TutorGesture.blink), // the "!" pause
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.tongue), // S
    (200, TutorViseme.round), // u
    (300, TutorViseme.bmp), // p
    (390, TutorViseme.open), // e, r
    (620, TutorViseme.closed), // the "!" pause
    (780, TutorViseme.rest), // her smile
    (1110, TutorViseme.open), // D, a
    (1180, TutorViseme.tongue), // nn, s
    (1360, TutorViseme.round), // u, ch
    (1540, TutorViseme.wide), // e, i
    (1720, TutorViseme.ee), // ch
    (1770, TutorViseme.bmp), // p
    (1870, TutorViseme.open), // a
    (2010, TutorViseme.tongue), // ss, en, d
    (2220, TutorViseme.wide), // e
    (2290, TutorViseme.tongue), // T, h
    (2400, TutorViseme.wide), // e
    (2530, TutorViseme.bmp), // m
    (2590, TutorViseme.tongue), // en
    (2760, TutorViseme.fv), // f
    (2880, TutorViseme.round), // ü
    (2940, TutorViseme.open), // r, d
    (3010, TutorViseme.tongue), // d
    (3040, TutorViseme.wide), // i
    (3120, TutorViseme.ee), // ch
    (3270, TutorViseme.open), // a
    (3370, TutorViseme.round), // u
    (3480, TutorViseme.tongue), // s
    (3690, TutorViseme.wide),
  ]),
);

/// "Alles klar! Dann suche ich Themen aus, die dir wirklich etwas bringen. Und jetzt noch eine letzte Frage." (6.88 s)
const _goalsReplyB = OnboardingLine(
  text:
      'Alles klar! Dann suche ich Themen aus, die dir wirklich etwas '
      'bringen. Und jetzt noch eine letzte Frage.',
  clip: 'audio/emma/onboarding/goals_reply_b.wav',
  end: 6800,
  face: [
    FaceCue(420, gesture: TutorGesture.browFlash), // KLAR
    FaceCue(1060, gesture: TutorGesture.blink), // the "!" pause
    FaceCue(4570, gesture: TutorGesture.blink), // the "." pause
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.open), // A
    (140, TutorViseme.tongue), // ll
    (190, TutorViseme.wide), // e
    (250, TutorViseme.tongue), // s, k, l
    (480, TutorViseme.open), // a, r
    (750, TutorViseme.closed), // the "!" pause
    (910, TutorViseme.rest), // her smile
    (1270, TutorViseme.open), // D, a
    (1370, TutorViseme.tongue), // nn, s
    (1620, TutorViseme.round), // u, ch
    (1810, TutorViseme.wide), // e, i
    (1970, TutorViseme.ee), // ch
    (2050, TutorViseme.tongue), // T, h
    (2200, TutorViseme.wide), // e
    (2310, TutorViseme.bmp), // m
    (2380, TutorViseme.tongue), // en
    (2440, TutorViseme.open), // a
    (2580, TutorViseme.round), // u
    (2680, TutorViseme.tongue), // s, d
    (2940, TutorViseme.ee), // ie, d, i, r
    (3100, TutorViseme.tongue), // d
    (3140, TutorViseme.ee), // i
    (3320, TutorViseme.fv), // w
    (3410, TutorViseme.ee), // i
    (3470, TutorViseme.open), // r
    (3510, TutorViseme.tongue), // k, l
    (3650, TutorViseme.ee), // ch
    (3720, TutorViseme.wide), // e
    (3790, TutorViseme.tongue), // t
    (3860, TutorViseme.fv), // w
    (3900, TutorViseme.open), // a
    (3960, TutorViseme.tongue), // s
    (4040, TutorViseme.bmp), // b
    (4120, TutorViseme.wide), // r, i, ng, e
    (4390, TutorViseme.tongue), // n
    (4480, TutorViseme.closed), // the "." pause
    (4640, TutorViseme.rest), // her smile
    (5000, TutorViseme.round), // U
    (5100, TutorViseme.tongue), // n, d, j
    (5390, TutorViseme.ee), // j
    (5460, TutorViseme.wide), // e
    (5510, TutorViseme.tongue), // t, z, t, n
    (5730, TutorViseme.round), // o, ch
    (5850, TutorViseme.open), // e
    (5960, TutorViseme.tongue), // n
    (6000, TutorViseme.wide), // e
    (6060, TutorViseme.tongue), // l
    (6120, TutorViseme.wide), // e
    (6190, TutorViseme.tongue), // t, z, t
    (6350, TutorViseme.wide), // e
    (6390, TutorViseme.fv), // F, r
    (6540, TutorViseme.open), // a, g
    (6710, TutorViseme.wide), // e, her smile
  ]),
);

/// "Gut zu wissen. Dann richte ich unsere Gespräche ganz danach aus. Bleibt nur noch eine letzte Frage." (6.30 s)
const _goalsReplyC = OnboardingLine(
  text:
      'Gut zu wissen. Dann richte ich unsere Gespräche ganz danach aus. '
      'Bleibt nur noch eine letzte Frage.',
  clip: 'audio/emma/onboarding/goals_reply_c.wav',
  end: 6230,
  face: [
    FaceCue(10, gesture: TutorGesture.browFlash), // GUT
    FaceCue(1160, gesture: TutorGesture.blink), // the "." pause
    FaceCue(4070, gesture: TutorGesture.blink), // the "." pause
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.round), // G, u
    (170, TutorViseme.tongue), // t, z
    (330, TutorViseme.round), // u
    (390, TutorViseme.fv), // w
    (470, TutorViseme.wide), // i
    (550, TutorViseme.tongue), // ss, en
    (920, TutorViseme.closed), // pause
    (1300, TutorViseme.open), // a
    (1400, TutorViseme.tongue), // nn
    (1490, TutorViseme.wide), // r, i
    (1650, TutorViseme.ee), // ch
    (1730, TutorViseme.tongue), // t
    (1770, TutorViseme.wide), // e, i
    (1910, TutorViseme.ee), // ch
    (1980, TutorViseme.round), // u
    (2090, TutorViseme.tongue), // n, s
    (2210, TutorViseme.wide), // e, r, e, g, e
    (2450, TutorViseme.sh), // s
    (2530, TutorViseme.bmp), // p
    (2600, TutorViseme.wide), // r, ä
    (2820, TutorViseme.ee), // ch
    (2910, TutorViseme.wide), // e
    (3000, TutorViseme.open), // g, a
    (3140, TutorViseme.tongue), // n, z, d
    (3320, TutorViseme.open), // a
    (3390, TutorViseme.tongue), // n
    (3430, TutorViseme.open), // a, ch, a
    (3750, TutorViseme.round), // u
    (3810, TutorViseme.tongue), // s
    (4010, TutorViseme.closed), // pause
    (4170, TutorViseme.rest), // her smile
    (4480, TutorViseme.tongue), // B, l
    (4540, TutorViseme.open), // e
    (4600, TutorViseme.ee), // i
    (4640, TutorViseme.bmp), // b
    (4670, TutorViseme.tongue), // t, n
    (4760, TutorViseme.round), // u, r
    (4840, TutorViseme.tongue), // n
    (4900, TutorViseme.round), // o, ch
    (5070, TutorViseme.open), // e, i
    (5120, TutorViseme.ee), // i
    (5190, TutorViseme.tongue), // n
    (5260, TutorViseme.wide), // e
    (5310, TutorViseme.tongue), // l
    (5400, TutorViseme.wide), // e
    (5480, TutorViseme.tongue), // t, z, t
    (5670, TutorViseme.wide), // e
    (5730, TutorViseme.fv), // F, r
    (5880, TutorViseme.open), // a, g
    (6130, TutorViseme.wide), // e, her smile
  ]),
);

/// "Wunderbar… jetzt habe ich ein gutes Bild von dir und passe mich deinem Lernstil an. Dann können wir gerne loslegen!" (7.36 s)
const _closing = OnboardingLine(
  text:
      'Wunderbar… jetzt habe ich ein gutes Bild von dir und passe '
      'mich deinem Lernstil an. Dann können wir gerne loslegen!',
  hint: "Wonderful… now I have a good picture of you, and I'll adapt to how you like to learn. Let's get started!",
  clip: 'audio/emma/onboarding/closing.wav',
  end: 7300,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(5320, gesture: TutorGesture.blink), // the "." pause
    FaceCue(6730, gesture: TutorGesture.nod), // LOSlegen
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.fv), // w
    (140, TutorViseme.round), // u
    (210, TutorViseme.tongue), // n, d
    (350, TutorViseme.open), // e, r, b, a, r
    (420, TutorViseme.bmp), // b
    (500, TutorViseme.open), // e, r, b, a, r
    (770, TutorViseme.closed), // pause
    (1110, TutorViseme.ee), // j
    (1250, TutorViseme.wide), // e
    (1320, TutorViseme.tongue), // t, z, t
    (1490, TutorViseme.open), // h, a, b
    (1580, TutorViseme.bmp), // b
    (1630, TutorViseme.wide), // e, i
    (1700, TutorViseme.ee), // ch
    (1750, TutorViseme.open), // e, i
    (1880, TutorViseme.tongue), // n
    (1950, TutorViseme.round), // g, u
    (2100, TutorViseme.tongue), // t
    (2150, TutorViseme.wide), // e
    (2180, TutorViseme.tongue), // s
    (2250, TutorViseme.bmp), // B
    (2340, TutorViseme.wide), // i
    (2450, TutorViseme.tongue), // l, d
    (2510, TutorViseme.fv), // v
    (2590, TutorViseme.round), // o
    (2650, TutorViseme.tongue), // n, d
    (2790, TutorViseme.ee), // i
    (2990, TutorViseme.open), // r
    (3080, TutorViseme.round), // u
    (3120, TutorViseme.tongue), // n, d
    (3170, TutorViseme.bmp), // p
    (3290, TutorViseme.open), // a
    (3440, TutorViseme.tongue), // ss, e
    (3550, TutorViseme.wide), // e
    (3600, TutorViseme.bmp), // m
    (3680, TutorViseme.wide), // i
    (3760, TutorViseme.ee), // ch
    (3840, TutorViseme.tongue), // d
    (3940, TutorViseme.open), // e, i, n
    (4090, TutorViseme.ee), // i
    (4120, TutorViseme.tongue), // n
    (4200, TutorViseme.bmp), // m
    (4360, TutorViseme.tongue), // l
    (4390, TutorViseme.wide), // e, r
    (4540, TutorViseme.tongue), // n
    (4610, TutorViseme.sh), // s
    (4700, TutorViseme.tongue), // t
    (4780, TutorViseme.ee), // i
    (4870, TutorViseme.tongue), // l
    (4920, TutorViseme.open), // a
    (5070, TutorViseme.tongue), // n
    (5260, TutorViseme.closed), // the "." pause
    (5420, TutorViseme.rest), // her smile
    (5780, TutorViseme.open), // D, a
    (5920, TutorViseme.tongue), // nn
    (6010, TutorViseme.round), // k, ö
    (6160, TutorViseme.tongue), // nn, en, w
    (6300, TutorViseme.ee), // i
    (6360, TutorViseme.open), // r
    (6410, TutorViseme.wide), // g, e, r, n, e
    (6600, TutorViseme.tongue), // n
    (6640, TutorViseme.wide), // e
    (6700, TutorViseme.tongue), // l
    (6810, TutorViseme.round), // o
    (6890, TutorViseme.tongue), // s, l
    (7120, TutorViseme.wide), // e, g, e
    (7190, TutorViseme.tongue), // n
    (7300, TutorViseme.wide), // her smile
  ]),
);

/// "Perfekt… jetzt weiß ich, wo du stehst. Dann können wir gerne loslegen – ganz entspannt und von Grund auf!" (7.49 s)
const _closingA0 = OnboardingLine(
  text:
      'Perfekt… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
      'gerne loslegen\u00A0– ganz entspannt und von\u00A0Grund\u00A0auf!',
  hint: "Perfect… now I know where you stand. Let's get started\u00A0– nice and relaxed, from scratch!",
  clip: 'audio/emma/onboarding/closing_a0.wav',
  clearAt: 520,
  end: 7380,
  face: [
    FaceCue(2570, gesture: TutorGesture.blink), // the "." pause
    FaceCue(4960, gesture: TutorGesture.blink), // the dash
    FaceCue(5745, gesture: TutorGesture.nod), // entSPANNT
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.bmp), // P
    (110, TutorViseme.wide), // e
    (190, TutorViseme.fv), // f
    (290, TutorViseme.wide), // e, k
    (460, TutorViseme.tongue), // t
    (540, TutorViseme.closed), // pause
    (700, TutorViseme.rest), // her smile
    (1060, TutorViseme.ee), // j
    (1130, TutorViseme.wide), // e
    (1170, TutorViseme.tongue), // t, z, t
    (1360, TutorViseme.fv), // w
    (1390, TutorViseme.open), // e
    (1470, TutorViseme.ee), // i
    (1540, TutorViseme.tongue), // ß
    (1620, TutorViseme.wide), // i
    (1700, TutorViseme.ee), // ch
    (1790, TutorViseme.fv), // w
    (1830, TutorViseme.round), // o
    (2050, TutorViseme.sh), // s
    (2150, TutorViseme.tongue), // t
    (2210, TutorViseme.wide), // e
    (2330, TutorViseme.tongue), // s, t
    (2540, TutorViseme.closed), // pause
    (2700, TutorViseme.rest), // her smile
    (3060, TutorViseme.open), // a
    (3190, TutorViseme.tongue), // nn
    (3340, TutorViseme.round), // k, ö
    (3480, TutorViseme.tongue), // nn, en
    (3700, TutorViseme.ee), // i
    (3780, TutorViseme.open), // r
    (3840, TutorViseme.wide), // g, e
    (4020, TutorViseme.tongue), // n
    (4070, TutorViseme.wide), // e
    (4110, TutorViseme.tongue), // l
    (4260, TutorViseme.round), // o
    (4320, TutorViseme.tongue), // s, l
    (4580, TutorViseme.wide), // e, g
    (4650, TutorViseme.tongue), // en
    (4770, TutorViseme.closed), // pause
    (4930, TutorViseme.rest), // her smile
    (5270, TutorViseme.open), // g, a
    (5400, TutorViseme.tongue), // n, z
    (5570, TutorViseme.wide), // e
    (5660, TutorViseme.tongue), // n, t
    (5750, TutorViseme.sh), // s
    (5840, TutorViseme.bmp), // p
    (5920, TutorViseme.open), // a
    (6000, TutorViseme.tongue), // nn, t
    (6280, TutorViseme.round), // u
    (6340, TutorViseme.tongue), // n, d
    (6450, TutorViseme.fv), // v
    (6510, TutorViseme.round), // o
    (6600, TutorViseme.tongue), // n
    (6710, TutorViseme.round), // G, r, u
    (6900, TutorViseme.tongue), // n, d
    (7080, TutorViseme.open), // a
    (7230, TutorViseme.round), // u
    (7280, TutorViseme.fv), // f
    (7380, TutorViseme.wide),
  ]),
);

/// "Super… jetzt weiß ich, wo du stehst. Dann können wir gerne loslegen und Schritt für Schritt auf deinen Grundlagen aufbauen!" (7.30 s)
const _closingA1 = OnboardingLine(
  text:
      'Super… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
      'gerne loslegen und Schritt\u00A0für\u00A0Schritt auf\u00A0deinen '
      'Grundlagen\u00A0aufbauen!',
  hint: "Great… now I know where you stand. Let's get started and build on your basics, step by step!",
  clip: 'audio/emma/onboarding/closing_a1.wav',
  clearAt: 610,
  end: 7230,
  face: [
    FaceCue(2730, gesture: TutorGesture.blink), // the "." pause
    FaceCue(4760, gesture: TutorGesture.nod), // SCHRITT
  ],
  mouth: VisemeTrack([
    (40, TutorViseme.tongue), // S
    (200, TutorViseme.round), // u
    (310, TutorViseme.bmp), // p
    (410, TutorViseme.open), // er
    (630, TutorViseme.closed), // pause
    (790, TutorViseme.rest), // her smile
    (1060, TutorViseme.ee), // j
    (1130, TutorViseme.wide), // e
    (1170, TutorViseme.tongue), // t, z, t
    (1340, TutorViseme.fv), // w
    (1370, TutorViseme.open), // e
    (1480, TutorViseme.ee), // i
    (1540, TutorViseme.tongue), // ß
    (1610, TutorViseme.wide), // i
    (1680, TutorViseme.ee), // ch
    (1770, TutorViseme.fv), // w
    (1880, TutorViseme.round), // o
    (2040, TutorViseme.sh), // s
    (2150, TutorViseme.tongue), // t
    (2220, TutorViseme.wide), // e
    (2410, TutorViseme.tongue), // s, t
    (2650, TutorViseme.closed), // pause
    (3000, TutorViseme.open), // a
    (3090, TutorViseme.tongue), // nn
    (3190, TutorViseme.round), // k, ö
    (3280, TutorViseme.tongue), // nn, en
    (3500, TutorViseme.ee), // i
    (3540, TutorViseme.open), // r
    (3580, TutorViseme.wide), // g, e
    (3760, TutorViseme.tongue), // n
    (3810, TutorViseme.wide), // e
    (3850, TutorViseme.tongue), // l
    (4050, TutorViseme.round), // o
    (4080, TutorViseme.tongue), // s, l
    (4310, TutorViseme.wide), // e, g
    (4440, TutorViseme.tongue), // en
    (4600, TutorViseme.round), // u
    (4640, TutorViseme.tongue), // n, d
    (4710, TutorViseme.sh), // Sch
    (4850, TutorViseme.wide), // r, i
    (4960, TutorViseme.tongue), // tt
    (5000, TutorViseme.fv), // f
    (5110, TutorViseme.round), // ü
    (5170, TutorViseme.sh), // Sch
    (5290, TutorViseme.wide), // r, i
    (5430, TutorViseme.tongue), // tt
    (5540, TutorViseme.open), // a
    (5580, TutorViseme.round), // u
    (5610, TutorViseme.fv), // f
    (5670, TutorViseme.tongue), // d
    (5750, TutorViseme.open), // e
    (5890, TutorViseme.tongue), // n, en
    (6010, TutorViseme.round), // G, r, u
    (6160, TutorViseme.tongue), // n, d, l
    (6340, TutorViseme.open), // a, g
    (6490, TutorViseme.tongue), // n
    (6630, TutorViseme.open), // a
    (6720, TutorViseme.round), // u
    (6770, TutorViseme.fv), // f
    (6850, TutorViseme.bmp), // b
    (6930, TutorViseme.open), // a
    (7050, TutorViseme.round), // u
    (7090, TutorViseme.tongue), // en
    (7230, TutorViseme.wide), // her smile
  ]),
);

/// "Klasse… jetzt weiß ich, wo du stehst. Dann können wir gerne gleich mit echten Sätzen loslegen!" (6.23 s)
const _closingA2 = OnboardingLine(
  text:
      'Klasse… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
      'gerne gleich mit\u00A0echten Sätzen loslegen!',
  clip: 'audio/emma/onboarding/closing_a2.wav',
  clearAt: 630,
  end: 6170,
  face: [
    FaceCue(2870, gesture: TutorGesture.blink), // the "." pause
    FaceCue(4705, gesture: TutorGesture.nod), // ECHten
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.tongue), // K, l
    (150, TutorViseme.open), // a
    (240, TutorViseme.tongue), // ss
    (390, TutorViseme.wide), // e
    (650, TutorViseme.closed), // pause
    (810, TutorViseme.rest), // her smile
    (1180, TutorViseme.ee), // j
    (1260, TutorViseme.wide), // e
    (1350, TutorViseme.tongue), // t, z, t
    (1530, TutorViseme.fv), // w
    (1580, TutorViseme.open), // e
    (1690, TutorViseme.ee), // i
    (1730, TutorViseme.tongue), // ß
    (1810, TutorViseme.wide), // i
    (1870, TutorViseme.ee), // ch
    (1950, TutorViseme.fv), // w
    (2030, TutorViseme.round), // o
    (2250, TutorViseme.sh), // s
    (2370, TutorViseme.tongue), // t
    (2420, TutorViseme.wide), // e
    (2600, TutorViseme.tongue), // s, t
    (2840, TutorViseme.closed), // pause
    (3000, TutorViseme.rest), // her smile
    (3340, TutorViseme.tongue), // d
    (3370, TutorViseme.open), // a
    (3440, TutorViseme.tongue), // nn
    (3520, TutorViseme.round), // k, ö
    (3660, TutorViseme.tongue), // nn, en
    (3800, TutorViseme.ee), // i
    (3870, TutorViseme.open), // r
    (3920, TutorViseme.wide), // g, e
    (4110, TutorViseme.tongue), // n
    (4170, TutorViseme.wide), // e
    (4250, TutorViseme.tongue), // g, l
    (4340, TutorViseme.open), // e
    (4430, TutorViseme.ee), // i, ch
    (4540, TutorViseme.bmp), // m
    (4590, TutorViseme.wide), // i
    (4650, TutorViseme.tongue), // t
    (4760, TutorViseme.wide), // e
    (4850, TutorViseme.ee), // ch
    (4930, TutorViseme.tongue), // t, en, S
    (5150, TutorViseme.wide), // ä
    (5240, TutorViseme.tongue), // tz, en, l
    (5530, TutorViseme.round), // o
    (5650, TutorViseme.tongue), // s, l
    (5900, TutorViseme.wide), // e, g
    (5980, TutorViseme.tongue), // en
    (6170, TutorViseme.wide), // her smile
  ]),
);

/// "Stark… jetzt weiß ich, wo du stehst. Dann können wir gerne loslegen – mit noch mehr Fluss in deinen Gesprächen!" (7.18 s)
const _closingB1 = OnboardingLine(
  text:
      'Stark… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
      'gerne loslegen\u00A0– mit\u00A0noch mehr Fluss in\u00A0deinen '
      'Gesprächen!',
  clip: 'audio/emma/onboarding/closing_b1.wav',
  clearAt: 480,
  end: 7110,
  face: [
    FaceCue(2680, gesture: TutorGesture.blink), // the "." pause
    FaceCue(4840, gesture: TutorGesture.blink), // the dash
    FaceCue(5735, gesture: TutorGesture.nod), // FLUSS
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.sh), // S
    (160, TutorViseme.tongue), // t
    (210, TutorViseme.open), // a, r, k
    (500, TutorViseme.closed), // pause
    (660, TutorViseme.rest), // her smile
    (940, TutorViseme.ee), // j
    (1030, TutorViseme.wide), // e
    (1080, TutorViseme.tongue), // t, z, t
    (1270, TutorViseme.fv), // w
    (1320, TutorViseme.open), // e
    (1420, TutorViseme.ee), // i
    (1480, TutorViseme.tongue), // ß
    (1560, TutorViseme.wide), // i
    (1700, TutorViseme.ee), // ch
    (1820, TutorViseme.fv), // w
    (1870, TutorViseme.round), // o
    (2090, TutorViseme.sh), // s
    (2190, TutorViseme.tongue), // t
    (2240, TutorViseme.wide), // e
    (2380, TutorViseme.tongue), // s, t
    (2590, TutorViseme.closed), // pause
    (2750, TutorViseme.rest), // her smile
    (3110, TutorViseme.open), // a
    (3200, TutorViseme.tongue), // nn
    (3320, TutorViseme.round), // k, ö
    (3440, TutorViseme.tongue), // nn, en
    (3620, TutorViseme.ee), // i
    (3720, TutorViseme.open), // r
    (3760, TutorViseme.wide), // g, e
    (3920, TutorViseme.tongue), // n
    (3970, TutorViseme.wide), // e
    (4010, TutorViseme.tongue), // l
    (4110, TutorViseme.round), // o
    (4220, TutorViseme.tongue), // s, l
    (4420, TutorViseme.wide), // e, g
    (4550, TutorViseme.tongue), // en
    (4680, TutorViseme.closed), // the "–" pause
    (5010, TutorViseme.bmp), // m
    (5060, TutorViseme.wide), // i
    (5120, TutorViseme.tongue), // t, n
    (5310, TutorViseme.round), // o, ch
    (5490, TutorViseme.bmp), // m
    (5550, TutorViseme.wide), // e
    (5680, TutorViseme.fv), // F
    (5770, TutorViseme.tongue), // l
    (5830, TutorViseme.round), // u
    (5900, TutorViseme.tongue), // ss
    (6040, TutorViseme.wide), // i
    (6130, TutorViseme.tongue), // n, d
    (6260, TutorViseme.open), // e
    (6380, TutorViseme.tongue), // n, en
    (6530, TutorViseme.wide), // G, e
    (6610, TutorViseme.sh), // s
    (6680, TutorViseme.bmp), // p
    (6720, TutorViseme.wide), // r, ä
    (6890, TutorViseme.ee), // ch
    (7020, TutorViseme.tongue), // n
    (7110, TutorViseme.wide),
  ]),
);

/// "Sehr gut… jetzt weiß ich, wo du stehst. Dann können wir gerne loslegen und an Ausdruck, Tempo und Nuancen feilen!" (7.46 s)
const _closingB2 = OnboardingLine(
  text:
      'Sehr gut… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
      'gerne loslegen und an\u00A0Ausdruck, Tempo und\u00A0Nuancen '
      'feilen!',
  clip: 'audio/emma/onboarding/closing_b2.wav',
  clearAt: 640,
  end: 7400,
  face: [
    FaceCue(2860, gesture: TutorGesture.blink), // the "." pause
    FaceCue(5855, gesture: TutorGesture.nod), // TEMpo
  ],
  mouth: VisemeTrack([
    (40, TutorViseme.tongue), // S
    (170, TutorViseme.wide), // e
    (300, TutorViseme.open), // r
    (380, TutorViseme.round), // g, u
    (510, TutorViseme.tongue), // t
    (660, TutorViseme.closed), // the "…" pause
    (820, TutorViseme.rest), // her smile
    (1190, TutorViseme.ee), // j
    (1310, TutorViseme.wide), // e
    (1380, TutorViseme.tongue), // t, z, t
    (1580, TutorViseme.fv), // w
    (1650, TutorViseme.open), // e
    (1770, TutorViseme.ee), // i
    (1820, TutorViseme.tongue), // ß
    (1910, TutorViseme.wide), // i
    (2000, TutorViseme.ee), // ch
    (2130, TutorViseme.fv), // w
    (2170, TutorViseme.round), // o
    (2310, TutorViseme.sh), // s
    (2410, TutorViseme.tongue), // t
    (2460, TutorViseme.wide), // e
    (2570, TutorViseme.tongue), // s, t
    (2790, TutorViseme.closed), // the "." pause
    (2950, TutorViseme.rest), // her smile
    (3310, TutorViseme.open), // a
    (3410, TutorViseme.tongue), // nn
    (3480, TutorViseme.round), // k, ö
    (3620, TutorViseme.tongue), // nn, en
    (3750, TutorViseme.ee), // i
    (3810, TutorViseme.open), // r
    (3850, TutorViseme.wide), // g, e
    (4010, TutorViseme.tongue), // n
    (4040, TutorViseme.wide), // e
    (4090, TutorViseme.tongue), // l
    (4240, TutorViseme.round), // o
    (4290, TutorViseme.tongue), // s, l
    (4510, TutorViseme.wide), // e, g
    (4590, TutorViseme.tongue), // en
    (4840, TutorViseme.round), // u
    (4910, TutorViseme.tongue), // n, d
    (4980, TutorViseme.open), // a
    (5050, TutorViseme.tongue), // n
    (5180, TutorViseme.open), // A
    (5250, TutorViseme.round), // u
    (5330, TutorViseme.tongue), // s, d
    (5500, TutorViseme.round), // r, u, ck
    (5710, TutorViseme.closed), // pause
    (5890, TutorViseme.tongue), // T
    (5950, TutorViseme.wide), // e
    (6030, TutorViseme.bmp), // m, p
    (6160, TutorViseme.round), // o, u
    (6390, TutorViseme.tongue), // n, d, N
    (6560, TutorViseme.round), // u
    (6620, TutorViseme.open), // an
    (6770, TutorViseme.tongue), // c, en
    (6970, TutorViseme.fv), // f
    (7070, TutorViseme.open), // e
    (7170, TutorViseme.ee), // i
    (7300, TutorViseme.tongue), // l, en
    (7400, TutorViseme.wide), // her smile
  ]),
);

/// "Beeindruckend… jetzt weiß ich, wo du stehst. Dann können wir gerne loslegen – auf Augenhöhe und bis ins Detail!" (7.16 s)
const _closingC1 = OnboardingLine(
  text:
      'Beeindruckend… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können '
      'wir gerne loslegen\u00A0– auf\u00A0Augenhöhe und bis '
      'ins\u00A0Detail!',
  clip: 'audio/emma/onboarding/closing_c1.wav',
  clearAt: 840,
  end: 7090,
  face: [
    FaceCue(0, mood: TutorMood.proud),
    FaceCue(4750, gesture: TutorGesture.blink), // the dash
  ],
  mouth: VisemeTrack([
    (40, TutorViseme.wide), // e
    (100, TutorViseme.open), // e
    (220, TutorViseme.ee), // i
    (270, TutorViseme.tongue), // n, d
    (380, TutorViseme.round), // r, u, ck
    (630, TutorViseme.tongue), // n, d
    (860, TutorViseme.closed), // pause
    (1020, TutorViseme.rest), // her smile
    (1320, TutorViseme.ee), // j
    (1380, TutorViseme.wide), // e
    (1440, TutorViseme.tongue), // t, z, t
    (1630, TutorViseme.open), // e
    (1740, TutorViseme.ee), // i
    (1780, TutorViseme.tongue), // ß
    (1860, TutorViseme.wide), // i
    (1930, TutorViseme.ee), // ch
    (1990, TutorViseme.fv), // w
    (2100, TutorViseme.round), // o
    (2340, TutorViseme.sh), // s
    (2430, TutorViseme.tongue), // t
    (2490, TutorViseme.wide), // e
    (2650, TutorViseme.tongue), // s, t
    (2840, TutorViseme.closed), // pause
    (3000, TutorViseme.rest), // her smile
    (3350, TutorViseme.tongue), // d
    (3390, TutorViseme.open), // a
    (3460, TutorViseme.tongue), // nn
    (3570, TutorViseme.round), // k, ö
    (3670, TutorViseme.tongue), // nn, en
    (3800, TutorViseme.ee), // i
    (3890, TutorViseme.open), // r
    (3940, TutorViseme.wide), // g, e
    (4060, TutorViseme.tongue), // n
    (4100, TutorViseme.wide), // e
    (4150, TutorViseme.tongue), // l
    (4270, TutorViseme.round), // o
    (4330, TutorViseme.tongue), // s, l
    (4520, TutorViseme.wide), // e, g
    (4580, TutorViseme.tongue), // en
    (4710, TutorViseme.closed), // the "–" pause
    (5110, TutorViseme.open), // a
    (5180, TutorViseme.round), // u
    (5210, TutorViseme.fv), // f
    (5340, TutorViseme.open), // a
    (5460, TutorViseme.round), // u, g
    (5580, TutorViseme.tongue), // en
    (5670, TutorViseme.round), // h, ö
    (5900, TutorViseme.wide), // e
    (5960, TutorViseme.round), // u
    (6070, TutorViseme.tongue), // n, d
    (6240, TutorViseme.bmp), // b
    (6270, TutorViseme.wide), // i
    (6330, TutorViseme.tongue), // s
    (6410, TutorViseme.wide), // i
    (6500, TutorViseme.tongue), // n, s, D
    (6720, TutorViseme.wide), // e
    (6770, TutorViseme.tongue), // t
    (6900, TutorViseme.open), // a
    (7010, TutorViseme.ee), // i, l
    (7090, TutorViseme.wide), // her smile
  ]),
);
