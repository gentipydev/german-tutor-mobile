// Made by tools/timing/make_emma.py of the tutors session from the forced
// alignment of her takes (record_greetings.py --tutor emma), Nico's moments
// moved onto the same words. A re-take needs its line made again;
// the line tests fail until it fits.
import 'package:flutter/painting.dart';

import '../../learner/learner_profile.dart';
import '../../live/viseme_track.dart';
import '../../screens/onboarding_lines.dart';
import '../../widgets/tutor_character.dart';
import '../tutor_lines.dart';

/// What Emma says in the placement check.
const emmaPlacement = PlacementScript(
  offer: _offer,
  intro: _intro,
  decline: _decline,
  results: {
    CefrLevel.a0: _resultA0,
    CefrLevel.a1: _resultA1,
    CefrLevel.a2: _resultA2,
    CefrLevel.b1: _resultB1,
    CefrLevel.b2: _resultB2,
  },
  same: _same,
  higher: _higher,
  lower: _lower,
  prompts: {
    'p_kaffee': _pKaffee,
    'p_drei': _pDrei,
    'p_hund': _pHund,
    'p_banane': _pBanane,
    'p_schluessel': _pSchluessel,
    'p_zug': _pZug,
    't_hallo': _tHallo,
    't_woher': _tWoher,
    't_trinken': _tTrinken,
    't_wochenende': _tWochenende,
    't_helfen': _tHelfen,
    't_warum': _tWarum,
    't_lust': _tLust,
    't_ausgefallen': _tAusgefallen,
  },
  gapPrompts: [_sFehlt, _sPasst, _sHier],
  buildPrompts: [_sBau, _sJetzt],
  right: [_rGenau, _rRichtig, _rKlasse, _rStimmt, _rPerfekt, _rSehrGut],
  wrong: [_wNichtGanz, _wKnifflig, _wWeiter],
  unsure: [_uMachtNichts, _uAllesGut],
  harder: _mKniffliger,
  last: _mLetzte,
  done: _mFertig,
);

/// "Eine Sache noch: Lust auf ein kleines Spiel? In zwei Minuten kann ich dein Deutsch noch besser einschätzen." (6.33 s)
const _offer = OnboardingLine(
  text: 'Eine Sache noch: Lust auf ein kleines Spiel? In\u00A0zwei Minuten kann ich dein Deutsch noch besser einschätzen.',
  hint: 'One more thing: fancy a little game? In two minutes I can judge your German even better.',
  clip: 'audio/emma/placement/offer.wav',
  chipsAt: 5708,
  end: 6240,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(880, gesture: TutorGesture.blink),
    FaceCue(2363, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.open), // e
    (150, TutorViseme.tongue), // n
    (360, TutorViseme.open), // a, ch
    (520, TutorViseme.wide), // e
    (560, TutorViseme.tongue), // n
    (640, TutorViseme.round), // o, ch
    (820, TutorViseme.closed), // pause
    (980, TutorViseme.rest), // her smile
    (1340, TutorViseme.tongue), // l
    (1400, TutorViseme.round), // u
    (1480, TutorViseme.tongue), // s, t
    (1620, TutorViseme.open), // a
    (1690, TutorViseme.round), // u
    (1720, TutorViseme.fv), // f
    (1770, TutorViseme.open), // e
    (1870, TutorViseme.tongue), // n, k, l
    (2040, TutorViseme.open), // e
    (2150, TutorViseme.tongue), // n
    (2300, TutorViseme.sh), // s
    (2390, TutorViseme.bmp), // p
    (2470, TutorViseme.ee), // ie
    (2540, TutorViseme.tongue), // l
    (2690, TutorViseme.closed), // pause
    (3040, TutorViseme.ee), // i
    (3090, TutorViseme.tongue), // n, z
    (3310, TutorViseme.fv), // w
    (3350, TutorViseme.open), // e
    (3460, TutorViseme.bmp), // m
    (3600, TutorViseme.tongue), // n
    (3670, TutorViseme.round), // u
    (3810, TutorViseme.tongue), // t
    (4100, TutorViseme.open), // k, a
    (4290, TutorViseme.tongue), // nn
    (4350, TutorViseme.wide), // i
    (4430, TutorViseme.ee), // ch
    (4490, TutorViseme.tongue), // d
    (4540, TutorViseme.open), // e
    (4620, TutorViseme.wide), // i
    (4650, TutorViseme.tongue), // n, d
    (4770, TutorViseme.round), // eu
    (4940, TutorViseme.tongue), // t
    (4980, TutorViseme.sh), // sch
    (5090, TutorViseme.tongue), // n
    (5120, TutorViseme.round), // o, ch
    (5240, TutorViseme.bmp), // b
    (5360, TutorViseme.wide), // e
    (5440, TutorViseme.tongue), // ss
    (5540, TutorViseme.open), // e, r, e
    (5720, TutorViseme.wide), // i
    (5800, TutorViseme.tongue), // n
    (5850, TutorViseme.sh), // sch
    (5950, TutorViseme.wide), // ä
    (6020, TutorViseme.tongue), // t, z
    (6190, TutorViseme.wide), // e
  ]),
);

/// "Prima! Ich frage, du tippst… ganz ohne Druck!" (3.27 s)
const _intro = OnboardingLine(
  text: 'Prima! Ich frage, du tippst… ganz ohne Druck!',
  hint: 'Great! I ask, you tap… no pressure at all!',
  clip: 'audio/emma/placement/intro.wav',
  end: 3110,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(490, gesture: TutorGesture.blink),
    FaceCue(2986, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (40, TutorViseme.open), // r
    (120, TutorViseme.ee), // i
    (220, TutorViseme.bmp), // m
    (290, TutorViseme.open), // a
    (430, TutorViseme.closed), // pause
    (720, TutorViseme.wide), // i
    (810, TutorViseme.ee), // ch
    (900, TutorViseme.fv), // f
    (950, TutorViseme.open), // r, a
    (1160, TutorViseme.wide), // g, e
    (1380, TutorViseme.tongue), // d
    (1460, TutorViseme.round), // u
    (1550, TutorViseme.tongue), // t
    (1710, TutorViseme.wide), // i
    (1760, TutorViseme.bmp), // pp
    (1850, TutorViseme.tongue), // s, t
    (2030, TutorViseme.closed), // pause
    (2190, TutorViseme.rest), // her smile
    (2560, TutorViseme.open), // g, a
    (2670, TutorViseme.tongue), // n, z
    (2760, TutorViseme.round), // o
    (2850, TutorViseme.tongue), // n
    (2910, TutorViseme.wide), // e
    (2990, TutorViseme.open), // r
    (3070, TutorViseme.round), // u, ck
    (3110, TutorViseme.wide), // her smile
  ]),
);

/// "Kein Problem! Dann legen wir direkt los." (3.28 s)
const _decline = OnboardingLine(
  text: 'Kein Problem! Dann legen wir direkt los.',
  hint: 'No problem! Let\'s get started right away.',
  clip: 'audio/emma/placement/decline.wav',
  end: 3220,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(2356, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.open), // k, e
    (190, TutorViseme.wide), // i
    (230, TutorViseme.tongue), // n
    (380, TutorViseme.bmp), // p
    (410, TutorViseme.open), // r
    (510, TutorViseme.round), // o
    (550, TutorViseme.bmp), // b
    (610, TutorViseme.tongue), // l
    (770, TutorViseme.wide), // e
    (800, TutorViseme.bmp), // m
    (970, TutorViseme.closed), // pause
    (1130, TutorViseme.rest), // her smile
    (1490, TutorViseme.open), // a
    (1610, TutorViseme.tongue), // nn, l
    (1900, TutorViseme.wide), // e, g, e
    (2020, TutorViseme.tongue), // n
    (2130, TutorViseme.fv), // w
    (2190, TutorViseme.ee), // i
    (2290, TutorViseme.open), // r
    (2350, TutorViseme.tongue), // d
    (2390, TutorViseme.ee), // i
    (2500, TutorViseme.open), // r
    (2550, TutorViseme.wide), // e
    (2630, TutorViseme.tongue), // k, t, l
    (2930, TutorViseme.round), // o
    (3030, TutorViseme.tongue), // s
    (3220, TutorViseme.wide), // her smile
  ]),
);

/// "Du fängst gerade erst an… genau dafür bin ich da. Wir lernen alles Schritt für Schritt!" (5.50 s)
const _resultA0 = OnboardingLine(
  text: 'Du fängst gerade erst an… genau dafür bin ich da. Wir lernen alles Schritt für Schritt!',
  hint: 'You\'re just starting out… that\'s exactly what I\'m here for. We\'ll learn it all step by step!',
  clip: 'audio/emma/placement/result_a0.wav',
  end: 5410,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(1440, gesture: TutorGesture.blink),
    FaceCue(4397, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (40, TutorViseme.tongue), // d
    (80, TutorViseme.round), // u
    (150, TutorViseme.fv), // f
    (240, TutorViseme.wide), // ä
    (290, TutorViseme.tongue), // n, g, s, t
    (480, TutorViseme.wide), // g, e
    (630, TutorViseme.open), // r, a
    (760, TutorViseme.wide), // e, e
    (980, TutorViseme.tongue), // s, t
    (1130, TutorViseme.open), // a
    (1240, TutorViseme.tongue), // n
    (1380, TutorViseme.closed), // pause
    (1780, TutorViseme.wide), // g, e
    (1860, TutorViseme.tongue), // n
    (1940, TutorViseme.open), // a
    (2040, TutorViseme.round), // u
    (2180, TutorViseme.open), // a
    (2340, TutorViseme.fv), // f
    (2440, TutorViseme.round), // ü
    (2530, TutorViseme.open), // r
    (2550, TutorViseme.bmp), // b
    (2590, TutorViseme.ee), // i
    (2650, TutorViseme.tongue), // n
    (2770, TutorViseme.ee), // ch
    (2830, TutorViseme.tongue), // d
    (2890, TutorViseme.open), // a
    (3100, TutorViseme.closed), // pause
    (3410, TutorViseme.fv), // w
    (3490, TutorViseme.ee), // i
    (3600, TutorViseme.tongue), // l
    (3700, TutorViseme.wide), // e
    (3810, TutorViseme.tongue), // n
    (3860, TutorViseme.wide), // e
    (3910, TutorViseme.tongue), // n
    (4030, TutorViseme.open), // a
    (4120, TutorViseme.tongue), // ll
    (4190, TutorViseme.wide), // e
    (4250, TutorViseme.tongue), // s
    (4370, TutorViseme.sh), // sch
    (4460, TutorViseme.open), // r
    (4510, TutorViseme.wide), // i
    (4610, TutorViseme.tongue), // tt
    (4750, TutorViseme.fv), // f
    (4890, TutorViseme.round), // ü
    (5010, TutorViseme.sh), // sch
    (5130, TutorViseme.open), // r
    (5190, TutorViseme.wide), // i
    (5260, TutorViseme.tongue), // tt
    (5410, TutorViseme.wide), // her smile
  ]),
);

/// "Ich schätze: ungefähr A1. Die Grundlagen sitzen schon!" (4.66 s)
const _resultA1 = OnboardingLine(
  text: 'Ich schätze: ungefähr A1. Die Grundlagen sitzen schon!',
  hint: 'My guess: about A1. The basics are already there!',
  clip: 'audio/emma/placement/result_a1.wav',
  end: 4610,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(2432, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.wide), // i
    (160, TutorViseme.ee), // ch
    (380, TutorViseme.sh), // sch
    (500, TutorViseme.wide), // ä
    (560, TutorViseme.tongue), // t, z
    (750, TutorViseme.wide), // e
    (950, TutorViseme.closed), // pause
    (1110, TutorViseme.rest), // her smile
    (1380, TutorViseme.round), // u
    (1450, TutorViseme.tongue), // n
    (1560, TutorViseme.wide), // g, e
    (1640, TutorViseme.fv), // f
    (1740, TutorViseme.wide), // ä
    (1940, TutorViseme.open), // r, a, e
    (2450, TutorViseme.wide), // i
    (2520, TutorViseme.tongue), // n, s
    (2840, TutorViseme.closed), // pause
    (3190, TutorViseme.tongue), // d
    (3220, TutorViseme.ee), // ie
    (3280, TutorViseme.open), // g, r
    (3360, TutorViseme.round), // u
    (3480, TutorViseme.tongue), // n, d, l
    (3680, TutorViseme.open), // a
    (3770, TutorViseme.wide), // g, e
    (3820, TutorViseme.tongue), // n, s
    (3990, TutorViseme.wide), // i
    (4080, TutorViseme.tongue), // t, z
    (4300, TutorViseme.sh), // sch
    (4390, TutorViseme.round), // o
    (4520, TutorViseme.tongue), // n
    (4610, TutorViseme.wide), // her smile
  ]),
);

/// "Ich schätze: ungefähr A2. Einfache Gespräche klappen schon richtig gut!" (5.34 s)
const _resultA2 = OnboardingLine(
  text:
      'Ich schätze: ungefähr A2. Einfache Gespräche klappen schon richtig gut!',
  hint: 'My guess: about A2. Simple conversations already go really well!',
  clip: 'audio/emma/placement/result_a2.wav',
  end: 5260,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(2208, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (70, TutorViseme.wide), // i
    (130, TutorViseme.ee), // ch
    (230, TutorViseme.sh), // sch
    (270, TutorViseme.wide), // ä
    (360, TutorViseme.tongue), // t, z
    (520, TutorViseme.wide), // e
    (770, TutorViseme.closed), // pause
    (930, TutorViseme.rest), // her smile
    (1300, TutorViseme.round), // u
    (1370, TutorViseme.tongue), // n
    (1450, TutorViseme.wide), // g, e
    (1520, TutorViseme.fv), // f
    (1630, TutorViseme.wide), // ä
    (1820, TutorViseme.open), // r, a
    (2130, TutorViseme.tongue), // z
    (2260, TutorViseme.fv), // w
    (2310, TutorViseme.open), // e
    (2480, TutorViseme.wide), // i
    (2550, TutorViseme.closed), // pause
    (2930, TutorViseme.open), // e
    (3010, TutorViseme.wide), // i
    (3060, TutorViseme.tongue), // n
    (3110, TutorViseme.fv), // f
    (3190, TutorViseme.open), // a, ch
    (3290, TutorViseme.wide), // e, g, e
    (3440, TutorViseme.tongue), // s
    (3470, TutorViseme.bmp), // p
    (3550, TutorViseme.open), // r
    (3610, TutorViseme.wide), // ä
    (3720, TutorViseme.ee), // ch
    (3810, TutorViseme.wide), // e
    (3890, TutorViseme.tongue), // k, l
    (4050, TutorViseme.open), // a
    (4110, TutorViseme.bmp), // pp
    (4210, TutorViseme.tongue), // n
    (4290, TutorViseme.sh), // sch
    (4370, TutorViseme.round), // o
    (4460, TutorViseme.tongue), // n
    (4540, TutorViseme.open), // r
    (4590, TutorViseme.wide), // i
    (4680, TutorViseme.ee), // ch
    (4790, TutorViseme.tongue), // t
    (4820, TutorViseme.ee), // i, g
    (4980, TutorViseme.round), // g, u
    (5150, TutorViseme.tongue), // t
    (5260, TutorViseme.wide), // her smile
  ]),
);

/// "Ich schätze: ungefähr B1. Im Alltag kommst du schon gut zurecht!" (4.79 s)
const _resultB1 = OnboardingLine(
  text: 'Ich schätze: ungefähr B1. Im\u00A0Alltag kommst du schon gut zurecht!',
  hint: 'My guess: about B1. You already get along well in everyday life!',
  clip: 'audio/emma/placement/result_b1.wav',
  end: 4680,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(1984, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.wide), // i
    (130, TutorViseme.ee), // ch
    (160, TutorViseme.sh), // sch
    (280, TutorViseme.wide), // ä
    (360, TutorViseme.tongue), // t, z
    (520, TutorViseme.wide), // e
    (800, TutorViseme.closed), // pause
    (1200, TutorViseme.round), // u
    (1260, TutorViseme.tongue), // n
    (1350, TutorViseme.wide), // g, e
    (1420, TutorViseme.fv), // f
    (1540, TutorViseme.wide), // ä
    (1680, TutorViseme.open), // r
    (1780, TutorViseme.wide), // b
    (1880, TutorViseme.open), // e
    (2080, TutorViseme.tongue), // n, s
    (2340, TutorViseme.closed), // pause
    (2710, TutorViseme.ee), // i
    (2760, TutorViseme.bmp), // m
    (2810, TutorViseme.open), // a
    (2980, TutorViseme.tongue), // ll, t
    (3090, TutorViseme.open), // a, g
    (3280, TutorViseme.round), // k, o
    (3420, TutorViseme.bmp), // mm
    (3480, TutorViseme.tongue), // s, t, d
    (3600, TutorViseme.round), // u
    (3670, TutorViseme.sh), // sch
    (3760, TutorViseme.round), // o
    (3890, TutorViseme.tongue), // n
    (4020, TutorViseme.round), // g, u
    (4170, TutorViseme.tongue), // t, z
    (4310, TutorViseme.round), // u
    (4360, TutorViseme.open), // r
    (4410, TutorViseme.wide), // e
    (4500, TutorViseme.ee), // ch
    (4590, TutorViseme.tongue), // t
    (4680, TutorViseme.wide), // her smile
  ]),
);

/// "Wow… ich schätze sogar B2!" (2.54 s)
const _resultB2 = OnboardingLine(
  text: 'Wow… ich schätze sogar B2!',
  hint: 'Wow… my guess is even B2!',
  clip: 'audio/emma/placement/result_b2.wav',
  end: 2460,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(121, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.round), // w
    (140, TutorViseme.open), // o
    (460, TutorViseme.round), // w
    (540, TutorViseme.closed), // pause
    (700, TutorViseme.rest), // her smile
    (1060, TutorViseme.wide), // i
    (1130, TutorViseme.sh), // sch
    (1240, TutorViseme.wide), // ä
    (1320, TutorViseme.tongue), // t, z
    (1410, TutorViseme.wide), // e
    (1470, TutorViseme.tongue), // s
    (1520, TutorViseme.round), // o
    (1600, TutorViseme.open), // g, a, r
    (1870, TutorViseme.wide), // b
    (2040, TutorViseme.tongue), // z
    (2150, TutorViseme.fv), // w
    (2190, TutorViseme.open), // e
    (2340, TutorViseme.wide), // i
  ]),
);

/// "Das passt genau zu deiner Einschätzung!" (2.65 s)
const _same = OnboardingLine(
  text: 'Das passt genau zu deiner Einschätzung!',
  hint: 'That\'s exactly what you told me!',
  clip: 'audio/emma/placement/same.wav',
  end: 2600,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(845, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (40, TutorViseme.open), // a
    (190, TutorViseme.tongue), // s
    (320, TutorViseme.bmp), // p
    (430, TutorViseme.open), // a
    (580, TutorViseme.tongue), // ss, t
    (820, TutorViseme.wide), // g, e
    (980, TutorViseme.tongue), // n
    (1110, TutorViseme.open), // a
    (1260, TutorViseme.round), // u
    (1510, TutorViseme.tongue), // z
    (1610, TutorViseme.round), // u
    (1730, TutorViseme.open), // e
    (1830, TutorViseme.wide), // i
    (1860, TutorViseme.tongue), // n
    (1900, TutorViseme.open), // e, r, e
    (2100, TutorViseme.wide), // i
    (2130, TutorViseme.tongue), // n
    (2170, TutorViseme.sh), // sch
    (2250, TutorViseme.wide), // ä
    (2310, TutorViseme.tongue), // t, z
    (2420, TutorViseme.round), // u
    (2510, TutorViseme.tongue), // n, g
    (2600, TutorViseme.wide), // her smile
  ]),
);

/// "Du kannst mehr, als du denkst! Das behalte ich im Hinterkopf." (4.02 s)
const _higher = OnboardingLine(
  text: 'Du kannst mehr, als du denkst! Das behalte ich im\u00A0Hinterkopf.',
  hint: 'You know more than you think! I\'ll keep that in mind.',
  clip: 'audio/emma/placement/higher.wav',
  end: 3860,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(583, gesture: TutorGesture.browFlash),
    FaceCue(1770, gesture: TutorGesture.blink),
  ],
  mouth: VisemeTrack([
    (40, TutorViseme.round), // u
    (140, TutorViseme.open), // k, a
    (260, TutorViseme.tongue), // nn, s, t
    (540, TutorViseme.bmp), // m
    (700, TutorViseme.wide), // e
    (800, TutorViseme.open), // r, a
    (910, TutorViseme.tongue), // l, s, d
    (1150, TutorViseme.round), // u
    (1270, TutorViseme.wide), // e
    (1380, TutorViseme.tongue), // n, k, s, t
    (1710, TutorViseme.closed), // pause
    (1870, TutorViseme.rest), // her smile
    (2230, TutorViseme.open), // a
    (2320, TutorViseme.tongue), // s
    (2390, TutorViseme.bmp), // b
    (2460, TutorViseme.wide), // e
    (2530, TutorViseme.open), // a
    (2690, TutorViseme.tongue), // l, t
    (2830, TutorViseme.wide), // e, i
    (3100, TutorViseme.ee), // ch, i
    (3280, TutorViseme.bmp), // m
    (3360, TutorViseme.wide), // h, i
    (3410, TutorViseme.tongue), // n, t
    (3560, TutorViseme.wide), // e
    (3640, TutorViseme.round), // k, o
    (3780, TutorViseme.bmp), // p
    (3860, TutorViseme.wide), // her smile
  ]),
);

/// "Ganz entspannt… das behalte ich im Hinterkopf." (3.15 s)
const _lower = OnboardingLine(
  text: 'Ganz entspannt… das behalte ich im\u00A0Hinterkopf.',
  hint: 'No stress… I\'ll keep that in mind.',
  clip: 'audio/emma/placement/lower.wav',
  end: 2970,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(481, gesture: TutorGesture.nod),
    FaceCue(1180, gesture: TutorGesture.blink),
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.open), // g, a
    (250, TutorViseme.tongue), // n, z
    (460, TutorViseme.wide), // e
    (530, TutorViseme.tongue), // n, t
    (600, TutorViseme.sh), // s
    (680, TutorViseme.bmp), // p
    (730, TutorViseme.open), // a
    (850, TutorViseme.tongue), // nn, t
    (1120, TutorViseme.closed), // pause
    (1280, TutorViseme.rest), // her smile
    (1640, TutorViseme.open), // a
    (1740, TutorViseme.tongue), // s
    (1830, TutorViseme.bmp), // b
    (1900, TutorViseme.wide), // e
    (1980, TutorViseme.open), // a
    (2090, TutorViseme.tongue), // l, t
    (2210, TutorViseme.wide), // e, i
    (2300, TutorViseme.ee), // ch, i
    (2400, TutorViseme.bmp), // m
    (2460, TutorViseme.wide), // h, i
    (2530, TutorViseme.tongue), // n, t
    (2670, TutorViseme.wide), // e
    (2750, TutorViseme.round), // k, o
    (2890, TutorViseme.bmp), // p
    (2960, TutorViseme.fv), // f
    (2970, TutorViseme.wide), // her smile
  ]),
);

/// "Wo ist der Kaffee?" (1.63 s)
const _pKaffee = OnboardingLine(
  text: 'Wo ist der Kaffee?',
  clip: 'audio/emma/placement/p_kaffee.wav',
  end: 1560,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(1045, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.fv), // w
    (160, TutorViseme.round), // o
    (420, TutorViseme.wide), // i
    (460, TutorViseme.tongue), // s, t, d
    (710, TutorViseme.open), // e, r, k, a
    (1250, TutorViseme.fv), // ff
    (1390, TutorViseme.wide), // ee
    (1560, TutorViseme.closed), // lips shut
  ]),
);

/// "Zeig mir die Drei!" (1.30 s)
const _pDrei = OnboardingLine(
  text: 'Zeig mir die Drei!',
  clip: 'audio/emma/placement/p_drei.wav',
  end: 1240,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(803, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (40, TutorViseme.tongue), // z
    (150, TutorViseme.open), // e
    (280, TutorViseme.wide), // i, g
    (410, TutorViseme.bmp), // m
    (490, TutorViseme.ee), // i
    (570, TutorViseme.open), // r
    (610, TutorViseme.tongue), // d
    (640, TutorViseme.ee), // ie
    (730, TutorViseme.tongue), // d
    (840, TutorViseme.open), // r, e
    (1080, TutorViseme.wide), // i
  ]),
);

/// "Wo ist der Hund?" (1.25 s)
const _pHund = OnboardingLine(
  text: 'Wo ist der Hund?',
  clip: 'audio/emma/placement/p_hund.wav',
  end: 1190,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(830, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (70, TutorViseme.fv), // w
    (140, TutorViseme.round), // o
    (280, TutorViseme.wide), // i
    (350, TutorViseme.tongue), // s, t, d
    (610, TutorViseme.open), // e, r
    (860, TutorViseme.round), // h, u
    (990, TutorViseme.tongue), // n, d
    (1190, TutorViseme.closed), // lips shut
  ]),
);

/// "Wo ist die Banane?" (1.59 s)
const _pBanane = OnboardingLine(
  text: 'Wo ist die Banane?',
  clip: 'audio/emma/placement/p_banane.wav',
  end: 1500,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(805, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.fv), // w
    (140, TutorViseme.round), // o
    (370, TutorViseme.wide), // i
    (410, TutorViseme.tongue), // s, t, d
    (620, TutorViseme.ee), // ie
    (790, TutorViseme.bmp), // b
    (830, TutorViseme.open), // a
    (940, TutorViseme.tongue), // n
    (1070, TutorViseme.open), // a
    (1290, TutorViseme.tongue), // n
    (1360, TutorViseme.wide), // e
    (1500, TutorViseme.closed), // lips shut
  ]),
);

/// "Wo ist der Schlüssel?" (1.35 s)
const _pSchluessel = OnboardingLine(
  text: 'Wo ist der Schlüssel?',
  clip: 'audio/emma/placement/p_schluessel.wav',
  end: 1280,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(745, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (70, TutorViseme.fv), // w
    (140, TutorViseme.round), // o
    (390, TutorViseme.tongue), // s, t, d
    (580, TutorViseme.open), // e, r
    (710, TutorViseme.sh), // sch
    (870, TutorViseme.tongue), // l
    (930, TutorViseme.round), // ü
    (1000, TutorViseme.tongue), // ss
    (1130, TutorViseme.wide), // e
    (1220, TutorViseme.tongue), // l
    (1280, TutorViseme.closed), // lips shut
  ]),
);

/// "Wo ist der Zug?" (1.35 s)
const _pZug = OnboardingLine(
  text: 'Wo ist der Zug?',
  clip: 'audio/emma/placement/p_zug.wav',
  end: 1230,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(909, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.fv), // w
    (190, TutorViseme.round), // o
    (420, TutorViseme.wide), // i
    (480, TutorViseme.tongue), // s, t, d
    (670, TutorViseme.open), // e, r
    (850, TutorViseme.tongue), // z
    (980, TutorViseme.round), // u, g
    (1230, TutorViseme.closed), // lips shut
  ]),
);

/// "Hallo! Wie geht's dir?" (1.71 s)
const _tHallo = OnboardingLine(
  text: 'Hallo! Wie geht\'s dir?',
  clip: 'audio/emma/placement/t_hallo.wav',
  chipsAt: 1430,
  askAt: 980,
  end: 1650,
  face: [FaceCue(0, mood: TutorMood.attentive)],
  mouth: VisemeTrack([
    (80, TutorViseme.open), // h, a
    (200, TutorViseme.tongue), // ll
    (420, TutorViseme.round), // o
    (600, TutorViseme.closed), // pause
    (850, TutorViseme.fv), // w
    (910, TutorViseme.ee), // ie
    (1060, TutorViseme.wide), // g, e
    (1280, TutorViseme.tongue), // t, s, d
    (1450, TutorViseme.ee), // i
    (1570, TutorViseme.open), // r
    (1650, TutorViseme.closed), // lips shut
  ]),
);

/// "Woher kommst du?" (1.21 s)
const _tWoher = OnboardingLine(
  text: 'Woher kommst du?',
  clip: 'audio/emma/placement/t_woher.wav',
  chipsAt: 949,
  askAt: 499,
  end: 1150,
  face: [FaceCue(0, mood: TutorMood.attentive)],
  mouth: VisemeTrack([
    (60, TutorViseme.fv), // w
    (160, TutorViseme.round), // o
    (310, TutorViseme.open), // h, e, r
    (540, TutorViseme.round), // k, o
    (720, TutorViseme.bmp), // mm
    (800, TutorViseme.tongue), // s, t, d
    (970, TutorViseme.round), // u
    (1150, TutorViseme.closed), // lips shut
  ]),
);

/// "Was möchtest du trinken?" (1.59 s)
const _tTrinken = OnboardingLine(
  text: 'Was möchtest du trinken?',
  clip: 'audio/emma/placement/t_trinken.wav',
  chipsAt: 1030,
  askAt: 580,
  end: 1530,
  face: [FaceCue(0, mood: TutorMood.attentive)],
  mouth: VisemeTrack([
    (60, TutorViseme.fv), // w
    (130, TutorViseme.open), // a
    (230, TutorViseme.tongue), // s
    (410, TutorViseme.bmp), // m
    (460, TutorViseme.round), // ö
    (530, TutorViseme.ee), // ch
    (590, TutorViseme.tongue), // t
    (660, TutorViseme.wide), // e
    (700, TutorViseme.tongue), // s, t, d
    (870, TutorViseme.round), // u
    (990, TutorViseme.tongue), // t
    (1150, TutorViseme.wide), // i
    (1240, TutorViseme.tongue), // n
    (1310, TutorViseme.wide), // k, e
    (1420, TutorViseme.tongue), // n
    (1530, TutorViseme.closed), // lips shut
  ]),
);

/// "Was hast du am Wochenende gemacht?" (2.40 s)
const _tWochenende = OnboardingLine(
  text: 'Was hast du am Wochenende gemacht?',
  clip: 'audio/emma/placement/t_wochenende.wav',
  chipsAt: 1818,
  askAt: 1368,
  end: 2320,
  face: [FaceCue(0, mood: TutorMood.attentive)],
  mouth: VisemeTrack([
    (50, TutorViseme.fv), // w
    (130, TutorViseme.open), // a
    (160, TutorViseme.tongue), // s
    (260, TutorViseme.open), // h, a
    (430, TutorViseme.tongue), // s, t, d
    (610, TutorViseme.round), // u
    (830, TutorViseme.open), // a
    (890, TutorViseme.bmp), // m
    (1040, TutorViseme.fv), // w
    (1140, TutorViseme.round), // o, ch
    (1340, TutorViseme.tongue), // n
    (1440, TutorViseme.wide), // e
    (1540, TutorViseme.tongue), // n, d
    (1700, TutorViseme.wide), // e, g, e
    (1870, TutorViseme.bmp), // m
    (1980, TutorViseme.open), // a, ch
    (2190, TutorViseme.tongue), // t
    (2320, TutorViseme.closed), // lips shut
  ]),
);

/// "Kannst du mir kurz helfen?" (1.75 s)
const _tHelfen = OnboardingLine(
  text: 'Kannst du mir kurz helfen?',
  clip: 'audio/emma/placement/t_helfen.wav',
  chipsAt: 1269,
  askAt: 819,
  end: 1690,
  face: [FaceCue(0, mood: TutorMood.attentive)],
  mouth: VisemeTrack([
    (50, TutorViseme.open), // k, a
    (220, TutorViseme.tongue), // nn, s, t, d
    (460, TutorViseme.round), // u
    (520, TutorViseme.bmp), // m
    (680, TutorViseme.ee), // i
    (770, TutorViseme.open), // r
    (920, TutorViseme.round), // k, u
    (1080, TutorViseme.open), // r
    (1130, TutorViseme.tongue), // z
    (1210, TutorViseme.wide), // h, e
    (1430, TutorViseme.tongue), // l
    (1460, TutorViseme.fv), // f
    (1600, TutorViseme.tongue), // n
    (1690, TutorViseme.closed), // lips shut
  ]),
);

/// "Warum lernst du eigentlich Deutsch?" (2.07 s)
const _tWarum = OnboardingLine(
  text: 'Warum lernst du eigentlich Deutsch?',
  clip: 'audio/emma/placement/t_warum.wav',
  chipsAt: 1527,
  askAt: 1077,
  end: 1990,
  face: [FaceCue(0, mood: TutorMood.attentive)],
  mouth: VisemeTrack([
    (60, TutorViseme.fv), // w
    (130, TutorViseme.open), // a, r
    (350, TutorViseme.round), // u
    (400, TutorViseme.bmp), // m
    (540, TutorViseme.tongue), // l
    (570, TutorViseme.wide), // e
    (700, TutorViseme.tongue), // n, s, t, d
    (900, TutorViseme.round), // u
    (1020, TutorViseme.open), // e
    (1110, TutorViseme.wide), // i, g, e
    (1210, TutorViseme.tongue), // n, t, l
    (1400, TutorViseme.ee), // ch
    (1460, TutorViseme.tongue), // d
    (1550, TutorViseme.round), // eu
    (1760, TutorViseme.tongue), // t
    (1830, TutorViseme.sh), // sch
    (1990, TutorViseme.closed), // lips shut
  ]),
);

/// "Hättest du Lust, am Samstag wandern zu gehen?" (2.60 s)
const _tLust = OnboardingLine(
  text: 'Hättest du Lust, am Samstag wandern zu gehen?',
  clip: 'audio/emma/placement/t_lust.wav',
  chipsAt: 2261,
  askAt: 1811,
  end: 2540,
  face: [FaceCue(0, mood: TutorMood.attentive)],
  mouth: VisemeTrack([
    (20, TutorViseme.wide), // h, ä
    (170, TutorViseme.tongue), // tt
    (220, TutorViseme.wide), // e
    (270, TutorViseme.tongue), // s, t, d
    (410, TutorViseme.round), // u
    (480, TutorViseme.tongue), // l
    (580, TutorViseme.round), // u
    (660, TutorViseme.tongue), // s, t
    (890, TutorViseme.open), // a
    (960, TutorViseme.bmp), // m
    (1070, TutorViseme.tongue), // s
    (1140, TutorViseme.open), // a
    (1210, TutorViseme.bmp), // m
    (1300, TutorViseme.tongue), // s, t
    (1440, TutorViseme.open), // a, g
    (1640, TutorViseme.fv), // w
    (1700, TutorViseme.open), // a
    (1780, TutorViseme.tongue), // n, d
    (1910, TutorViseme.wide), // e
    (1990, TutorViseme.tongue), // n, z
    (2150, TutorViseme.round), // u
    (2220, TutorViseme.wide), // g, e, e
    (2410, TutorViseme.tongue), // n
    (2540, TutorViseme.closed), // lips shut
  ]),
);

/// "Was hättest du gemacht, wenn dein Zug ausgefallen wäre?" (3.21 s)
const _tAusgefallen = OnboardingLine(
  text: 'Was hättest du gemacht, wenn dein Zug ausgefallen wäre?',
  clip: 'audio/emma/placement/t_ausgefallen.wav',
  chipsAt: 2805,
  askAt: 2355,
  end: 3120,
  face: [FaceCue(0, mood: TutorMood.attentive)],
  mouth: VisemeTrack([
    (60, TutorViseme.fv), // w
    (110, TutorViseme.open), // a
    (170, TutorViseme.tongue), // s
    (260, TutorViseme.wide), // h, ä
    (380, TutorViseme.tongue), // tt
    (440, TutorViseme.wide), // e
    (480, TutorViseme.tongue), // s, t, d
    (620, TutorViseme.round), // u
    (690, TutorViseme.wide), // g, e
    (780, TutorViseme.bmp), // m
    (870, TutorViseme.open), // a, ch
    (1090, TutorViseme.tongue), // t
    (1230, TutorViseme.fv), // w
    (1280, TutorViseme.wide), // e
    (1370, TutorViseme.tongue), // nn, d
    (1520, TutorViseme.open), // e
    (1620, TutorViseme.tongue), // n, z
    (1890, TutorViseme.round), // u, g
    (2120, TutorViseme.open), // a
    (2200, TutorViseme.round), // u
    (2290, TutorViseme.tongue), // s
    (2360, TutorViseme.wide), // g, e
    (2470, TutorViseme.fv), // f
    (2560, TutorViseme.open), // a
    (2680, TutorViseme.wide), // e
    (2730, TutorViseme.tongue), // n
    (2830, TutorViseme.wide), // ä
    (2970, TutorViseme.open), // r
    (3040, TutorViseme.wide), // e
    (3120, TutorViseme.closed), // lips shut
  ]),
);

/// "Was fehlt hier?" (0.92 s)
const _sFehlt = OnboardingLine(
  text: 'Was fehlt hier?',
  clip: 'audio/emma/placement/s_fehlt.wav',
  end: 840,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(307, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.open), // a
    (150, TutorViseme.tongue), // s
    (250, TutorViseme.fv), // f
    (350, TutorViseme.wide), // e
    (430, TutorViseme.tongue), // l, t
    (630, TutorViseme.ee), // h, ie
    (790, TutorViseme.open), // r
    (840, TutorViseme.closed), // lips shut
  ]),
);

/// "Welches Wort passt?" (1.29 s)
const _sPasst = OnboardingLine(
  text: 'Welches Wort passt?',
  clip: 'audio/emma/placement/s_passt.wav',
  end: 1230,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(546, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.fv), // w
    (100, TutorViseme.wide), // e
    (190, TutorViseme.tongue), // l
    (260, TutorViseme.ee), // ch
    (330, TutorViseme.wide), // e
    (380, TutorViseme.tongue), // s
    (490, TutorViseme.fv), // w
    (560, TutorViseme.round), // o
    (720, TutorViseme.tongue), // t
    (830, TutorViseme.bmp), // p
    (870, TutorViseme.open), // a
    (1030, TutorViseme.tongue), // ss, t
    (1230, TutorViseme.closed), // lips shut
  ]),
);

/// "Und hier?" (0.66 s)
const _sHier = OnboardingLine(
  text: 'Und hier?',
  clip: 'audio/emma/placement/s_hier.wav',
  end: 580,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(308, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.round), // u
    (150, TutorViseme.tongue), // n, d
    (350, TutorViseme.ee), // h, ie
    (560, TutorViseme.open), // r
    (580, TutorViseme.closed), // lips shut
  ]),
);

/// "Bau den Satz!" (1.13 s)
const _sBau = OnboardingLine(
  text: 'Bau den Satz!',
  clip: 'audio/emma/placement/s_bau.wav',
  end: 1060,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(645, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (40, TutorViseme.open), // a
    (170, TutorViseme.round), // u
    (330, TutorViseme.tongue), // d
    (360, TutorViseme.wide), // e
    (430, TutorViseme.tongue), // n, s
    (670, TutorViseme.open), // a
    (780, TutorViseme.tongue), // t, z
    (1060, TutorViseme.wide), // her smile
  ]),
);

/// "Und jetzt… bau den Satz!" (1.90 s)
const _sJetzt = OnboardingLine(
  text: 'Und jetzt… bau den Satz!',
  clip: 'audio/emma/placement/s_jetzt.wav',
  end: 1830,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(263, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.round), // u
    (120, TutorViseme.tongue), // n, d
    (240, TutorViseme.ee), // j
    (310, TutorViseme.wide), // e
    (390, TutorViseme.tongue), // t, z, t
    (620, TutorViseme.closed), // pause
    (780, TutorViseme.rest), // her smile
    (1050, TutorViseme.open), // a
    (1170, TutorViseme.round), // u
    (1280, TutorViseme.wide), // e
    (1380, TutorViseme.tongue), // n, s
    (1510, TutorViseme.open), // a
    (1610, TutorViseme.tongue), // t, z
    (1830, TutorViseme.wide), // her smile
  ]),
);

/// "Genau!" (0.55 s)
const _rGenau = OnboardingLine(
  text: 'Genau!',
  clip: 'audio/emma/placement/r_genau.wav',
  end: 490,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(82, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.wide), // g, e
    (150, TutorViseme.tongue), // n
    (220, TutorViseme.open), // a
    (360, TutorViseme.round), // u
    (490, TutorViseme.wide), // her smile
  ]),
);

/// "Richtig!" (0.64 s)
const _rRichtig = OnboardingLine(
  text: 'Richtig!',
  clip: 'audio/emma/placement/r_richtig.wav',
  end: 560,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(82, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.open), // r
    (130, TutorViseme.wide), // i
    (210, TutorViseme.ee), // ch
    (260, TutorViseme.tongue), // t
    (330, TutorViseme.ee), // i, g
    (560, TutorViseme.wide), // her smile
  ]),
);

/// "Klasse!" (0.56 s)
const _rKlasse = OnboardingLine(
  text: 'Klasse!',
  clip: 'audio/emma/placement/r_klasse.wav',
  end: 500,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(62, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (40, TutorViseme.tongue), // k, l
    (140, TutorViseme.open), // a
    (220, TutorViseme.tongue), // ss
    (330, TutorViseme.wide), // e
  ]),
);

/// "Stimmt!" (0.53 s)
const _rStimmt = OnboardingLine(
  text: 'Stimmt!',
  clip: 'audio/emma/placement/r_stimmt.wav',
  end: 440,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(102, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.sh), // s
    (150, TutorViseme.tongue), // t
    (200, TutorViseme.wide), // i
    (260, TutorViseme.bmp), // mm
    (390, TutorViseme.tongue), // t
    (440, TutorViseme.wide), // her smile
  ]),
);

/// "Perfekt!" (0.62 s)
const _rPerfekt = OnboardingLine(
  text: 'Perfekt!',
  clip: 'audio/emma/placement/r_perfekt.wav',
  end: 540,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(62, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.bmp), // p
    (90, TutorViseme.wide), // e
    (190, TutorViseme.fv), // f
    (260, TutorViseme.wide), // e
    (350, TutorViseme.tongue), // k, t
    (540, TutorViseme.wide), // her smile
  ]),
);

/// "Sehr gut!" (0.78 s)
const _rSehrGut = OnboardingLine(
  text: 'Sehr gut!',
  clip: 'audio/emma/placement/r_sehr_gut.wav',
  end: 710,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(123, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.tongue), // s
    (140, TutorViseme.wide), // e
    (310, TutorViseme.open), // r
    (360, TutorViseme.round), // g, u
    (570, TutorViseme.tongue), // t
    (710, TutorViseme.wide), // her smile
  ]),
);

/// "Nicht ganz." (0.77 s)
const _wNichtGanz = OnboardingLine(
  text: 'Nicht ganz.',
  clip: 'audio/emma/placement/w_nicht_ganz.wav',
  end: 710,
  face: [FaceCue(0, mood: TutorMood.encouraging)],
  mouth: VisemeTrack([
    (50, TutorViseme.tongue), // n
    (120, TutorViseme.wide), // i
    (190, TutorViseme.ee), // ch
    (260, TutorViseme.tongue), // t
    (350, TutorViseme.open), // g, a
    (440, TutorViseme.tongue), // n, z
    (710, TutorViseme.wide), // her smile
  ]),
);

/// "Das war knifflig!" (1.02 s)
const _wKnifflig = OnboardingLine(
  text: 'Das war knifflig!',
  clip: 'audio/emma/placement/w_knifflig.wav',
  end: 890,
  face: [FaceCue(0, mood: TutorMood.encouraging)],
  mouth: VisemeTrack([
    (40, TutorViseme.open), // a
    (150, TutorViseme.tongue), // s
    (220, TutorViseme.fv), // w
    (260, TutorViseme.open), // a, r
    (380, TutorViseme.tongue), // k, n
    (480, TutorViseme.wide), // i
    (540, TutorViseme.fv), // ff
    (630, TutorViseme.tongue), // l
    (660, TutorViseme.ee), // i, g
    (890, TutorViseme.wide), // her smile
  ]),
);

/// "Okay… weiter geht's!" (1.69 s)
const _wWeiter = OnboardingLine(
  text: 'Okay… weiter geht\'s!',
  clip: 'audio/emma/placement/w_weiter.wav',
  end: 1630,
  face: [FaceCue(0, mood: TutorMood.encouraging)],
  mouth: VisemeTrack([
    (60, TutorViseme.round), // o, k
    (250, TutorViseme.wide), // a
    (460, TutorViseme.ee), // y
    (560, TutorViseme.closed), // pause
    (930, TutorViseme.fv), // w
    (970, TutorViseme.open), // e
    (1060, TutorViseme.wide), // i
    (1100, TutorViseme.tongue), // t
    (1150, TutorViseme.open), // e, r
    (1260, TutorViseme.wide), // g, e
    (1440, TutorViseme.tongue), // t, s
    (1630, TutorViseme.wide), // her smile
  ]),
);

/// "Macht nichts!" (0.88 s)
const _uMachtNichts = OnboardingLine(
  text: 'Macht nichts!',
  clip: 'audio/emma/placement/u_macht_nichts.wav',
  end: 820,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(82, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.bmp), // m
    (110, TutorViseme.open), // a, ch
    (280, TutorViseme.tongue), // t, n
    (430, TutorViseme.wide), // i
    (530, TutorViseme.ee), // ch
    (640, TutorViseme.tongue), // t, s
    (820, TutorViseme.wide), // her smile
  ]),
);

/// "Alles gut!" (0.81 s)
const _uAllesGut = OnboardingLine(
  text: 'Alles gut!',
  clip: 'audio/emma/placement/u_alles_gut.wav',
  end: 720,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(81, gesture: TutorGesture.nod),
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.open), // a
    (150, TutorViseme.tongue), // ll
    (220, TutorViseme.wide), // e
    (270, TutorViseme.tongue), // s
    (360, TutorViseme.round), // g, u
    (640, TutorViseme.tongue), // t
    (720, TutorViseme.wide), // her smile
  ]),
);

/// "Jetzt wird's kniffliger!" (1.48 s)
const _mKniffliger = OnboardingLine(
  text: 'Jetzt wird\'s kniffliger!',
  clip: 'audio/emma/placement/m_kniffliger.wav',
  end: 1400,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(809, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (60, TutorViseme.ee), // j
    (120, TutorViseme.wide), // e
    (200, TutorViseme.tongue), // t, z, t
    (450, TutorViseme.fv), // w
    (490, TutorViseme.wide), // i
    (590, TutorViseme.open), // r
    (640, TutorViseme.tongue), // d, s, k, n
    (970, TutorViseme.wide), // i
    (1030, TutorViseme.fv), // ff
    (1130, TutorViseme.tongue), // l
    (1160, TutorViseme.ee), // i
    (1220, TutorViseme.open), // g, e, r
    (1400, TutorViseme.wide), // her smile
  ]),
);

/// "Und die letzte!" (1.14 s)
const _mLetzte = OnboardingLine(
  text: 'Und die letzte!',
  clip: 'audio/emma/placement/m_letzte.wav',
  end: 1060,
  face: [
    FaceCue(0, mood: TutorMood.attentive),
    FaceCue(528, gesture: TutorGesture.browFlash),
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.round), // u
    (150, TutorViseme.tongue), // n, d, d
    (330, TutorViseme.ee), // ie
    (430, TutorViseme.tongue), // l
    (560, TutorViseme.wide), // e
    (660, TutorViseme.tongue), // t, z, t
    (900, TutorViseme.wide), // e
  ]),
);

/// "Fertig! Mal sehen…" (1.94 s)
const _mFertig = OnboardingLine(
  text: 'Fertig! Mal sehen…',
  clip: 'audio/emma/placement/m_fertig.wav',
  end: 1870,
  face: [
    FaceCue(0, mood: TutorMood.encouraging),
    FaceCue(101, gesture: TutorGesture.nod),
    FaceCue(1211, glance: Offset(0.45, 0.35)),
  ],
  mouth: VisemeTrack([
    (50, TutorViseme.fv), // f
    (160, TutorViseme.wide), // e
    (280, TutorViseme.tongue), // t
    (370, TutorViseme.ee), // i, g
    (630, TutorViseme.closed), // pause
    (790, TutorViseme.rest), // her smile
    (1160, TutorViseme.bmp), // m
    (1250, TutorViseme.open), // a
    (1390, TutorViseme.tongue), // l, s
    (1530, TutorViseme.wide), // e, e
    (1720, TutorViseme.tongue), // n
    (1870, TutorViseme.wide), // her smile
  ]),
);
