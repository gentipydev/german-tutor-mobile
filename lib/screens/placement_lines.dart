// Made by tools/face_check/placement_2026_12_10/make_lines.py from the
// mouth keys tools/voice_timing found for these exact recordings. A re-take
// (record_greetings.py placement_…) needs them made again;
// test/screens/placement_lines_test.dart fails until they fit.
import 'package:flutter/painting.dart';

import '../learner/learner_profile.dart';
import '../live/viseme_track.dart';
import '../placement/placement_items.dart';
import '../widgets/tutor_character.dart';
import 'onboarding_lines.dart';

/// What Nico says in the placement check (2026-12-10), recorded with
/// gpt-live-1.1 and cedar (the user's choice), each with its mouth and face:
/// his offer and its answers, each card's question (picture and talk cards
/// have their own; gap and build cards share a few), his reactions to an
/// answer, the moments of the game, and his estimate with how it compares
/// to the level the learner gave.
///
/// English hints go only with the offer, the intro, the decline and his
/// estimate, for A0 and A1 ([OnboardingLine.hintFor]); never with a card's
/// question or a reaction, which would give answers away.
abstract final class PlacementLines {
  /// "Eine Sache noch: Lust auf ein kleines Spiel? In zwei Minuten kann ich dein Deutsch noch besser einschätzen."
  static const offer = OnboardingLine(
    text: 'Eine Sache noch: Lust auf ein kleines Spiel? In\u00A0zwei Minuten kann ich dein Deutsch noch besser einschätzen.',
    hint: 'One more thing: fancy a little game? In two minutes I can judge your German even better.',
    clip: 'audio/placement/offer.wav',
    chipsAt: 4915,
    end: 5370,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(2167, gesture: TutorGesture.browFlash),
      FaceCue(2640, gesture: TutorGesture.blink),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.open), // e
      (160, TutorViseme.tongue), // n
      (200, TutorViseme.wide), // e
      (290, TutorViseme.tongue), // s
      (340, TutorViseme.open), // a, ch
      (510, TutorViseme.wide), // e
      (550, TutorViseme.tongue), // n
      (610, TutorViseme.round), // o, ch
      (760, TutorViseme.closed), // pause
      (920, TutorViseme.rest), // his smile
      (1240, TutorViseme.tongue), // l
      (1300, TutorViseme.round), // u
      (1380, TutorViseme.tongue), // s, t
      (1510, TutorViseme.open), // a
      (1550, TutorViseme.round), // u
      (1580, TutorViseme.fv), // f
      (1620, TutorViseme.open), // e
      (1700, TutorViseme.tongue), // n, k, l
      (1840, TutorViseme.open), // e
      (1950, TutorViseme.tongue), // n
      (1990, TutorViseme.wide), // e
      (2040, TutorViseme.tongue), // s
      (2090, TutorViseme.sh), // s
      (2190, TutorViseme.bmp), // p
      (2280, TutorViseme.ee), // ie
      (2340, TutorViseme.tongue), // l
      (2580, TutorViseme.closed), // pause
      (2890, TutorViseme.ee), // i
      (2930, TutorViseme.tongue), // n, z
      (3080, TutorViseme.fv), // w
      (3120, TutorViseme.open), // e
      (3230, TutorViseme.bmp), // m
      (3320, TutorViseme.tongue), // n
      (3400, TutorViseme.round), // u
      (3490, TutorViseme.tongue), // t
      (3670, TutorViseme.open), // k, a
      (3780, TutorViseme.tongue), // nn
      (3810, TutorViseme.wide), // i
      (3890, TutorViseme.tongue), // d
      (3950, TutorViseme.open), // e
      (3980, TutorViseme.wide), // i
      (4020, TutorViseme.tongue), // n, d
      (4110, TutorViseme.round), // eu
      (4270, TutorViseme.tongue), // t
      (4310, TutorViseme.sh), // sch
      (4420, TutorViseme.round), // o, ch
      (4510, TutorViseme.bmp), // b
      (4600, TutorViseme.wide), // e
      (4680, TutorViseme.tongue), // ss
      (4760, TutorViseme.open), // e, r, e
      (4970, TutorViseme.tongue), // n
      (5010, TutorViseme.sh), // sch
      (5120, TutorViseme.wide), // ä
      (5180, TutorViseme.tongue), // t, z
      (5370, TutorViseme.wide), // his smile
    ]),
  );

  /// "Prima! Ich frage, du tippst… ganz ohne Druck!"
  static const intro = OnboardingLine(
    text: 'Prima! Ich frage, du tippst… ganz ohne Druck!',
    hint: 'Great! I ask, you tap… no pressure at all!',
    clip: 'audio/placement/intro.wav',
    end: 3220,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(570, gesture: TutorGesture.blink),
      FaceCue(2987, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.bmp), // p
      (160, TutorViseme.ee), // i
      (210, TutorViseme.bmp), // m
      (310, TutorViseme.open), // a
      (510, TutorViseme.closed), // pause
      (830, TutorViseme.wide), // i
      (880, TutorViseme.ee), // ch
      (970, TutorViseme.fv), // f
      (1060, TutorViseme.open), // r, a
      (1260, TutorViseme.wide), // g, e
      (1470, TutorViseme.tongue), // d
      (1570, TutorViseme.round), // u
      (1670, TutorViseme.tongue), // t
      (1750, TutorViseme.wide), // i
      (1880, TutorViseme.bmp), // pp
      (1940, TutorViseme.tongue), // s, t
      (2010, TutorViseme.closed), // pause
      (2170, TutorViseme.rest), // his smile
      (2530, TutorViseme.open), // g, a
      (2640, TutorViseme.tongue), // n, z
      (2760, TutorViseme.round), // o
      (2860, TutorViseme.tongue), // n
      (2900, TutorViseme.wide), // e
      (3020, TutorViseme.round), // u, ck
      (3220, TutorViseme.wide), // his smile
    ]),
  );

  /// "Kein Problem! Dann legen wir direkt los."
  static const decline = OnboardingLine(
    text: 'Kein Problem! Dann legen wir direkt los.',
    hint: 'No problem! Let\'s get started right away.',
    clip: 'audio/placement/decline.wav',
    end: 2460,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(1784, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.open), // k, e
      (180, TutorViseme.tongue), // n
      (200, TutorViseme.bmp), // p (lips together, added 2026-12-10)
      (260, TutorViseme.open), // r
      (320, TutorViseme.round), // o
      (360, TutorViseme.bmp), // b (lips together, added 2026-12-10)
      (420, TutorViseme.tongue), // l
      (490, TutorViseme.wide), // e
      (590, TutorViseme.bmp), // m
      (740, TutorViseme.closed), // pause
      (900, TutorViseme.rest), // his smile
      (1210, TutorViseme.open), // a
      (1290, TutorViseme.tongue), // nn, l
      (1400, TutorViseme.wide), // e, g, e
      (1490, TutorViseme.tongue), // n
      (1640, TutorViseme.ee), // i
      (1710, TutorViseme.open), // r
      (1800, TutorViseme.ee), // i
      (1990, TutorViseme.wide), // e
      (2070, TutorViseme.tongue), // k, t, l
      (2260, TutorViseme.round), // o
      (2360, TutorViseme.tongue), // s
      (2460, TutorViseme.wide), // his smile
    ]),
  );

  /// "Du fängst gerade erst an… genau dafür bin ich da. Wir lernen alles Schritt für Schritt!"
  static const resultA0 = OnboardingLine(
    text: 'Du fängst gerade erst an… genau dafür bin ich da. Wir lernen alles Schritt für Schritt!',
    hint: 'You\'re just starting out… that\'s exactly what I\'m here for. We\'ll learn it all step by step!',
    clip: 'audio/placement/result_a0.wav',
    end: 4780,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(4017, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (30, TutorViseme.tongue), // d
      (60, TutorViseme.round), // u
      (90, TutorViseme.fv), // f
      (170, TutorViseme.wide), // ä
      (220, TutorViseme.tongue), // n, g, s, t
      (390, TutorViseme.wide), // g, e
      (460, TutorViseme.open), // r, a
      (580, TutorViseme.wide), // e, e
      (750, TutorViseme.tongue), // s, t
      (870, TutorViseme.open), // a
      (980, TutorViseme.tongue), // n
      (1170, TutorViseme.closed), // pause
      (1330, TutorViseme.rest), // his smile
      (1700, TutorViseme.wide), // g, e
      (1750, TutorViseme.tongue), // n
      (1860, TutorViseme.open), // a
      (1960, TutorViseme.round), // u
      (2100, TutorViseme.open), // a
      (2220, TutorViseme.fv), // f
      (2310, TutorViseme.round), // ü
      (2370, TutorViseme.bmp), // b (lips together, added 2026-12-10)
      (2430, TutorViseme.ee), // i
      (2480, TutorViseme.tongue), // n
      (2600, TutorViseme.ee), // ch
      (2700, TutorViseme.tongue), // d
      (2730, TutorViseme.open), // a
      (2940, TutorViseme.closed), // pause
      (3180, TutorViseme.ee), // i
      (3280, TutorViseme.tongue), // l
      (3350, TutorViseme.wide), // e
      (3500, TutorViseme.tongue), // n
      (3580, TutorViseme.wide), // e
      (3630, TutorViseme.open), // a
      (3740, TutorViseme.tongue), // ll
      (3970, TutorViseme.sh), // sch
      (4140, TutorViseme.wide), // i
      (4200, TutorViseme.tongue), // tt
      (4340, TutorViseme.fv), // f
      (4420, TutorViseme.round), // ü
      (4470, TutorViseme.sh), // sch
      (4570, TutorViseme.open), // r
      (4620, TutorViseme.wide), // i
      (4690, TutorViseme.tongue), // tt
      (4780, TutorViseme.wide), // his smile
    ]),
  );

  /// "Ich schätze: ungefähr A1. Die Grundlagen sitzen schon!"
  static const resultA1 = OnboardingLine(
    text: 'Ich schätze: ungefähr A1. Die Grundlagen sitzen schon!',
    hint: 'My guess: about A1. The basics are already there!',
    clip: 'audio/placement/result_a1.wav',
    end: 3780,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(1771, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.wide), // i
      (120, TutorViseme.sh), // sch
      (220, TutorViseme.wide), // ä
      (310, TutorViseme.tongue), // t, z
      (450, TutorViseme.wide), // e
      (630, TutorViseme.closed), // pause
      (790, TutorViseme.rest), // his smile
      (1160, TutorViseme.round), // u
      (1230, TutorViseme.tongue), // n
      (1310, TutorViseme.wide), // g, e
      (1370, TutorViseme.fv), // f
      (1460, TutorViseme.wide), // ä
      (1510, TutorViseme.open), // r, a, e
      (1790, TutorViseme.wide), // i
      (1850, TutorViseme.tongue), // n, s
      (2080, TutorViseme.closed), // pause
      (2450, TutorViseme.ee), // ie
      (2560, TutorViseme.open), // g, r
      (2620, TutorViseme.round), // u
      (2750, TutorViseme.tongue), // n, d, l
      (2910, TutorViseme.open), // a
      (3030, TutorViseme.wide), // g, e
      (3070, TutorViseme.tongue), // n, s
      (3260, TutorViseme.wide), // i
      (3330, TutorViseme.tongue), // t, z
      (3530, TutorViseme.sh), // sch
      (3590, TutorViseme.round), // o
      (3680, TutorViseme.tongue), // n
      (3780, TutorViseme.wide), // his smile
    ]),
  );

  /// "Ich schätze: ungefähr A2. Einfache Gespräche klappen schon richtig gut!"
  static const resultA2 = OnboardingLine(
    text: 'Ich schätze: ungefähr A2. Einfache Gespräche klappen schon richtig gut!',
    hint: 'My guess: about A2. Simple conversations already go really well!',
    clip: 'audio/placement/result_a2.wav',
    end: 5420,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(2504, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.wide), // i
      (210, TutorViseme.ee), // ch
      (300, TutorViseme.sh), // sch
      (460, TutorViseme.wide), // ä
      (550, TutorViseme.tongue), // t, z
      (730, TutorViseme.wide), // e
      (1120, TutorViseme.closed), // pause
      (1280, TutorViseme.rest), // his smile
      (1650, TutorViseme.round), // u
      (1780, TutorViseme.tongue), // n
      (1860, TutorViseme.wide), // g, e
      (1930, TutorViseme.fv), // f
      (2010, TutorViseme.wide), // ä
      (2140, TutorViseme.open), // r, a
      (2440, TutorViseme.tongue), // z
      (2580, TutorViseme.fv), // w
      (2660, TutorViseme.open), // e
      (2790, TutorViseme.wide), // i
      (2900, TutorViseme.closed), // pause
      (3060, TutorViseme.rest), // his smile
      (3370, TutorViseme.open), // e
      (3460, TutorViseme.tongue), // n
      (3520, TutorViseme.fv), // f
      (3550, TutorViseme.open), // a, ch
      (3600, TutorViseme.wide), // e, g, e
      (3790, TutorViseme.tongue), // s
      (3820, TutorViseme.bmp), // p
      (3900, TutorViseme.open), // r
      (3930, TutorViseme.wide), // ä
      (4080, TutorViseme.ee), // ch
      (4150, TutorViseme.wide), // e
      (4230, TutorViseme.tongue), // k, l
      (4370, TutorViseme.open), // a
      (4450, TutorViseme.bmp), // pp
      (4500, TutorViseme.tongue), // n
      (4570, TutorViseme.sh), // sch
      (4670, TutorViseme.round), // o
      (4770, TutorViseme.tongue), // n
      (4820, TutorViseme.open), // r
      (4900, TutorViseme.wide), // i
      (4990, TutorViseme.ee), // ch
      (5040, TutorViseme.tongue), // t
      (5120, TutorViseme.ee), // i, g
      (5270, TutorViseme.round), // g, u
      (5410, TutorViseme.tongue), // t
      (5420, TutorViseme.wide), // his smile
    ]),
  );

  /// "Ich schätze: ungefähr B1. Im Alltag kommst du schon gut zurecht!"
  static const resultB1 = OnboardingLine(
    text: 'Ich schätze: ungefähr B1. Im\u00A0Alltag kommst du schon gut zurecht!',
    hint: 'My guess: about B1. You already get along well in everyday life!',
    clip: 'audio/placement/result_b1.wav',
    end: 5090,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(2225, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.wide), // i
      (140, TutorViseme.ee), // ch
      (170, TutorViseme.sh), // sch
      (320, TutorViseme.wide), // ä
      (430, TutorViseme.tongue), // t, z
      (570, TutorViseme.wide), // e
      (850, TutorViseme.closed), // pause
      (1010, TutorViseme.rest), // his smile
      (1370, TutorViseme.round), // u
      (1480, TutorViseme.tongue), // n
      (1540, TutorViseme.wide), // g, e
      (1610, TutorViseme.fv), // f
      (1720, TutorViseme.wide), // ä
      (1850, TutorViseme.open), // r
      (1960, TutorViseme.wide), // b
      (2140, TutorViseme.open), // e
      (2290, TutorViseme.wide), // i
      (2330, TutorViseme.tongue), // n, s
      (2580, TutorViseme.closed), // pause
      (2740, TutorViseme.rest), // his smile
      (3010, TutorViseme.ee), // i
      (3070, TutorViseme.bmp), // m
      (3150, TutorViseme.open), // a
      (3320, TutorViseme.tongue), // ll, t
      (3440, TutorViseme.open), // a, g
      (3610, TutorViseme.closed), // pause
      (3780, TutorViseme.round), // k, o
      (3920, TutorViseme.bmp), // mm
      (3990, TutorViseme.tongue), // s, t, d
      (4120, TutorViseme.round), // u
      (4180, TutorViseme.sh), // sch
      (4280, TutorViseme.round), // o
      (4310, TutorViseme.tongue), // n
      (4500, TutorViseme.round), // g, u
      (4630, TutorViseme.tongue), // t, z
      (4800, TutorViseme.round), // u
      (4890, TutorViseme.wide), // e
      (5010, TutorViseme.ee), // ch
      (5090, TutorViseme.wide), // his smile
    ]),
  );

  /// "Wow… ich schätze sogar B2!"
  static const resultB2 = OnboardingLine(
    text: 'Wow… ich schätze sogar B2!',
    hint: 'Wow… my guess is even B2!',
    clip: 'audio/placement/result_b2.wav',
    end: 2630,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(80, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.round), // w
      (90, TutorViseme.open), // o
      (430, TutorViseme.round), // w
      (520, TutorViseme.closed), // pause
      (680, TutorViseme.rest), // his smile
      (1000, TutorViseme.wide), // i
      (1060, TutorViseme.ee), // ch
      (1100, TutorViseme.sh), // sch
      (1230, TutorViseme.wide), // ä
      (1320, TutorViseme.tongue), // t, z
      (1420, TutorViseme.wide), // e
      (1490, TutorViseme.tongue), // s
      (1530, TutorViseme.round), // o
      (1640, TutorViseme.open), // g, a, r
      (1950, TutorViseme.wide), // b
      (2190, TutorViseme.tongue), // z
      (2320, TutorViseme.fv), // w
      (2360, TutorViseme.open), // e
      (2530, TutorViseme.wide), // i
    ]),
  );

  /// "Das passt genau zu deiner Einschätzung!"
  static const same = OnboardingLine(
    text: 'Das passt genau zu deiner Einschätzung!',
    hint: 'That\'s exactly what you told me!',
    clip: 'audio/placement/same.wav',
    end: 2010,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(563, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.open), // a
      (170, TutorViseme.tongue), // s
      (250, TutorViseme.bmp), // p
      (330, TutorViseme.open), // a
      (440, TutorViseme.tongue), // ss, t
      (540, TutorViseme.wide), // g, e
      (640, TutorViseme.tongue), // n
      (780, TutorViseme.open), // a
      (890, TutorViseme.round), // u
      (990, TutorViseme.tongue), // z
      (1100, TutorViseme.round), // u
      (1190, TutorViseme.open), // e
      (1540, TutorViseme.tongue), // n
      (1600, TutorViseme.sh), // sch
      (1690, TutorViseme.wide), // ä
      (1760, TutorViseme.tongue), // t, z
      (1880, TutorViseme.round), // u
      (1970, TutorViseme.tongue), // n, g
      (2010, TutorViseme.wide), // his smile
    ]),
  );

  /// "Du kannst mehr, als du denkst! Das behalte ich im Hinterkopf."
  static const higher = OnboardingLine(
    text: 'Du kannst mehr, als du denkst! Das behalte ich im\u00A0Hinterkopf.',
    hint: 'You know more than you think! I\'ll keep that in mind.',
    clip: 'audio/placement/higher.wav',
    end: 3450,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(541, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.round), // u
      (100, TutorViseme.open), // k, a
      (250, TutorViseme.tongue), // nn, s, t
      (460, TutorViseme.bmp), // m
      (580, TutorViseme.wide), // e
      (710, TutorViseme.open), // r, a
      (870, TutorViseme.tongue), // l, s, d
      (1050, TutorViseme.round), // u
      (1190, TutorViseme.wide), // e
      (1320, TutorViseme.tongue), // n, k, s, t
      (1630, TutorViseme.closed), // pause
      (1790, TutorViseme.rest), // his smile
      (2140, TutorViseme.tongue), // d
      (2170, TutorViseme.open), // a
      (2240, TutorViseme.tongue), // s
      (2300, TutorViseme.bmp), // b
      (2380, TutorViseme.wide), // e
      (2460, TutorViseme.open), // a
      (2570, TutorViseme.tongue), // l, t
      (2710, TutorViseme.wide), // e, i
      (2860, TutorViseme.ee), // ch, i
      (2980, TutorViseme.bmp), // m
      (3050, TutorViseme.wide), // h, i
      (3120, TutorViseme.tongue), // n, t
      (3240, TutorViseme.wide), // e
      (3300, TutorViseme.open), // r
      (3330, TutorViseme.round), // k, o
      (3450, TutorViseme.wide), // his smile
    ]),
  );

  /// "Ganz entspannt… das behalte ich im Hinterkopf."
  static const lower = OnboardingLine(
    text: 'Ganz entspannt… das behalte ich im\u00A0Hinterkopf.',
    hint: 'No stress… I\'ll keep that in mind.',
    clip: 'audio/placement/lower.wav',
    end: 2900,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(362, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.open), // g, a
      (200, TutorViseme.tongue), // n, z
      (330, TutorViseme.wide), // e
      (380, TutorViseme.tongue), // n, t
      (450, TutorViseme.sh), // s
      (520, TutorViseme.bmp), // p
      (590, TutorViseme.open), // a
      (690, TutorViseme.tongue), // nn, t
      (870, TutorViseme.closed), // pause
      (1030, TutorViseme.rest), // his smile
      (1380, TutorViseme.tongue), // d
      (1410, TutorViseme.open), // a
      (1500, TutorViseme.tongue), // s
      (1620, TutorViseme.bmp), // b
      (1700, TutorViseme.wide), // e
      (1760, TutorViseme.open), // a
      (1930, TutorViseme.tongue), // l, t
      (2040, TutorViseme.wide), // e, i
      (2200, TutorViseme.ee), // ch, i
      (2320, TutorViseme.bmp), // m
      (2420, TutorViseme.wide), // h, i
      (2460, TutorViseme.tongue), // n, t
      (2570, TutorViseme.wide), // e
      (2650, TutorViseme.round), // k, o
      (2770, TutorViseme.bmp), // p
      (2850, TutorViseme.fv), // f
      (2900, TutorViseme.wide), // his smile
    ]),
  );

  /// "Wo ist der Kaffee?"
  static const pKaffee = OnboardingLine(
    text: 'Wo ist der Kaffee?',
    clip: 'audio/placement/p_kaffee.wav',
    end: 1400,
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(1011, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.fv), // w
      (120, TutorViseme.round), // o
      (360, TutorViseme.wide), // i
      (440, TutorViseme.tongue), // s, t, d
      (700, TutorViseme.open), // e, r, k, a
      (1150, TutorViseme.fv), // ff
      (1250, TutorViseme.wide), // ee
      (1400, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Zeig mir die Drei!"
  static const pDrei = OnboardingLine(
    text: 'Zeig mir die Drei!',
    clip: 'audio/placement/p_drei.wav',
    end: 1040,
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(685, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.tongue), // z
      (130, TutorViseme.open), // e
      (220, TutorViseme.wide), // i, g
      (360, TutorViseme.bmp), // m
      (420, TutorViseme.ee), // i
      (490, TutorViseme.open), // r
      (550, TutorViseme.ee), // ie
      (670, TutorViseme.tongue), // d
      (700, TutorViseme.open), // r, e
      (920, TutorViseme.wide), // i
    ]),
  );

  /// "Wo ist der Hund?"
  static const pHund = OnboardingLine(
    text: 'Wo ist der Hund?',
    clip: 'audio/placement/p_hund.wav',
    end: 1050,
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(775, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.fv), // w
      (100, TutorViseme.round), // o
      (270, TutorViseme.wide), // i
      (330, TutorViseme.tongue), // s, t, d
      (620, TutorViseme.open), // e, r
      (780, TutorViseme.round), // h, u
      (880, TutorViseme.tongue), // n, d
      (1050, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Wo ist die Banane?"
  static const pBanane = OnboardingLine(
    text: 'Wo ist die Banane?',
    clip: 'audio/placement/p_banane.wav',
    end: 1230,
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(632, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.fv), // w
      (110, TutorViseme.round), // o
      (290, TutorViseme.wide), // i
      (380, TutorViseme.tongue), // s, t, d
      (500, TutorViseme.ee), // ie
      (570, TutorViseme.bmp), // b (lips together, added 2026-12-10)
      (640, TutorViseme.open), // a
      (750, TutorViseme.tongue), // n
      (830, TutorViseme.open), // a
      (1020, TutorViseme.tongue), // n
      (1070, TutorViseme.wide), // e
      (1230, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Wo ist der Schlüssel?"
  static const pSchluessel = OnboardingLine(
    text: 'Wo ist der Schlüssel?',
    clip: 'audio/placement/p_schluessel.wav',
    end: 1430,
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(947, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.fv), // w
      (210, TutorViseme.round), // o
      (390, TutorViseme.wide), // i
      (450, TutorViseme.tongue), // s, t, d
      (610, TutorViseme.open), // e, r
      (860, TutorViseme.sh), // sch
      (1040, TutorViseme.tongue), // l
      (1120, TutorViseme.round), // ü
      (1180, TutorViseme.tongue), // ss
      (1430, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Wo ist der Zug?"
  static const pZug = OnboardingLine(
    text: 'Wo ist der Zug?',
    clip: 'audio/placement/p_zug.wav',
    end: 1280,
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(1086, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.fv), // w
      (120, TutorViseme.round), // o
      (320, TutorViseme.wide), // i
      (430, TutorViseme.tongue), // s, t, d
      (710, TutorViseme.open), // e, r
      (1000, TutorViseme.tongue), // z
      (1140, TutorViseme.round), // u, g
      (1280, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Hallo! Wie geht's dir?"
  static const tHallo = OnboardingLine(
    text: 'Hallo! Wie geht\'s dir?',
    clip: 'audio/placement/t_hallo.wav',
    askAt: 902,
    chipsAt: 1352,
    end: 1560,
    face: [FaceCue(0, mood: TutorMood.attentive)],
    mouth: VisemeTrack([
      (90, TutorViseme.open), // h, a
      (190, TutorViseme.tongue), // ll
      (230, TutorViseme.round), // o
      (420, TutorViseme.closed), // pause
      (750, TutorViseme.fv), // w
      (780, TutorViseme.ee), // ie
      (940, TutorViseme.wide), // g, e
      (1150, TutorViseme.tongue), // t, s, d
      (1360, TutorViseme.ee), // i
      (1480, TutorViseme.open), // r
      (1560, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Woher kommst du?"
  static const tWoher = OnboardingLine(
    text: 'Woher kommst du?',
    clip: 'audio/placement/t_woher.wav',
    askAt: 335,
    chipsAt: 785,
    end: 880,
    face: [FaceCue(0, mood: TutorMood.attentive)],
    mouth: VisemeTrack([
      (60, TutorViseme.fv), // w
      (170, TutorViseme.round), // o
      (270, TutorViseme.open), // h, e, r
      (430, TutorViseme.round), // k, o
      (600, TutorViseme.bmp), // mm
      (660, TutorViseme.tongue), // s, t, d
      (770, TutorViseme.round), // u
      (880, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Was möchtest du trinken?"
  static const tTrinken = OnboardingLine(
    text: 'Was möchtest du trinken?',
    clip: 'audio/placement/t_trinken.wav',
    askAt: 454,
    chipsAt: 904,
    end: 1430,
    face: [FaceCue(0, mood: TutorMood.attentive)],
    mouth: VisemeTrack([
      (60, TutorViseme.fv), // w
      (110, TutorViseme.open), // a
      (200, TutorViseme.tongue), // s
      (320, TutorViseme.bmp), // m
      (360, TutorViseme.round), // ö
      (450, TutorViseme.ee), // ch
      (580, TutorViseme.wide), // e
      (610, TutorViseme.tongue), // s, t, d
      (750, TutorViseme.round), // u
      (870, TutorViseme.tongue), // t
      (1010, TutorViseme.wide), // i
      (1060, TutorViseme.tongue), // n
      (1170, TutorViseme.wide), // k, e
      (1300, TutorViseme.tongue), // n
      (1430, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Was hast du am Wochenende gemacht?"
  static const tWochenende = OnboardingLine(
    text: 'Was hast du am Wochenende gemacht?',
    clip: 'audio/placement/t_wochenende.wav',
    askAt: 1222,
    chipsAt: 1672,
    end: 2070,
    face: [FaceCue(0, mood: TutorMood.attentive)],
    mouth: VisemeTrack([
      (50, TutorViseme.open), // a
      (90, TutorViseme.tongue), // s
      (170, TutorViseme.open), // h, a
      (280, TutorViseme.tongue), // s, t, d
      (460, TutorViseme.round), // u
      (810, TutorViseme.open), // a
      (920, TutorViseme.bmp), // m
      (1130, TutorViseme.fv), // w
      (1180, TutorViseme.round), // o, ch
      (1340, TutorViseme.tongue), // n
      (1410, TutorViseme.wide), // e
      (1500, TutorViseme.tongue), // n, d
      (1590, TutorViseme.wide), // e, g, e
      (1730, TutorViseme.bmp), // m
      (1800, TutorViseme.open), // a, ch
      (2030, TutorViseme.tongue), // t
      (2070, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Kannst du mir kurz helfen?"
  static const tHelfen = OnboardingLine(
    text: 'Kannst du mir kurz helfen?',
    clip: 'audio/placement/t_helfen.wav',
    askAt: 1001,
    chipsAt: 1451,
    end: 1900,
    face: [FaceCue(0, mood: TutorMood.attentive)],
    mouth: VisemeTrack([
      (50, TutorViseme.open), // k, a
      (180, TutorViseme.tongue), // nn, s, t, d
      (440, TutorViseme.round), // u
      (470, TutorViseme.bmp), // m
      (670, TutorViseme.ee), // i
      (750, TutorViseme.open), // r
      (1080, TutorViseme.round), // k, u
      (1280, TutorViseme.open), // r
      (1310, TutorViseme.tongue), // z
      (1400, TutorViseme.wide), // h, e
      (1590, TutorViseme.tongue), // l
      (1630, TutorViseme.fv), // f
      (1740, TutorViseme.tongue), // n
      (1900, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Warum lernst du eigentlich Deutsch?"
  static const tWarum = OnboardingLine(
    text: 'Warum lernst du eigentlich Deutsch?',
    clip: 'audio/placement/t_warum.wav',
    askAt: 962,
    chipsAt: 1412,
    end: 1780,
    face: [FaceCue(0, mood: TutorMood.attentive)],
    mouth: VisemeTrack([
      (20, TutorViseme.fv), // w
      (70, TutorViseme.open), // a, r
      (240, TutorViseme.round), // u
      (270, TutorViseme.bmp), // m
      (390, TutorViseme.wide), // e
      (510, TutorViseme.tongue), // n, s, t, d
      (700, TutorViseme.round), // u
      (830, TutorViseme.open), // e
      (980, TutorViseme.wide), // i, g, e
      (1040, TutorViseme.tongue), // n, t, l
      (1240, TutorViseme.wide), // i
      (1290, TutorViseme.ee), // ch
      (1350, TutorViseme.tongue), // d
      (1430, TutorViseme.round), // eu
      (1600, TutorViseme.tongue), // t
      (1670, TutorViseme.sh), // sch
      (1780, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Hättest du Lust, am Samstag wandern zu gehen?"
  static const tLust = OnboardingLine(
    text: 'Hättest du Lust, am Samstag wandern zu gehen?',
    clip: 'audio/placement/t_lust.wav',
    askAt: 1546,
    chipsAt: 1996,
    end: 2200,
    face: [FaceCue(0, mood: TutorMood.attentive)],
    mouth: VisemeTrack([
      (40, TutorViseme.wide), // h, ä
      (150, TutorViseme.tongue), // tt
      (200, TutorViseme.wide), // e
      (240, TutorViseme.tongue), // s, t, d
      (380, TutorViseme.round), // u
      (450, TutorViseme.tongue), // l
      (530, TutorViseme.round), // u
      (640, TutorViseme.tongue), // s, t
      (940, TutorViseme.open), // a
      (980, TutorViseme.bmp), // m
      (1060, TutorViseme.tongue), // s
      (1100, TutorViseme.open), // a
      (1170, TutorViseme.bmp), // m
      (1240, TutorViseme.tongue), // s, t
      (1350, TutorViseme.open), // a, g
      (1500, TutorViseme.fv), // w
      (1550, TutorViseme.open), // a
      (1640, TutorViseme.tongue), // n, d
      (1720, TutorViseme.wide), // e
      (1770, TutorViseme.tongue), // n, z
      (1900, TutorViseme.round), // u
      (1970, TutorViseme.wide), // g, e, e
      (2110, TutorViseme.tongue), // n
      (2200, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Was hättest du gemacht, wenn dein Zug ausgefallen wäre?"
  static const tAusgefallen = OnboardingLine(
    text: 'Was hättest du gemacht, wenn dein Zug ausgefallen wäre?',
    clip: 'audio/placement/t_ausgefallen.wav',
    askAt: 1969,
    chipsAt: 2419,
    end: 2690,
    face: [FaceCue(0, mood: TutorMood.attentive)],
    mouth: VisemeTrack([
      (60, TutorViseme.fv), // w
      (90, TutorViseme.open), // a
      (160, TutorViseme.tongue), // s
      (230, TutorViseme.wide), // h, ä
      (330, TutorViseme.tongue), // tt
      (380, TutorViseme.wide), // e
      (420, TutorViseme.tongue), // s, t, d
      (570, TutorViseme.round), // u
      (660, TutorViseme.wide), // g, e
      (700, TutorViseme.bmp), // m
      (810, TutorViseme.open), // a, ch
      (970, TutorViseme.tongue), // t
      (1150, TutorViseme.wide), // e
      (1190, TutorViseme.tongue), // nn, d
      (1280, TutorViseme.open), // e
      (1330, TutorViseme.wide), // i
      (1370, TutorViseme.tongue), // n, z
      (1580, TutorViseme.round), // u, g
      (1790, TutorViseme.open), // a
      (1880, TutorViseme.round), // u
      (1910, TutorViseme.tongue), // s
      (1960, TutorViseme.wide), // g, e
      (2070, TutorViseme.fv), // f
      (2160, TutorViseme.open), // a
      (2290, TutorViseme.wide), // e
      (2320, TutorViseme.tongue), // n
      (2400, TutorViseme.fv), // w
      (2430, TutorViseme.wide), // ä
      (2550, TutorViseme.open), // r
      (2590, TutorViseme.wide), // e
      (2690, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Was fehlt hier?"
  static const sFehlt = OnboardingLine(
    text: 'Was fehlt hier?',
    clip: 'audio/placement/s_fehlt.wav',
    end: 820,
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(350, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.fv), // w
      (90, TutorViseme.open), // a
      (170, TutorViseme.tongue), // s
      (290, TutorViseme.fv), // f
      (400, TutorViseme.wide), // e
      (480, TutorViseme.tongue), // l, t
      (650, TutorViseme.ee), // h, ie
      (760, TutorViseme.open), // r
      (820, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Welches Wort passt?"
  static const sPasst = OnboardingLine(
    text: 'Welches Wort passt?',
    clip: 'audio/placement/s_passt.wav',
    end: 1180,
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(631, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.fv), // w
      (120, TutorViseme.wide), // e
      (240, TutorViseme.tongue), // l
      (290, TutorViseme.ee), // ch
      (370, TutorViseme.wide), // e
      (450, TutorViseme.tongue), // s
      (560, TutorViseme.fv), // w
      (640, TutorViseme.round), // o
      (770, TutorViseme.open), // r
      (820, TutorViseme.tongue), // t
      (850, TutorViseme.bmp), // p (lips together, added 2026-12-10)
      (930, TutorViseme.open), // a
      (1080, TutorViseme.tongue), // ss, t
      (1180, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Und hier?"
  static const sHier = OnboardingLine(
    text: 'Und hier?',
    clip: 'audio/placement/s_hier.wav',
    end: 480,
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(250, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.round), // u
      (110, TutorViseme.tongue), // n, d
      (290, TutorViseme.ee), // h, ie
      (430, TutorViseme.open), // r
      (480, TutorViseme.closed), // lips shut
    ]),
  );

  /// "Bau den Satz!"
  static const sBau = OnboardingLine(
    text: 'Bau den Satz!',
    clip: 'audio/placement/s_bau.wav',
    end: 1030,
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(668, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.bmp), // b (lips together, added 2026-12-10)
      (150, TutorViseme.open), // a
      (260, TutorViseme.round), // u
      (430, TutorViseme.wide), // e
      (520, TutorViseme.tongue), // n, s
      (700, TutorViseme.open), // a
      (790, TutorViseme.tongue), // t, z
      (1030, TutorViseme.wide), // his smile
    ]),
  );

  /// "Und jetzt… bau den Satz!"
  static const sJetzt = OnboardingLine(
    text: 'Und jetzt… bau den Satz!',
    clip: 'audio/placement/s_jetzt.wav',
    end: 1760,
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(223, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.round), // u
      (110, TutorViseme.tongue), // n, d
      (190, TutorViseme.ee), // j
      (260, TutorViseme.wide), // e
      (360, TutorViseme.tongue), // t, z, t
      (600, TutorViseme.closed), // pause
      (760, TutorViseme.rest), // his smile
      (1110, TutorViseme.open), // a
      (1230, TutorViseme.round), // u
      (1300, TutorViseme.wide), // e
      (1370, TutorViseme.tongue), // n, s
      (1490, TutorViseme.open), // a
      (1590, TutorViseme.tongue), // t, z
      (1760, TutorViseme.wide), // his smile
    ]),
  );

  /// "Genau!"
  static const rGenau = OnboardingLine(
    text: 'Genau!',
    clip: 'audio/placement/r_genau.wav',
    end: 550,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(41, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (30, TutorViseme.wide), // g, e
      (140, TutorViseme.tongue), // n
      (190, TutorViseme.open), // a
      (440, TutorViseme.round), // u
      (550, TutorViseme.wide), // his smile
    ]),
  );

  /// "Richtig!"
  static const rRichtig = OnboardingLine(
    text: 'Richtig!',
    clip: 'audio/placement/r_richtig.wav',
    end: 540,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(101, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.open), // r
      (100, TutorViseme.wide), // i
      (210, TutorViseme.ee), // ch
      (540, TutorViseme.wide), // his smile
    ]),
  );

  /// "Klasse!"
  static const rKlasse = OnboardingLine(
    text: 'Klasse!',
    clip: 'audio/placement/r_klasse.wav',
    end: 440,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(41, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (20, TutorViseme.tongue), // k, l
      (130, TutorViseme.open), // a
      (240, TutorViseme.tongue), // ss
      (320, TutorViseme.wide), // e
    ]),
  );

  /// "Stimmt!"
  static const rStimmt = OnboardingLine(
    text: 'Stimmt!',
    clip: 'audio/placement/r_stimmt.wav',
    end: 400,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(62, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.sh), // s
      (120, TutorViseme.tongue), // t
      (170, TutorViseme.wide), // i
      (280, TutorViseme.bmp), // mm
      (310, TutorViseme.tongue), // t
      (400, TutorViseme.wide), // his smile
    ]),
  );

  /// "Perfekt!"
  static const rPerfekt = OnboardingLine(
    text: 'Perfekt!',
    clip: 'audio/placement/r_perfekt.wav',
    end: 620,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(61, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.bmp), // p
      (100, TutorViseme.wide), // e
      (250, TutorViseme.fv), // f
      (370, TutorViseme.wide), // e
      (470, TutorViseme.tongue), // k, t
      (620, TutorViseme.wide), // his smile
    ]),
  );

  /// "Sehr gut!"
  static const rSehrGut = OnboardingLine(
    text: 'Sehr gut!',
    clip: 'audio/placement/r_sehr_gut.wav',
    end: 530,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(103, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.tongue), // s
      (140, TutorViseme.wide), // e
      (270, TutorViseme.open), // r
      (310, TutorViseme.round), // g, u
      (470, TutorViseme.tongue), // t
      (530, TutorViseme.wide), // his smile
    ]),
  );

  /// "Nicht ganz."
  static const wNichtGanz = OnboardingLine(
    text: 'Nicht ganz.',
    clip: 'audio/placement/w_nicht_ganz.wav',
    end: 700,
    face: [FaceCue(0, mood: TutorMood.encouraging)],
    mouth: VisemeTrack([
      (60, TutorViseme.tongue), // n
      (130, TutorViseme.wide), // i
      (200, TutorViseme.ee), // ch
      (240, TutorViseme.tongue), // t
      (350, TutorViseme.open), // g, a
      (500, TutorViseme.tongue), // n, z
      (700, TutorViseme.wide), // his smile
    ]),
  );

  /// "Das war knifflig!"
  static const wKnifflig = OnboardingLine(
    text: 'Das war knifflig!',
    clip: 'audio/placement/w_knifflig.wav',
    end: 990,
    face: [FaceCue(0, mood: TutorMood.encouraging)],
    mouth: VisemeTrack([
      (40, TutorViseme.tongue), // d
      (70, TutorViseme.open), // a
      (140, TutorViseme.tongue), // s
      (300, TutorViseme.fv), // w
      (400, TutorViseme.open), // a, r
      (600, TutorViseme.tongue), // k, n
      (720, TutorViseme.wide), // i
      (780, TutorViseme.fv), // ff
      (880, TutorViseme.tongue), // l
      (950, TutorViseme.ee), // i, g
      (990, TutorViseme.wide), // his smile
    ]),
  );

  /// "Okay… weiter geht's!"
  static const wWeiter = OnboardingLine(
    text: 'Okay… weiter geht\'s!',
    clip: 'audio/placement/w_weiter.wav',
    end: 1390,
    face: [FaceCue(0, mood: TutorMood.encouraging)],
    mouth: VisemeTrack([
      (50, TutorViseme.round), // o, k
      (210, TutorViseme.wide), // a
      (350, TutorViseme.ee), // y
      (430, TutorViseme.closed), // pause
      (810, TutorViseme.fv), // w
      (860, TutorViseme.open), // e
      (950, TutorViseme.wide), // i
      (990, TutorViseme.tongue), // t
      (1040, TutorViseme.open), // e, r
      (1150, TutorViseme.wide), // g, e
      (1270, TutorViseme.tongue), // t, s
      (1390, TutorViseme.wide), // his smile
    ]),
  );

  /// "Macht nichts!"
  static const uMachtNichts = OnboardingLine(
    text: 'Macht nichts!',
    clip: 'audio/placement/u_macht_nichts.wav',
    end: 530,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(41, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.open), // a, ch
      (240, TutorViseme.tongue), // t, n
      (310, TutorViseme.wide), // i
      (380, TutorViseme.ee), // ch
      (420, TutorViseme.tongue), // t, s
      (530, TutorViseme.wide), // his smile
    ]),
  );

  /// "Alles gut!"
  static const uAllesGut = OnboardingLine(
    text: 'Alles gut!',
    clip: 'audio/placement/u_alles_gut.wav',
    end: 520,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(61, gesture: TutorGesture.nod),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.open), // a
      (110, TutorViseme.tongue), // ll
      (160, TutorViseme.wide), // e
      (230, TutorViseme.tongue), // s
      (300, TutorViseme.round), // g, u
      (520, TutorViseme.wide), // his smile
    ]),
  );

  /// "Jetzt wird's kniffliger!"
  static const mKniffliger = OnboardingLine(
    text: 'Jetzt wird\'s kniffliger!',
    clip: 'audio/placement/m_kniffliger.wav',
    end: 1320,
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(813, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.ee), // j
      (110, TutorViseme.wide), // e
      (190, TutorViseme.tongue), // t, z, t
      (410, TutorViseme.fv), // w
      (440, TutorViseme.wide), // i
      (540, TutorViseme.open), // r
      (580, TutorViseme.tongue), // d, s, k, n
      (930, TutorViseme.wide), // i
      (990, TutorViseme.fv), // ff
      (1100, TutorViseme.ee), // i
      (1180, TutorViseme.open), // g, e, r
      (1320, TutorViseme.wide), // his smile
    ]),
  );

  /// "Und die letzte!"
  static const mLetzte = OnboardingLine(
    text: 'Und die letzte!',
    clip: 'audio/placement/m_letzte.wav',
    end: 950,
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(551, gesture: TutorGesture.browFlash),
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.round), // u
      (170, TutorViseme.tongue), // n, d, d
      (400, TutorViseme.ee), // ie
      (480, TutorViseme.tongue), // l
      (550, TutorViseme.wide), // e
      (650, TutorViseme.tongue), // t, z, t
      (820, TutorViseme.wide), // e
    ]),
  );

  /// "Fertig! Mal sehen…"
  static const mFertig = OnboardingLine(
    text: 'Fertig! Mal sehen…',
    clip: 'audio/placement/m_fertig.wav',
    end: 1400,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(40, gesture: TutorGesture.nod),
      FaceCue(803, glance: Offset(0.45, 0.35)),
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.fv), // f
      (80, TutorViseme.wide), // e
      (200, TutorViseme.tongue), // t
      (250, TutorViseme.ee), // i, g
      (430, TutorViseme.closed), // pause
      (790, TutorViseme.bmp), // m
      (830, TutorViseme.open), // a
      (890, TutorViseme.tongue), // l, s
      (1060, TutorViseme.wide), // e, e
      (1210, TutorViseme.tongue), // n
      (1400, TutorViseme.wide), // his smile
    ]),
  );

  /// His estimate, by level.
  static const results = {
    CefrLevel.a0: resultA0,
    CefrLevel.a1: resultA1,
    CefrLevel.a2: resultA2,
    CefrLevel.b1: resultB1,
    CefrLevel.b2: resultB2,
  };

  /// The picture and talk cards' own questions, by item id.
  static const prompts = {
    'p_kaffee': pKaffee,
    'p_drei': pDrei,
    'p_hund': pHund,
    'p_banane': pBanane,
    'p_schluessel': pSchluessel,
    'p_zug': pZug,
    't_hallo': tHallo,
    't_woher': tWoher,
    't_trinken': tTrinken,
    't_wochenende': tWochenende,
    't_helfen': tHelfen,
    't_warum': tWarum,
    't_lust': tLust,
    't_ausgefallen': tAusgefallen,
  };

  /// The gap and build cards' shared prompts, taken in turn.
  static const gapPrompts = [sFehlt, sPasst, sHier];
  static const buildPrompts = [sBau, sJetzt];

  /// His reactions, taken in turn so none comes twice running.
  static const right = [rGenau, rRichtig, rKlasse, rStimmt, rPerfekt, rSehrGut];
  static const wrong = [wNichtGanz, wKnifflig, wWeiter];
  static const unsure = [uMachtNichts, uAllesGut];

  /// The question of [item]; for a gap or build card, the [nth] (0-based)
  /// of its kind so far picks the shared prompt.
  static OnboardingLine promptFor(PlacementItem item, {int nth = 0}) =>
      switch (item.kind) {
        PlacementKind.gap => gapPrompts[nth % gapPrompts.length],
        PlacementKind.build => buildPrompts[nth % buildPrompts.length],
        _ => prompts[item.id]!,
      };

  /// How his estimate compares with the level they gave.
  static OnboardingLine comparing(CefrLevel estimate, CefrLevel self) {
    final a = estimate.index, b = self.index;
    return a == b ? same : (a > b ? higher : lower);
  }

  /// Every line, in the order they're first wanted.
  static const all = [
    offer,
    intro,
    decline,
    resultA0,
    resultA1,
    resultA2,
    resultB1,
    resultB2,
    same,
    higher,
    lower,
    pKaffee,
    pDrei,
    pHund,
    pBanane,
    pSchluessel,
    pZug,
    tHallo,
    tWoher,
    tTrinken,
    tWochenende,
    tHelfen,
    tWarum,
    tLust,
    tAusgefallen,
    sFehlt,
    sPasst,
    sHier,
    sBau,
    sJetzt,
    rGenau,
    rRichtig,
    rKlasse,
    rStimmt,
    rPerfekt,
    rSehrGut,
    wNichtGanz,
    wKnifflig,
    wWeiter,
    uMachtNichts,
    uAllesGut,
    mKniffliger,
    mLetzte,
    mFertig,
  ];
}
