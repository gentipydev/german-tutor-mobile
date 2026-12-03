import 'dart:ui' show Offset;

import '../learner/learner_profile.dart';
import '../live/viseme_track.dart';
import '../widgets/tutor_character.dart';

/// What Nico's face does at a moment of a line, besides his mouth: a mood he
/// takes on, a gesture, a glance away. They only move his brows, eyes, lids
/// and head: while he speaks, the lips are his voice's.
class FaceCue {
  const FaceCue(this.at, {this.mood, this.gesture, this.glance});

  /// ms into the line's clip. At 0 it comes as he starts, with no wait for
  /// the sound.
  final int at;

  /// Kept until the next one. Never a mood with a mouth of its own (a grin,
  /// a laugh): it would show in his pauses.
  final TutorMood? mood;

  /// On a stressed word, or in a pause (a blink).
  final TutorGesture? gesture;

  /// Where his eyes go for a moment, as in `TutorLook`, then back to the
  /// learner.
  final Offset? glance;
}

/// One thing Nico says during onboarding: the words, as he says them and as
/// the screen shows them, an English hint under them if any, the recording,
/// his mouth for it and the moments in it the screen times things to. Times
/// are ms into [clip].
///
/// The questions ([bridge], [level], [goals], [style]) wait for answers. The
/// replies ([levelReplies], [goalsReplies]) don't: they carry how he takes the
/// answer in before he speaks ([takesIn]) and what his face does as he does
/// ([face]), timed to the words. His reply to the last thing he asks is also
/// the closing line ([closing] after the styles, [levelClosings] after just
/// the level).
///
/// Each clip is one take of his live voice (GPT-Live `gpt-live-1`, `cedar`),
/// recorded and gain-matched to the greetings by
/// german-tutor-backend/scripts/record_greetings.py (line `onboarding_…`).
/// The mouths are timed like the greetings' (see greetings.dart): a forced
/// alignment of the take (wav2vec2 MMS) snapped to the clip's own 10 ms
/// frames, the voice's loudness and hiss read off the same frames.
/// test/screens/onboarding_lines_test.dart checks they still fit; a re-take
/// needs its line re-timed.
class OnboardingLine {
  const OnboardingLine({
    required this.text,
    required this.clip,
    required this.mouth,
    required this.end,
    this.hint,
    this.eyesBack,
    this.beat,
    this.chipsAt,
    this.takesIn,
    this.clearAt,
    this.face = const [],
  });

  final String text;

  /// The same in English, small, under it, for who may need it
  /// ([hintFor]): the bridge has one, as it comes before Nico knows the
  /// learner's level, and so has his reply to the beginners' goals. The
  /// questions are German only, which leaves their answers more room.
  final String? hint;

  /// The recording, a path under `assets/`.
  final String clip;

  final VisemeTrack mouth;

  /// He has said it: the voice has ended.
  final int end;

  /// Where his eyes come back from the answers to the learner, for the rest
  /// of the question.
  final int? eyesBack;

  /// The stressed word a question nods on.
  final int? beat;

  /// The word its answers come in on, when they come with his voice rather
  /// than with the words (the bridge's).
  final int? chipsAt;

  /// How he takes the answer in, without a word, before he replies with
  /// this: the mood and a nod or a tilt.
  final (TutorMood, TutorGesture)? takesIn;

  /// Where the question's words make way for this reply's: the pause after
  /// its first word, so the answers stay up (and can still be changed) until
  /// he has said it. Null clears them as he takes the answer in.
  final int? clearAt;

  /// What his face does as he says it, in time order.
  final List<FaceCue> face;

  /// "Bevor wir loslegen: Darf ich dich kurz kennenlernen?" (2.76 s)
  ///
  /// The bridge, right after the welcome: may he get to know the learner?
  /// The two answers come in on "Darf", and his eyes come back for
  /// "kennenlernen?".
  ///
  /// How it's said:
  /// - "Bevor": the lips together for the B, a short e, the v said as an f
  ///   (a hiss, teeth on the lip), a round o, and the r as an open a
  ///   ("Befoa").
  /// - "wir": w (teeth on the lip), a spread i, the r as an open a.
  /// - "loslegen": l, a round o, the s, and one run of the tongue into the
  ///   l of "legen" through a short gap; the e spread, the g borrowing it,
  ///   and a quick n.
  /// - The ":" is a pause (430 ms), his lips together.
  /// - "Darf": D, an open a that holds through the r ("Daaf"), the f's
  ///   hiss.
  /// - "ich dich": a short i and the soft ch, spread (ee), as in the
  ///   greetings; the d, then the same again.
  /// - "kurz": the k borrows the round u; the r is swallowed, then the tz.
  /// - "kennenlernen": the k borrows the e; nn, e, n and l are runs of the
  ///   tongue; the r of "lern" is an open a; the end is a syllabic n
  ///   ("lern'n").
  static const bridge = OnboardingLine(
    text: 'Bevor wir loslegen: Darf ich dich kurz kennenlernen?',
    hint: 'Before we start: may I get to know you a little?',
    clip: 'audio/onboarding/bridge.wav',
    // "Darf ich dich…": the answers come in.
    chipsAt: 1470,
    // "kennenlernen?" to the learner.
    eyesBack: 2120,
    end: 2710,
    mouth: VisemeTrack([
      (40, TutorViseme.bmp), // B
      (75, TutorViseme.wide), // e
      (120, TutorViseme.fv), // v (said f)
      (210, TutorViseme.round), // o
      (290, TutorViseme.open), // r
      (340, TutorViseme.fv), // w
      (365, TutorViseme.ee), // i
      (420, TutorViseme.open), // r
      (480, TutorViseme.tongue), // l
      (520, TutorViseme.round), // o
      (615, TutorViseme.tongue), // s, l
      (745, TutorViseme.wide), // e, g, e
      (965, TutorViseme.tongue), // n
      (1030, TutorViseme.closed), // the ":" pause
      (1460, TutorViseme.tongue), // D
      (1490, TutorViseme.open), // a, r
      (1580, TutorViseme.fv), // f
      (1620, TutorViseme.wide), // i
      (1690, TutorViseme.ee), // ch
      (1745, TutorViseme.tongue), // d
      (1770, TutorViseme.wide), // i
      (1820, TutorViseme.ee), // ch
      (1880, TutorViseme.round), // k, u, r
      (2040, TutorViseme.tongue), // tz
      (2120, TutorViseme.wide), // k, e
      (2200, TutorViseme.tongue), // nn
      (2290, TutorViseme.wide), // e
      (2335, TutorViseme.tongue), // n, l
      (2440, TutorViseme.wide), // e
      (2495, TutorViseme.open), // r
      (2555, TutorViseme.tongue), // n, e, n
      (2710, TutorViseme.closed),
    ]),
  );

  /// "Auf welchem Niveau bist du gerade in Deutsch?" (2.06 s)
  ///
  /// How it's said:
  /// - "Auf": the a closes to a u, then the f's hiss, which runs into the
  ///   w of "welchem" (both upper teeth on the lip).
  /// - "welchem": the ch is the soft palatal one, spread (ee), as in "Ich";
  ///   the lips close for the m, which hums into the N of "Niveau".
  /// - "Niveau" is "Niwo": i, the v (teeth on the lip), then one long round o.
  /// - "bist du": the lips close where the sound stops, before the b; the
  ///   s, t and d are one run of the tongue.
  /// - "gerade": the g borrows its schwa; the r borrows the a.
  /// - "in Deutsch": the n and the D are one tongue; "eu" is round; then t
  ///   and sch.
  static const level = OnboardingLine(
    text: 'Auf welchem Niveau bist du gerade in Deutsch?',
    clip: 'audio/onboarding/level.wav',
    // "bist du gerade in Deutsch?" to the learner.
    eyesBack: 870,
    end: 2000,
    mouth: VisemeTrack([
      (60, TutorViseme.open), // Au
      (85, TutorViseme.round), // (u)
      (105, TutorViseme.fv), // f, w
      (200, TutorViseme.wide), // e
      (255, TutorViseme.tongue), // l
      (275, TutorViseme.ee), // ch
      (355, TutorViseme.wide), // e
      (395, TutorViseme.bmp), // m
      (455, TutorViseme.tongue), // N
      (510, TutorViseme.ee), // i
      (570, TutorViseme.fv), // v
      (650, TutorViseme.round), // eau
      (870, TutorViseme.bmp), // b
      (920, TutorViseme.wide), // i
      (975, TutorViseme.tongue), // s, t, d
      (1115, TutorViseme.round), // u
      (1190, TutorViseme.wide), // g, e
      (1275, TutorViseme.open), // r, a
      (1465, TutorViseme.tongue), // d
      (1490, TutorViseme.wide), // e, i
      (1630, TutorViseme.tongue), // n, D
      (1705, TutorViseme.round), // eu
      (1875, TutorViseme.tongue), // t
      (1910, TutorViseme.sh), // sch
      (2000, TutorViseme.closed),
    ]),
  );

  /// "Wofür möchtest du Deutsch vor allem nutzen?" (2.36 s)
  ///
  /// How it's said:
  /// - "Wofür": w, a round o, the f's hiss, a round ü, and the r as an open
  ///   a ("Wofüa").
  /// - "möchtest": the lips close for the m, round for the ö; the soft ch
  ///   (ee), t, a short schwa, then s and t.
  /// - "du Deutsch": the t and d are one tongue; "eu" is round; t, sch.
  /// - "vor allem": the v is an f; o, then an open "a" through the glottal
  ///   stop into "allem"; ll, a schwa, and a long hummed m.
  /// - "nutzen": n, a round u, tz, and a syllabic n ("nutz'n").
  static const goals = OnboardingLine(
    text: 'Wofür möchtest du Deutsch vor allem nutzen?',
    clip: 'audio/onboarding/goals.wav',
    // "Deutsch vor allem nutzen?" to the learner.
    eyesBack: 1015,
    end: 2310,
    mouth: VisemeTrack([
      (30, TutorViseme.fv), // W
      (70, TutorViseme.round), // o
      (215, TutorViseme.fv), // f
      (335, TutorViseme.round), // ü
      (410, TutorViseme.open), // r
      (480, TutorViseme.bmp), // m
      (525, TutorViseme.round), // ö
      (635, TutorViseme.ee), // ch
      (680, TutorViseme.tongue), // t
      (740, TutorViseme.wide), // e
      (780, TutorViseme.tongue), // s, t, d
      (895, TutorViseme.round), // u
      (1015, TutorViseme.tongue), // D
      (1035, TutorViseme.round), // eu
      (1250, TutorViseme.tongue), // t
      (1275, TutorViseme.sh), // sch
      (1385, TutorViseme.fv), // v
      (1450, TutorViseme.round), // o
      (1500, TutorViseme.open), // r, a
      (1695, TutorViseme.tongue), // ll
      (1755, TutorViseme.wide), // e
      (1800, TutorViseme.bmp), // m
      (1925, TutorViseme.tongue), // n
      (1955, TutorViseme.round), // u
      (2025, TutorViseme.tongue), // tz, en
      (2310, TutorViseme.closed),
    ]),
  );

  /// "Wie lernst du am liebsten?" (1.46 s)
  ///
  /// How it's said:
  /// - "Wie": w, then a long spread ie.
  /// - "lernst": l, e (the r keeps it), then n, s, t and the d of "du",
  ///   one run of the tongue.
  /// - "du am": a round u, an open a, the lips closed for the hummed m.
  /// - "liebsten": l, a long ie, the lips pressed for the b (said p), then
  ///   s, t and a syllabic n.
  static const style = OnboardingLine(
    text: 'Wie lernst du am liebsten?',
    clip: 'audio/onboarding/style.wav',
    // "du am liebsten?" to the learner.
    eyesBack: 710,
    // "am LIEBsten".
    beat: 1000,
    end: 1400,
    mouth: VisemeTrack([
      (55, TutorViseme.fv), // W
      (130, TutorViseme.ee), // ie
      (300, TutorViseme.tongue), // l
      (360, TutorViseme.wide), // e, r
      (490, TutorViseme.tongue), // n, s, t, d
      (710, TutorViseme.round), // u
      (790, TutorViseme.open), // a
      (905, TutorViseme.bmp), // m
      (1000, TutorViseme.tongue), // l
      (1040, TutorViseme.ee), // ie
      (1100, TutorViseme.bmp), // b
      (1140, TutorViseme.tongue), // s, t, n
      (1400, TutorViseme.closed),
    ]),
  );

  // His replies, the closing lines among them, timed like the questions: a
  // forced alignment of each clip, then a phone alignment on its 10 ms frames (which
  // came out a median 10 ms from the questions' hand timing), then by eye
  // where a boundary was soft. How they're said, besides the questions'
  // rules:
  // - "r" after a vowel is an open a ("wir" = "wia"), except in "Schritt",
  //   "bringen" and "Gespräche", where it borrows the vowel after it; the
  //   first st and sp of a word are a sch.
  // - "-en" is a syllabic n: a run of the tongue into the next sound.
  // - ei and au are two shapes, the second where the glide gets there.
  // - A pause closes his lips; one of 450 ms or more then gives the mouth
  //   back to his smile (rest) until just before he goes on.
  // - Each ends in his smile (wide, quiet), the f of "auf" or "Kopf" first:
  //   it's where every mood he ends in has the corners of his mouth, so
  //   nothing moves when his voice lets go of it.
  //
  // On screen, spaces that don't break keep small words with what they belong
  // to ("von Grund auf"), and a dash is the German one (–).

  /// "Perfekt… dann starten wir ganz entspannt von Grund auf." (3.46 s)
  ///
  /// To a complete beginner: encouraging (its own gentle nods come in the
  /// pause), reassuring for "ganz entspannt", with a nod on it.
  static const levelA0 = OnboardingLine(
    text: 'Perfekt… dann starten wir ganz entspannt von\u00A0Grund\u00A0auf.',
    clip: 'audio/onboarding/level_a0.wav',
    takesIn: (TutorMood.encouraging, TutorGesture.nod),
    clearAt: 480,
    end: 3300,
    face: [
      FaceCue(1900, mood: TutorMood.reassuring),
      FaceCue(2450, gesture: TutorGesture.nod), // entSPANNT
      FaceCue(3000, mood: TutorMood.encouraging),
    ],
    mouth: VisemeTrack([
      (45, TutorViseme.bmp), // P
      (95, TutorViseme.wide), // e, r
      (165, TutorViseme.fv), // f
      (245, TutorViseme.wide), // e, k
      (425, TutorViseme.tongue), // t
      (535, TutorViseme.closed), // the "…" pause
      (685, TutorViseme.rest), // his smile
      (1160, TutorViseme.tongue), // d
      (1190, TutorViseme.open), // a
      (1270, TutorViseme.tongue), // nn
      (1345, TutorViseme.sh), // s
      (1440, TutorViseme.tongue), // t
      (1490, TutorViseme.open), // a, r
      (1640, TutorViseme.tongue), // t, en
      (1765, TutorViseme.fv), // w
      (1800, TutorViseme.ee), // i
      (1865, TutorViseme.open), // r, g, a
      (2125, TutorViseme.tongue), // n, z
      (2260, TutorViseme.wide), // e
      (2335, TutorViseme.tongue), // n, t
      (2385, TutorViseme.sh), // s
      (2480, TutorViseme.bmp), // p
      (2545, TutorViseme.open), // a
      (2625, TutorViseme.tongue), // nn, t
      (2715, TutorViseme.fv), // v
      (2795, TutorViseme.round), // o
      (2850, TutorViseme.tongue), // n
      (2940, TutorViseme.round), // G, r, u
      (3065, TutorViseme.tongue), // n, d
      (3150, TutorViseme.open), // a
      (3275, TutorViseme.round), // u
      (3310, TutorViseme.fv), // f
      (3385, TutorViseme.wide), // his smile
    ]),
  );

  /// "Super… auf deinen Grundlagen bauen wir jetzt Schritt für Schritt
  /// auf." (4.74 s)
  ///
  /// Encouraging, its own nods in the pause; a brow flash on "bauen", a nod
  /// on the first "Schritt" and the brows again on the second.
  static const levelA1 = OnboardingLine(
    text:
        'Super… auf deinen Grundlagen bauen wir jetzt '
        'Schritt\u00A0für\u00A0Schritt\u00A0auf.',
    clip: 'audio/onboarding/level_a1.wav',
    takesIn: (TutorMood.encouraging, TutorGesture.nod),
    clearAt: 500,
    end: 4560,
    face: [
      FaceCue(2400, gesture: TutorGesture.browFlash), // BAUen
      FaceCue(3460, gesture: TutorGesture.nod), // SCHRITT
      FaceCue(4030, gesture: TutorGesture.browFlash), // SCHRITT
    ],
    mouth: VisemeTrack([
      (45, TutorViseme.tongue), // S
      (170, TutorViseme.round), // u
      (280, TutorViseme.bmp), // p
      (355, TutorViseme.open), // er
      (510, TutorViseme.closed), // the "…" pause
      (660, TutorViseme.rest), // his smile
      (1150, TutorViseme.open), // a
      (1210, TutorViseme.round), // u
      (1250, TutorViseme.fv), // f
      (1315, TutorViseme.tongue), // d
      (1395, TutorViseme.open), // e
      (1480, TutorViseme.ee), // i
      (1520, TutorViseme.tongue), // n, en
      (1695, TutorViseme.round), // G, r, u
      (1840, TutorViseme.tongue), // n, d, l
      (2030, TutorViseme.open), // a, g
      (2155, TutorViseme.wide), // e
      (2190, TutorViseme.tongue), // n
      (2440, TutorViseme.bmp), // b
      (2465, TutorViseme.open), // a
      (2560, TutorViseme.round), // u
      (2600, TutorViseme.tongue), // en
      (2705, TutorViseme.fv), // w
      (2735, TutorViseme.ee), // i
      (2815, TutorViseme.open), // r
      (2850, TutorViseme.ee), // j
      (2890, TutorViseme.wide), // e
      (2965, TutorViseme.tongue), // t, z, t
      (3090, TutorViseme.closed), // a breath
      (3410, TutorViseme.sh), // Sch
      (3555, TutorViseme.wide), // r, i
      (3645, TutorViseme.tongue), // tt
      (3720, TutorViseme.fv), // f
      (3850, TutorViseme.round), // ü
      (3915, TutorViseme.open), // r
      (3950, TutorViseme.sh), // Sch
      (4085, TutorViseme.wide), // r, i
      (4195, TutorViseme.tongue), // tt
      (4395, TutorViseme.open), // a
      (4470, TutorViseme.round), // u
      (4560, TutorViseme.fv), // f
      (4640, TutorViseme.wide), // his smile
    ]),
  );

  /// "Klasse… da können wir gleich mit echten Sätzen anfangen." (3.47 s)
  ///
  /// Happy with closed lips (welcome, which blinks twice by itself on
  /// "Klasse"); a brow flash on "gleich", a nod on "echten".
  static const levelA2 = OnboardingLine(
    text: 'Klasse… da können wir gleich mit\u00A0echten Sätzen anfangen.',
    clip: 'audio/onboarding/level_a2.wav',
    takesIn: (TutorMood.welcome, TutorGesture.nod),
    clearAt: 590,
    end: 3410,
    face: [
      FaceCue(1600, gesture: TutorGesture.browFlash), // GLEICH
      FaceCue(2350, gesture: TutorGesture.nod), // ECHten
    ],
    mouth: VisemeTrack([
      (45, TutorViseme.tongue), // K, l
      (190, TutorViseme.open), // a
      (300, TutorViseme.tongue), // ss
      (430, TutorViseme.wide), // e
      (610, TutorViseme.closed), // the "…" pause
      (760, TutorViseme.rest), // his smile
      (1180, TutorViseme.tongue), // d
      (1205, TutorViseme.open), // a
      (1255, TutorViseme.round), // k, ö
      (1390, TutorViseme.tongue), // nn, en
      (1485, TutorViseme.fv), // w
      (1510, TutorViseme.ee), // i
      (1565, TutorViseme.open), // r
      (1605, TutorViseme.tongue), // g, l
      (1690, TutorViseme.open), // e
      (1800, TutorViseme.ee), // i, ch
      (1960, TutorViseme.closed), // a breath
      (2200, TutorViseme.bmp), // m
      (2230, TutorViseme.wide), // i
      (2290, TutorViseme.tongue), // t
      (2405, TutorViseme.wide), // e
      (2470, TutorViseme.ee), // ch
      (2550, TutorViseme.tongue), // t, en, S
      (2730, TutorViseme.wide), // ä
      (2815, TutorViseme.tongue), // tz, en
      (2985, TutorViseme.open), // a
      (3070, TutorViseme.tongue), // n
      (3125, TutorViseme.fv), // f
      (3210, TutorViseme.open), // a, ng
      (3300, TutorViseme.wide), // en, dying away into his smile
    ]),
  );

  /// "Stark… ab jetzt bringen wir noch mehr Fluss in deine Gespräche."
  /// (3.64 s)
  ///
  /// A nod as he takes it in; his smile comes with the praise, happy with
  /// closed lips (welcome: its brows go up as he says "Stark"); a brow
  /// flash on "jetzt", a nod on "Fluss".
  static const levelB1 = OnboardingLine(
    text:
        'Stark… ab jetzt bringen wir noch mehr Fluss '
        'in\u00A0deine\u00A0Gespräche.',
    clip: 'audio/onboarding/level_b1.wav',
    takesIn: (TutorMood.attentive, TutorGesture.nod),
    clearAt: 410,
    end: 3510,
    face: [
      FaceCue(0, mood: TutorMood.welcome), // STARK
      FaceCue(1180, gesture: TutorGesture.browFlash), // JETZT
      FaceCue(2420, gesture: TutorGesture.nod), // FLUSS
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.sh), // S
      (130, TutorViseme.tongue), // t
      (180, TutorViseme.open), // a, r, k
      (435, TutorViseme.closed), // the "…" pause
      (585, TutorViseme.rest), // his smile
      (1030, TutorViseme.open), // a
      (1150, TutorViseme.bmp), // b
      (1190, TutorViseme.ee), // j
      (1250, TutorViseme.wide), // e
      (1345, TutorViseme.tongue), // t, z, t
      (1525, TutorViseme.bmp), // b
      (1570, TutorViseme.wide), // r, i, ng
      (1745, TutorViseme.tongue), // en
      (1825, TutorViseme.fv), // w
      (1850, TutorViseme.ee), // i
      (1885, TutorViseme.open), // r
      (1910, TutorViseme.tongue), // n
      (1960, TutorViseme.round), // o, ch
      (2100, TutorViseme.bmp), // m
      (2180, TutorViseme.wide), // e
      (2270, TutorViseme.open), // r
      (2360, TutorViseme.fv), // F
      (2455, TutorViseme.tongue), // l
      (2510, TutorViseme.round), // u
      (2600, TutorViseme.tongue), // ss
      (2700, TutorViseme.wide), // i
      (2770, TutorViseme.tongue), // n, d
      (2855, TutorViseme.open), // e
      (2940, TutorViseme.ee), // i
      (2970, TutorViseme.tongue), // n
      (2995, TutorViseme.wide), // e, G, e
      (3140, TutorViseme.sh), // s
      (3190, TutorViseme.bmp), // p
      (3270, TutorViseme.wide), // r, ä
      (3410, TutorViseme.ee), // ch
      (3480, TutorViseme.wide), // e, dying away into his smile
    ]),
  );

  /// "Sehr gut… dann feilen wir an Ausdruck, Tempo und feinen Nuancen."
  /// (4.02 s)
  ///
  /// A tilt and a blink as he takes it in, then proud: its own content blink
  /// and slow nods come in the pause. A beat for each of the three: the
  /// brows, a nod, a tilt with delighted's raised brows (welcome).
  static const levelB2 = OnboardingLine(
    text:
        'Sehr gut… dann feilen wir an\u00A0Ausdruck, Tempo '
        'und\u00A0feinen\u00A0Nuancen.',
    clip: 'audio/onboarding/level_b2.wav',
    takesIn: (TutorMood.attentive, TutorGesture.tilt),
    clearAt: 540,
    end: 3950,
    face: [
      FaceCue(0, mood: TutorMood.proud),
      FaceCue(1740, gesture: TutorGesture.browFlash), // AUSdruck
      FaceCue(2460, gesture: TutorGesture.nod), // TEMpo
      FaceCue(3140, gesture: TutorGesture.tilt), // FEInen Nuancen
      FaceCue(3480, mood: TutorMood.welcome),
    ],
    mouth: VisemeTrack([
      (45, TutorViseme.tongue), // S
      (120, TutorViseme.wide), // e
      (230, TutorViseme.open), // r
      (275, TutorViseme.round), // g, u
      (480, TutorViseme.tongue), // t
      (575, TutorViseme.closed), // the "…" pause
      (725, TutorViseme.rest), // his smile
      (1040, TutorViseme.tongue), // d
      (1070, TutorViseme.open), // a
      (1110, TutorViseme.tongue), // nn
      (1180, TutorViseme.fv), // f
      (1260, TutorViseme.open), // e
      (1375, TutorViseme.ee), // i
      (1435, TutorViseme.tongue), // l, en
      (1615, TutorViseme.fv), // w
      (1640, TutorViseme.ee), // i
      (1690, TutorViseme.open), // r, a
      (1770, TutorViseme.tongue), // n
      (1810, TutorViseme.open), // A
      (1950, TutorViseme.round), // u
      (2000, TutorViseme.tongue), // s, d
      (2180, TutorViseme.round), // r, u, ck
      (2305, TutorViseme.closed), // a breath
      (2480, TutorViseme.tongue), // T
      (2530, TutorViseme.wide), // e
      (2610, TutorViseme.bmp), // m, p
      (2700, TutorViseme.round), // o, u
      (3030, TutorViseme.tongue), // n, d
      (3115, TutorViseme.fv), // f
      (3200, TutorViseme.open), // e
      (3290, TutorViseme.ee), // i
      (3335, TutorViseme.tongue), // n, en, N
      (3520, TutorViseme.round), // u
      (3595, TutorViseme.open), // an
      (3745, TutorViseme.tongue), // c, en
      (3950, TutorViseme.wide), // his smile
    ]),
  );

  /// "Beeindruckend… da unterhalten wir uns auf Augenhöhe und gehen ins
  /// Detail." (4.59 s)
  ///
  /// A tilt and a blink as he takes it in, then proud, his brows going up
  /// as he says "Beeindruckend": its own content blink and slow nods come in
  /// the pause. Delighted's raised brows with closed lips (welcome) and a
  /// tilt on "Augenhöhe"; a nod on "Detail".
  static const levelC1 = OnboardingLine(
    text:
        'Beeindruckend… da unterhalten wir uns auf\u00A0Augenhöhe '
        'und gehen ins\u00A0Detail.',
    clip: 'audio/onboarding/level_c1.wav',
    takesIn: (TutorMood.attentive, TutorGesture.tilt),
    clearAt: 650,
    end: 4520,
    face: [
      FaceCue(0, mood: TutorMood.proud),
      FaceCue(190, gesture: TutorGesture.browFlash), // BeEINdruckend
      FaceCue(2400, mood: TutorMood.welcome),
      FaceCue(2480, gesture: TutorGesture.tilt), // AUgenhöhe
      FaceCue(4250, gesture: TutorGesture.nod), // DeTAIL
    ],
    mouth: VisemeTrack([
      (45, TutorViseme.bmp), // B
      (65, TutorViseme.wide), // e
      (95, TutorViseme.open), // e
      (190, TutorViseme.ee), // i
      (255, TutorViseme.tongue), // n, d
      (345, TutorViseme.round), // r, u, ck
      (540, TutorViseme.wide), // e
      (585, TutorViseme.tongue), // n, d
      (705, TutorViseme.closed), // the "…" pause
      (855, TutorViseme.rest), // his smile
      (1320, TutorViseme.tongue), // d
      (1355, TutorViseme.open), // a
      (1480, TutorViseme.round), // u
      (1530, TutorViseme.tongue), // n, t
      (1600, TutorViseme.open), // er, h, a
      (1820, TutorViseme.tongue), // l, t, en
      (1985, TutorViseme.fv), // w
      (2010, TutorViseme.ee), // i
      (2055, TutorViseme.open), // r
      (2080, TutorViseme.round), // u
      (2180, TutorViseme.tongue), // n, s
      (2320, TutorViseme.open), // a
      (2420, TutorViseme.round), // u
      (2450, TutorViseme.fv), // f
      (2500, TutorViseme.open), // A
      (2655, TutorViseme.round), // u, g
      (2715, TutorViseme.tongue), // en
      (2885, TutorViseme.round), // h, ö
      (3020, TutorViseme.wide), // e
      (3120, TutorViseme.closed), // a breath
      (3270, TutorViseme.rest), // his smile
      (3550, TutorViseme.round), // u
      (3590, TutorViseme.tongue), // n, d
      (3740, TutorViseme.wide), // g, e
      (3885, TutorViseme.tongue), // en
      (3940, TutorViseme.wide), // i
      (4020, TutorViseme.tongue), // n, s, D
      (4210, TutorViseme.wide), // e
      (4260, TutorViseme.tongue), // t
      (4330, TutorViseme.open), // a
      (4415, TutorViseme.ee), // i
      (4520, TutorViseme.wide), // his smile
    ]),
  );

  /// "Toll! Das ist ein guter Plan. Wir lernen zusammen." (4.07 s)
  ///
  /// His reply to the goals for A0 to A2, whatever was picked, in words a
  /// beginner knows and said slowly. Encouraging; a nod on "Plan", a blink in
  /// the pause before "Wir", the brows on "zusammen". A0 and A1 also get it in
  /// English ([hintFor]).
  static const goalsReplyA = OnboardingLine(
    text: 'Toll! Das ist ein guter Plan. Wir lernen zusammen.',
    hint: "Great! That's a good plan. We'll learn together.",
    clip: 'audio/onboarding/goals_reply_a.wav',
    takesIn: (TutorMood.encouraging, TutorGesture.nod),
    end: 3970,
    face: [
      FaceCue(1890, gesture: TutorGesture.nod), // PLAN
      FaceCue(2640, gesture: TutorGesture.blink),
      FaceCue(3540, gesture: TutorGesture.browFlash), // zuSAMmen
    ],
    mouth: VisemeTrack([
      (30, TutorViseme.tongue), // T
      (80, TutorViseme.round), // o
      (210, TutorViseme.tongue), // ll
      (360, TutorViseme.closed), // the "!" pause
      (510, TutorViseme.rest), // his smile
      (770, TutorViseme.tongue), // d
      (820, TutorViseme.open), // a
      (940, TutorViseme.tongue), // s
      (1050, TutorViseme.wide), // i
      (1110, TutorViseme.tongue), // s, t
      (1270, TutorViseme.open), // e
      (1340, TutorViseme.ee), // i
      (1380, TutorViseme.tongue), // n
      (1490, TutorViseme.round), // g, u
      (1640, TutorViseme.tongue), // t
      (1730, TutorViseme.open), // e, r
      (1820, TutorViseme.bmp), // P
      (1930, TutorViseme.tongue), // l
      (1980, TutorViseme.open), // a
      (2170, TutorViseme.tongue), // n
      (2310, TutorViseme.closed), // the "." pause
      (2460, TutorViseme.rest), // his smile
      (2930, TutorViseme.fv), // W
      (2980, TutorViseme.ee), // i
      (3090, TutorViseme.open), // r
      (3150, TutorViseme.tongue), // l
      (3200, TutorViseme.wide), // e
      (3280, TutorViseme.open), // r
      (3345, TutorViseme.tongue), // n, e, n, z
      (3570, TutorViseme.round), // u
      (3640, TutorViseme.tongue), // s
      (3690, TutorViseme.open), // a
      (3770, TutorViseme.bmp), // mm
      (3870, TutorViseme.tongue), // en
      (3990, TutorViseme.wide), // his smile
    ]),
  );

  /// "Schön! Wenn man weiß, wofür man lernt, bleibt man viel leichter dran.
  /// Das behalte ich im Kopf." (6.32 s)
  ///
  /// His reply to the goals for B1 and B2. Happy with closed lips (welcome),
  /// a brow flash on "weiß", a thoughtful glance up and aside on "wofür man
  /// lernt", back behind a blink; a nod on "leichter", the brows on "dran";
  /// encouraging for what he keeps in mind, a nod on "behalte", the brows on
  /// "Kopf".
  static const goalsReplyB = OnboardingLine(
    text:
        'Schön! Wenn man weiß, wofür man lernt, bleibt man viel leichter '
        'dran. Das behalte ich im\u00A0Kopf.',
    clip: 'audio/onboarding/goals_reply_b.wav',
    takesIn: (TutorMood.welcome, TutorGesture.nod),
    end: 6200,
    face: [
      FaceCue(1490, gesture: TutorGesture.browFlash), // WEISS
      FaceCue(1700, glance: Offset(0.45, 0.35)),
      FaceCue(2700, gesture: TutorGesture.blink),
      FaceCue(3640, gesture: TutorGesture.nod), // LEICHter
      FaceCue(4200, gesture: TutorGesture.browFlash), // DRAN
      FaceCue(4560, mood: TutorMood.encouraging),
      FaceCue(4750, gesture: TutorGesture.blink),
      FaceCue(5440, gesture: TutorGesture.nod), // beHALte
      FaceCue(6000, gesture: TutorGesture.browFlash), // KOPF
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.sh), // Sch
      (180, TutorViseme.round), // ö
      (280, TutorViseme.tongue), // n
      (450, TutorViseme.closed), // the "!" pause
      (600, TutorViseme.rest), // his smile
      (1095, TutorViseme.fv), // w
      (1145, TutorViseme.wide), // e
      (1185, TutorViseme.tongue), // nn
      (1215, TutorViseme.bmp), // m
      (1245, TutorViseme.open), // a
      (1300, TutorViseme.tongue), // n
      (1400, TutorViseme.fv), // w
      (1445, TutorViseme.open), // e
      (1530, TutorViseme.ee), // i
      (1610, TutorViseme.tongue), // ß
      (1680, TutorViseme.fv), // w
      (1770, TutorViseme.round), // o
      (1840, TutorViseme.fv), // f
      (1970, TutorViseme.round), // ü
      (2035, TutorViseme.open), // r
      (2075, TutorViseme.bmp), // m
      (2120, TutorViseme.open), // a
      (2190, TutorViseme.tongue), // n, l
      (2320, TutorViseme.wide), // e, r
      (2470, TutorViseme.tongue), // n, t
      (2600, TutorViseme.closed), // a breath
      (2985, TutorViseme.bmp), // b
      (3020, TutorViseme.tongue), // l
      (3050, TutorViseme.open), // e
      (3120, TutorViseme.ee), // i
      (3205, TutorViseme.bmp), // b, t, m
      (3310, TutorViseme.open), // a
      (3340, TutorViseme.tongue), // n
      (3430, TutorViseme.fv), // v
      (3590, TutorViseme.ee), // ie
      (3700, TutorViseme.tongue), // l, l
      (3830, TutorViseme.open), // e
      (3900, TutorViseme.ee), // i, ch
      (4020, TutorViseme.tongue), // t
      (4090, TutorViseme.open), // e, r
      (4170, TutorViseme.tongue), // d, r
      (4290, TutorViseme.open), // a
      (4350, TutorViseme.tongue), // n
      (4490, TutorViseme.closed), // the "." pause
      (4640, TutorViseme.rest), // his smile
      (5130, TutorViseme.tongue), // D
      (5170, TutorViseme.open), // a
      (5260, TutorViseme.tongue), // s
      (5320, TutorViseme.bmp), // b
      (5405, TutorViseme.wide), // e
      (5470, TutorViseme.open), // h, a
      (5620, TutorViseme.tongue), // l, t
      (5710, TutorViseme.wide), // e, i
      (5800, TutorViseme.ee), // ch
      (5855, TutorViseme.wide), // i
      (5905, TutorViseme.bmp), // m
      (5985, TutorViseme.round), // K, o
      (6110, TutorViseme.bmp), // p
      (6180, TutorViseme.fv), // f
      (6280, TutorViseme.wide), // his smile
    ]),
  );

  /// "Wer weiß, wofür er lernt, ist schon halb am Ziel. Genau daran knüpfen
  /// wir an – ich behalte es stets im Hinterkopf." (6.99 s)
  ///
  /// His reply to the goals for C1+, as between equals. A tilt and a blink as
  /// he takes it in, then proud, its own content blink and slow nods in the
  /// pauses; the brows on "wofür" and "behalte", a nod on "Ziel" and on
  /// "genau", a tilt on "knüpfen", the warm smile from there, and a nod on
  /// "Hinterkopf".
  static const goalsReplyC = OnboardingLine(
    text:
        'Wer weiß, wofür er lernt, ist schon halb am\u00A0Ziel. Genau daran '
        'knüpfen wir an\u00A0– ich behalte es stets im\u00A0Hinterkopf.',
    clip: 'audio/onboarding/goals_reply_c.wav',
    takesIn: (TutorMood.attentive, TutorGesture.tilt),
    end: 6760,
    face: [
      FaceCue(0, mood: TutorMood.proud),
      FaceCue(480, gesture: TutorGesture.browFlash), // woFÜR
      FaceCue(2260, gesture: TutorGesture.nod), // ZIEL
      FaceCue(3000, gesture: TutorGesture.blink),
      FaceCue(3420, gesture: TutorGesture.nod), // geNAU
      FaceCue(4060, gesture: TutorGesture.tilt), // KNÜPfen
      FaceCue(4300, mood: TutorMood.welcome),
      FaceCue(5500, gesture: TutorGesture.browFlash), // beHALte
      FaceCue(6370, gesture: TutorGesture.nod), // HINterkopf
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.fv), // W
      (80, TutorViseme.wide), // e
      (130, TutorViseme.open), // r
      (175, TutorViseme.fv), // w
      (220, TutorViseme.open), // e
      (340, TutorViseme.ee), // i
      (400, TutorViseme.tongue), // ß
      (470, TutorViseme.fv), // w
      (540, TutorViseme.round), // o
      (590, TutorViseme.fv), // f
      (700, TutorViseme.round), // ü
      (745, TutorViseme.open), // r
      (815, TutorViseme.wide), // e
      (870, TutorViseme.open), // r
      (905, TutorViseme.tongue), // l
      (1000, TutorViseme.wide), // e, r
      (1180, TutorViseme.tongue), // n, t
      (1460, TutorViseme.wide), // i
      (1490, TutorViseme.tongue), // s, t
      (1590, TutorViseme.sh), // sch
      (1660, TutorViseme.round), // o
      (1720, TutorViseme.tongue), // n
      (1780, TutorViseme.open), // h, a
      (1960, TutorViseme.tongue), // l
      (2040, TutorViseme.bmp), // b
      (2080, TutorViseme.open), // a
      (2160, TutorViseme.bmp), // m
      (2235, TutorViseme.tongue), // Z
      (2400, TutorViseme.ee), // ie
      (2510, TutorViseme.tongue), // l
      (2635, TutorViseme.closed), // the "." pause
      (2785, TutorViseme.rest), // his smile
      (3320, TutorViseme.wide), // g, e
      (3380, TutorViseme.tongue), // n
      (3440, TutorViseme.open), // a
      (3550, TutorViseme.round), // u
      (3600, TutorViseme.tongue), // d
      (3640, TutorViseme.open), // a, r, a
      (3840, TutorViseme.tongue), // n, k, n
      (4030, TutorViseme.round), // ü
      (4090, TutorViseme.bmp), // p
      (4120, TutorViseme.fv), // f
      (4200, TutorViseme.tongue), // en
      (4285, TutorViseme.fv), // w
      (4320, TutorViseme.ee), // i
      (4380, TutorViseme.open), // r, a
      (4550, TutorViseme.tongue), // n
      (4645, TutorViseme.closed), // the "–" pause
      (4795, TutorViseme.rest), // his smile
      (5330, TutorViseme.wide), // i
      (5390, TutorViseme.ee), // ch
      (5450, TutorViseme.bmp), // b
      (5520, TutorViseme.wide), // e
      (5580, TutorViseme.open), // h, a
      (5700, TutorViseme.tongue), // l, t
      (5780, TutorViseme.wide), // e, e
      (5885, TutorViseme.tongue), // s
      (5945, TutorViseme.sh), // s
      (6000, TutorViseme.tongue), // t
      (6065, TutorViseme.wide), // e
      (6190, TutorViseme.tongue), // t, s
      (6290, TutorViseme.wide), // i
      (6350, TutorViseme.bmp), // m
      (6390, TutorViseme.wide), // h, i
      (6450, TutorViseme.tongue), // n, t
      (6550, TutorViseme.open), // e, r
      (6620, TutorViseme.round), // k, o
      (6755, TutorViseme.bmp), // p
      (6815, TutorViseme.fv), // f
      (6855, TutorViseme.wide), // his smile
    ]),
  );

  /// "Wunderbar… jetzt habe ich ein gutes Bild von dir und passe mich deinem
  /// Lernstil an. Dann können wir gerne loslegen!" (7.23 s)
  ///
  /// The closing line after all three questions: his reply to the styles,
  /// whatever was picked, and that he has what he needs; "loslegen" answers
  /// the bridge's "Bevor wir loslegen". Proud, his brows going up as he says
  /// "Wunderbar", its own content blink and slow nods in the first pause; a
  /// glance up and aside, as if at the picture he
  /// has, and back behind a blink for "dir", the brows on it; a nod on
  /// "Lernstil"; his warm smile in the pause before "Dann", and a nod on
  /// "loslegen".
  static const closing = OnboardingLine(
    text:
        'Wunderbar… jetzt habe ich ein gutes Bild von\u00A0dir und passe '
        'mich deinem Lernstil\u00A0an. Dann können wir gerne loslegen!',
    clip: 'audio/onboarding/closing.wav',
    takesIn: (TutorMood.encouraging, TutorGesture.nod),
    end: 7170,
    face: [
      FaceCue(0, mood: TutorMood.proud),
      FaceCue(130, gesture: TutorGesture.browFlash), // WUNderbar
      FaceCue(1650, glance: Offset(-0.45, 0.35)),
      FaceCue(2540, gesture: TutorGesture.blink),
      FaceCue(2620, gesture: TutorGesture.browFlash), // DIR
      FaceCue(4110, gesture: TutorGesture.nod), // LERNstil
      FaceCue(5000, mood: TutorMood.welcome),
      FaceCue(6480, gesture: TutorGesture.nod), // LOSlegen
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.fv), // W
      (90, TutorViseme.round), // u
      (160, TutorViseme.tongue), // n, d
      (270, TutorViseme.open), // er
      (380, TutorViseme.bmp), // b
      (410, TutorViseme.open), // a, r
      (635, TutorViseme.closed), // the "…" pause
      (785, TutorViseme.rest), // his smile
      (1115, TutorViseme.ee), // j
      (1165, TutorViseme.wide), // e
      (1225, TutorViseme.tongue), // t, z, t
      (1385, TutorViseme.open), // h, a
      (1465, TutorViseme.bmp), // b
      (1505, TutorViseme.wide), // e, i
      (1560, TutorViseme.ee), // ch
      (1610, TutorViseme.open), // e
      (1675, TutorViseme.ee), // i
      (1705, TutorViseme.tongue), // n
      (1770, TutorViseme.round), // g, u
      (1910, TutorViseme.tongue), // t
      (1945, TutorViseme.wide), // e
      (2000, TutorViseme.tongue), // s
      (2050, TutorViseme.bmp), // B
      (2130, TutorViseme.wide), // i
      (2210, TutorViseme.tongue), // l, d
      (2325, TutorViseme.fv), // v
      (2425, TutorViseme.round), // o
      (2500, TutorViseme.tongue), // n, d
      (2585, TutorViseme.ee), // i
      (2715, TutorViseme.open), // r
      (2860, TutorViseme.closed), // a breath
      (3185, TutorViseme.round), // u
      (3240, TutorViseme.tongue), // n, d
      (3290, TutorViseme.bmp), // p
      (3335, TutorViseme.open), // a
      (3460, TutorViseme.tongue), // ss
      (3540, TutorViseme.wide), // e
      (3575, TutorViseme.bmp), // m
      (3625, TutorViseme.wide), // i
      (3690, TutorViseme.ee), // ch
      (3750, TutorViseme.tongue), // d
      (3835, TutorViseme.open), // e
      (3945, TutorViseme.ee), // i
      (3980, TutorViseme.tongue), // n, e
      (4050, TutorViseme.bmp), // m
      (4150, TutorViseme.tongue), // L
      (4185, TutorViseme.wide), // e, r
      (4315, TutorViseme.tongue), // n
      (4375, TutorViseme.sh), // s
      (4490, TutorViseme.tongue), // t
      (4525, TutorViseme.ee), // i
      (4600, TutorViseme.tongue), // l
      (4715, TutorViseme.open), // a
      (4775, TutorViseme.tongue), // n
      (4915, TutorViseme.closed), // the "." pause
      (5065, TutorViseme.rest), // his smile
      (5595, TutorViseme.tongue), // d
      (5630, TutorViseme.open), // a
      (5705, TutorViseme.tongue), // nn
      (5790, TutorViseme.round), // k, ö
      (5915, TutorViseme.tongue), // nn, en
      (6075, TutorViseme.fv), // w
      (6105, TutorViseme.ee), // i
      (6175, TutorViseme.open), // r
      (6225, TutorViseme.wide), // g, e
      (6350, TutorViseme.open), // r
      (6400, TutorViseme.tongue), // n
      (6450, TutorViseme.wide), // e
      (6495, TutorViseme.tongue), // l
      (6565, TutorViseme.round), // o
      (6690, TutorViseme.tongue), // s, l
      (6865, TutorViseme.wide), // e, g
      (7035, TutorViseme.tongue), // en
      (7165, TutorViseme.wide), // his smile
    ]),
  );

  // The closing lines after just the level: his reply to it, that he knows
  // where they stand, and "loslegen", as after the questions. They keep what
  // the level's own reply promises (and the backend's plan for it).

  /// "Perfekt… jetzt weiß ich, wo du stehst. Dann können wir gerne loslegen –
  /// ganz entspannt und von Grund auf!" (6.59 s)
  ///
  /// To a complete beginner: encouraging (its own gentle nods come in the
  /// first pause), the brows on "weiß", a blink in the next, a nod on
  /// "loslegen"; reassuring for "ganz entspannt", with a nod on it, and his
  /// warm smile for the rest.
  static const closingA0 = OnboardingLine(
    text:
        'Perfekt… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
        'gerne loslegen\u00A0– ganz entspannt und von\u00A0Grund\u00A0auf!',
    clip: 'audio/onboarding/closing_a0.wav',
    takesIn: (TutorMood.encouraging, TutorGesture.nod),
    clearAt: 410,
    end: 6490,
    face: [
      FaceCue(1390, gesture: TutorGesture.browFlash), // WEISS
      FaceCue(2500, gesture: TutorGesture.blink),
      FaceCue(3780, gesture: TutorGesture.nod), // LOSlegen
      FaceCue(4500, mood: TutorMood.reassuring),
      FaceCue(5110, gesture: TutorGesture.nod), // entSPANNT
      FaceCue(5440, mood: TutorMood.welcome),
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.bmp), // P
      (85, TutorViseme.wide), // e
      (160, TutorViseme.open), // r
      (185, TutorViseme.fv), // f
      (315, TutorViseme.wide), // e, k
      (430, TutorViseme.tongue), // t
      (500, TutorViseme.closed), // the "…" pause
      (645, TutorViseme.rest), // his smile
      (1050, TutorViseme.ee), // j
      (1145, TutorViseme.wide), // e
      (1220, TutorViseme.tongue), // t, z, t
      (1365, TutorViseme.fv), // w
      (1405, TutorViseme.open), // e
      (1515, TutorViseme.ee), // i
      (1565, TutorViseme.tongue), // ß
      (1640, TutorViseme.wide), // i
      (1715, TutorViseme.ee), // ch
      (1765, TutorViseme.fv), // w
      (1815, TutorViseme.round), // o
      (1900, TutorViseme.tongue), // d
      (1935, TutorViseme.round), // u
      (2005, TutorViseme.sh), // s
      (2085, TutorViseme.tongue), // t
      (2135, TutorViseme.wide), // e
      (2260, TutorViseme.tongue), // s, t
      (2420, TutorViseme.closed), // the "." pause
      (2570, TutorViseme.rest), // his smile
      (3025, TutorViseme.tongue), // d
      (3060, TutorViseme.open), // a
      (3095, TutorViseme.tongue), // nn
      (3190, TutorViseme.round), // k, ö
      (3310, TutorViseme.tongue), // nn, en
      (3395, TutorViseme.fv), // w
      (3425, TutorViseme.ee), // i
      (3475, TutorViseme.open), // r
      (3530, TutorViseme.wide), // g, e
      (3645, TutorViseme.open), // r
      (3690, TutorViseme.tongue), // n
      (3730, TutorViseme.wide), // e
      (3790, TutorViseme.tongue), // l
      (3842, TutorViseme.round), // o
      (3965, TutorViseme.tongue), // s, l
      (4115, TutorViseme.wide), // e, g
      (4235, TutorViseme.tongue), // en
      (4360, TutorViseme.closed), // the "–" pause
      (4510, TutorViseme.rest), // his smile
      (4805, TutorViseme.open), // g, a
      (4905, TutorViseme.tongue), // n, z
      (5005, TutorViseme.wide), // e
      (5070, TutorViseme.tongue), // n, t
      (5115, TutorViseme.sh), // s
      (5185, TutorViseme.bmp), // p
      (5245, TutorViseme.open), // a
      (5350, TutorViseme.tongue), // nn, t
      (5500, TutorViseme.closed), // a breath
      (5725, TutorViseme.round), // u
      (5770, TutorViseme.tongue), // n, d
      (5830, TutorViseme.fv), // v
      (5905, TutorViseme.round), // o
      (5950, TutorViseme.tongue), // n
      (6040, TutorViseme.round), // G, r, u
      (6185, TutorViseme.tongue), // n, d
      (6275, TutorViseme.open), // a
      (6440, TutorViseme.round), // u
      (6490, TutorViseme.fv), // f
      (6565, TutorViseme.wide), // his smile
    ]),
  );

  /// "Super… jetzt weiß ich, wo du stehst. Dann können wir gerne loslegen und
  /// Schritt für Schritt auf deinen Grundlagen aufbauen!" (7.66 s)
  ///
  /// Encouraging, its own nods in the first pause, the brows on "weiß"; his
  /// warm smile in the pause before "Dann"; a nod on "loslegen", the brows on
  /// the first "Schritt", a nod on "Grundlagen".
  static const closingA1 = OnboardingLine(
    text:
        'Super… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
        'gerne loslegen und Schritt\u00A0für\u00A0Schritt auf\u00A0deinen '
        'Grundlagen\u00A0aufbauen!',
    clip: 'audio/onboarding/closing_a1.wav',
    takesIn: (TutorMood.encouraging, TutorGesture.nod),
    clearAt: 530,
    end: 7590,
    face: [
      FaceCue(1550, gesture: TutorGesture.browFlash), // WEISS
      FaceCue(2800, mood: TutorMood.welcome),
      FaceCue(4350, gesture: TutorGesture.nod), // LOSlegen
      FaceCue(5250, gesture: TutorGesture.browFlash), // SCHRITT
      FaceCue(6450, gesture: TutorGesture.nod), // GRUNDlagen
    ],
    mouth: VisemeTrack([
      (45, TutorViseme.tongue), // S
      (180, TutorViseme.round), // u
      (305, TutorViseme.bmp), // p
      (375, TutorViseme.open), // er
      (545, TutorViseme.closed), // the "…" pause
      (695, TutorViseme.rest), // his smile
      (1185, TutorViseme.ee), // j
      (1240, TutorViseme.wide), // e
      (1310, TutorViseme.tongue), // t, z, t
      (1515, TutorViseme.fv), // w
      (1565, TutorViseme.open), // e
      (1680, TutorViseme.ee), // i
      (1735, TutorViseme.tongue), // ß
      (1825, TutorViseme.wide), // i
      (1935, TutorViseme.ee), // ch
      (2030, TutorViseme.fv), // w
      (2075, TutorViseme.round), // o
      (2170, TutorViseme.tongue), // d
      (2210, TutorViseme.round), // u
      (2310, TutorViseme.sh), // s
      (2405, TutorViseme.tongue), // t
      (2465, TutorViseme.wide), // e
      (2600, TutorViseme.tongue), // s, t
      (2750, TutorViseme.closed), // the "." pause
      (2900, TutorViseme.rest), // his smile
      (3385, TutorViseme.tongue), // d
      (3420, TutorViseme.open), // a
      (3535, TutorViseme.tongue), // nn
      (3710, TutorViseme.round), // k, ö
      (3860, TutorViseme.tongue), // nn, en
      (3940, TutorViseme.fv), // w
      (3970, TutorViseme.ee), // i
      (4030, TutorViseme.open), // r
      (4085, TutorViseme.wide), // g, e
      (4205, TutorViseme.open), // r
      (4240, TutorViseme.tongue), // n
      (4295, TutorViseme.wide), // e
      (4360, TutorViseme.tongue), // l
      (4415, TutorViseme.round), // o
      (4540, TutorViseme.tongue), // s, l
      (4700, TutorViseme.wide), // e, g
      (4820, TutorViseme.tongue), // en
      (5035, TutorViseme.round), // u
      (5080, TutorViseme.tongue), // n, d
      (5150, TutorViseme.sh), // Sch
      (5270, TutorViseme.wide), // r, i
      (5400, TutorViseme.tongue), // tt
      (5540, TutorViseme.fv), // f
      (5625, TutorViseme.round), // ü
      (5675, TutorViseme.open), // r
      (5708, TutorViseme.sh), // Sch
      (5810, TutorViseme.wide), // r, i
      (5935, TutorViseme.tongue), // tt
      (6085, TutorViseme.open), // a
      (6120, TutorViseme.round), // u
      (6150, TutorViseme.fv), // f
      (6190, TutorViseme.tongue), // d
      (6230, TutorViseme.open), // e
      (6300, TutorViseme.ee), // i
      (6335, TutorViseme.tongue), // n, en
      (6505, TutorViseme.round), // G, r, u
      (6660, TutorViseme.tongue), // n, d, l
      (6825, TutorViseme.open), // a, g
      (6970, TutorViseme.wide), // e
      (7005, TutorViseme.tongue), // n
      (7075, TutorViseme.open), // a
      (7200, TutorViseme.round), // u
      (7240, TutorViseme.fv), // f
      (7290, TutorViseme.bmp), // b
      (7355, TutorViseme.open), // a
      (7495, TutorViseme.round), // u
      (7525, TutorViseme.tongue), // en
      (7585, TutorViseme.wide), // his smile
    ]),
  );

  /// "Klasse… jetzt weiß ich, wo du stehst. Dann können wir gerne gleich mit
  /// echten Sätzen loslegen!" (5.96 s)
  ///
  /// Happy with closed lips (welcome, which blinks twice by itself on
  /// "Klasse"); the brows on "weiß", a blink in the pause before "Dann", a nod
  /// on "echten", a tilt on "loslegen".
  static const closingA2 = OnboardingLine(
    text:
        'Klasse… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
        'gerne gleich mit\u00A0echten Sätzen loslegen!',
    clip: 'audio/onboarding/closing_a2.wav',
    takesIn: (TutorMood.welcome, TutorGesture.nod),
    clearAt: 460,
    end: 5900,
    face: [
      FaceCue(1200, gesture: TutorGesture.browFlash), // WEISS
      FaceCue(2700, gesture: TutorGesture.blink),
      FaceCue(4680, gesture: TutorGesture.nod), // ECHten
      FaceCue(5390, gesture: TutorGesture.tilt), // LOSlegen
    ],
    mouth: VisemeTrack([
      (45, TutorViseme.tongue), // K, l
      (110, TutorViseme.open), // a
      (195, TutorViseme.tongue), // ss
      (300, TutorViseme.wide), // e
      (470, TutorViseme.closed), // the "…" pause
      (625, TutorViseme.rest), // his smile
      (1000, TutorViseme.ee), // j
      (1030, TutorViseme.wide), // e
      (1085, TutorViseme.tongue), // t, z, t
      (1220, TutorViseme.fv), // w
      (1250, TutorViseme.open), // e
      (1335, TutorViseme.ee), // i
      (1395, TutorViseme.tongue), // ß
      (1475, TutorViseme.wide), // i
      (1565, TutorViseme.ee), // ch
      (1690, TutorViseme.closed), // a breath
      (1890, TutorViseme.fv), // w
      (1935, TutorViseme.round), // o
      (2020, TutorViseme.tongue), // d
      (2055, TutorViseme.round), // u
      (2130, TutorViseme.sh), // s
      (2195, TutorViseme.tongue), // t
      (2240, TutorViseme.wide), // e
      (2365, TutorViseme.tongue), // s, t
      (2575, TutorViseme.closed), // the "." pause
      (2725, TutorViseme.rest), // his smile
      (3140, TutorViseme.tongue), // d
      (3180, TutorViseme.open), // a
      (3240, TutorViseme.tongue), // nn
      (3325, TutorViseme.round), // k, ö
      (3465, TutorViseme.tongue), // nn, en
      (3570, TutorViseme.fv), // w
      (3600, TutorViseme.ee), // i
      (3680, TutorViseme.open), // r
      (3745, TutorViseme.wide), // g, e
      (3870, TutorViseme.open), // r
      (3908, TutorViseme.tongue), // n
      (3965, TutorViseme.wide), // e
      (4020, TutorViseme.tongue), // g, l
      (4115, TutorViseme.open), // e
      (4220, TutorViseme.ee), // i, ch
      (4440, TutorViseme.bmp), // m
      (4565, TutorViseme.wide), // i
      (4615, TutorViseme.tongue), // t
      (4735, TutorViseme.wide), // e
      (4830, TutorViseme.ee), // ch
      (4925, TutorViseme.tongue), // t, en, S
      (5115, TutorViseme.wide), // ä
      (5195, TutorViseme.tongue), // tz, en, l
      (5440, TutorViseme.round), // o
      (5565, TutorViseme.tongue), // s, l
      (5715, TutorViseme.wide), // e, g
      (5815, TutorViseme.tongue), // en
      (5895, TutorViseme.wide), // his smile
    ]),
  );

  /// "Stark… jetzt weiß ich, wo du stehst. Dann können wir gerne loslegen –
  /// mit noch mehr Fluss in deinen Gesprächen!" (6.47 s)
  ///
  /// A nod as he takes it in; his smile comes with the praise, happy with
  /// closed lips (welcome: its brows go up as he says "Stark"); the brows on
  /// "weiß", a blink in the pause before "Dann" and the one before "mit", a
  /// nod on "loslegen", a tilt on "Fluss".
  static const closingB1 = OnboardingLine(
    text:
        'Stark… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
        'gerne loslegen\u00A0– mit\u00A0noch mehr Fluss in\u00A0deinen '
        'Gesprächen!',
    clip: 'audio/onboarding/closing_b1.wav',
    takesIn: (TutorMood.attentive, TutorGesture.nod),
    clearAt: 460,
    end: 6380,
    face: [
      FaceCue(0, mood: TutorMood.welcome), // STARK
      FaceCue(1360, gesture: TutorGesture.browFlash), // WEISS
      FaceCue(2400, gesture: TutorGesture.blink),
      FaceCue(3660, gesture: TutorGesture.nod), // LOSlegen
      FaceCue(4330, gesture: TutorGesture.blink),
      FaceCue(5200, gesture: TutorGesture.tilt), // FLUSS
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.sh), // S
      (145, TutorViseme.tongue), // t
      (215, TutorViseme.open), // a, r, k
      (470, TutorViseme.closed), // the "…" pause
      (625, TutorViseme.rest), // his smile
      (1155, TutorViseme.ee), // j
      (1185, TutorViseme.wide), // e
      (1250, TutorViseme.tongue), // t, z, t
      (1365, TutorViseme.fv), // w
      (1408, TutorViseme.open), // e
      (1515, TutorViseme.ee), // i
      (1548, TutorViseme.tongue), // ß
      (1620, TutorViseme.wide), // i
      (1675, TutorViseme.ee), // ch
      (1740, TutorViseme.fv), // w
      (1770, TutorViseme.round), // o
      (1832, TutorViseme.tongue), // d
      (1865, TutorViseme.round), // u
      (1950, TutorViseme.sh), // s
      (2030, TutorViseme.tongue), // t
      (2088, TutorViseme.wide), // e
      (2225, TutorViseme.tongue), // s, t
      (2355, TutorViseme.closed), // the "." pause
      (2505, TutorViseme.rest), // his smile
      (2935, TutorViseme.tongue), // d
      (2968, TutorViseme.open), // a
      (3015, TutorViseme.tongue), // nn
      (3080, TutorViseme.round), // k, ö
      (3200, TutorViseme.tongue), // nn, en
      (3265, TutorViseme.fv), // w
      (3295, TutorViseme.ee), // i
      (3358, TutorViseme.open), // r
      (3405, TutorViseme.wide), // g, e
      (3490, TutorViseme.open), // r
      (3535, TutorViseme.tongue), // n
      (3575, TutorViseme.wide), // e
      (3630, TutorViseme.tongue), // l
      (3695, TutorViseme.round), // o
      (3838, TutorViseme.tongue), // s, l
      (4000, TutorViseme.wide), // e, g
      (4165, TutorViseme.tongue), // en
      (4285, TutorViseme.closed), // the "–" pause
      (4585, TutorViseme.bmp), // m
      (4620, TutorViseme.wide), // i
      (4665, TutorViseme.tongue), // t, n
      (4758, TutorViseme.round), // o, ch
      (4878, TutorViseme.bmp), // m
      (4968, TutorViseme.wide), // e
      (5065, TutorViseme.open), // r
      (5105, TutorViseme.fv), // F
      (5232, TutorViseme.tongue), // l
      (5285, TutorViseme.round), // u
      (5355, TutorViseme.tongue), // ss
      (5450, TutorViseme.wide), // i
      (5510, TutorViseme.tongue), // n, d
      (5588, TutorViseme.open), // e
      (5665, TutorViseme.ee), // i
      (5695, TutorViseme.tongue), // n, en
      (5838, TutorViseme.wide), // G, e
      (5898, TutorViseme.sh), // s
      (5965, TutorViseme.bmp), // p
      (6040, TutorViseme.wide), // r, ä
      (6235, TutorViseme.ee), // ch
      (6325, TutorViseme.tongue), // en
      (6375, TutorViseme.wide), // his smile
    ]),
  );

  /// "Sehr gut… jetzt weiß ich, wo du stehst. Dann können wir gerne loslegen
  /// und an Ausdruck, Tempo und Nuancen feilen!" (6.61 s)
  ///
  /// A tilt and a blink as he takes it in, then proud: its own content blink
  /// and slow nods come in the first pause; the brows on "stehst", his warm
  /// smile in the pause before "Dann", a nod on "loslegen", and a beat for
  /// each of the three (the brows, a nod, a tilt).
  static const closingB2 = OnboardingLine(
    text:
        'Sehr gut… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
        'gerne loslegen und an\u00A0Ausdruck, Tempo und\u00A0Nuancen '
        'feilen!',
    clip: 'audio/onboarding/closing_b2.wav',
    takesIn: (TutorMood.attentive, TutorGesture.tilt),
    clearAt: 440,
    end: 6540,
    face: [
      FaceCue(0, mood: TutorMood.proud),
      FaceCue(1800, gesture: TutorGesture.browFlash), // STEHST
      FaceCue(2200, mood: TutorMood.welcome),
      FaceCue(3530, gesture: TutorGesture.nod), // LOSlegen
      FaceCue(4430, gesture: TutorGesture.browFlash), // AUSdruck
      FaceCue(5130, gesture: TutorGesture.nod), // TEMpo
      FaceCue(5800, gesture: TutorGesture.tilt), // NuANcen
    ],
    mouth: VisemeTrack([
      (45, TutorViseme.tongue), // S
      (125, TutorViseme.wide), // e
      (235, TutorViseme.open), // r
      (268, TutorViseme.round), // g, u
      (445, TutorViseme.tongue), // t
      (500, TutorViseme.closed), // the "…" pause
      (650, TutorViseme.rest), // his smile
      (960, TutorViseme.ee), // j
      (1000, TutorViseme.wide), // e
      (1070, TutorViseme.tongue), // t, z, t
      (1210, TutorViseme.fv), // w
      (1245, TutorViseme.open), // e
      (1325, TutorViseme.ee), // i
      (1368, TutorViseme.tongue), // ß
      (1438, TutorViseme.wide), // i
      (1492, TutorViseme.ee), // ch
      (1560, TutorViseme.fv), // w
      (1592, TutorViseme.round), // o
      (1662, TutorViseme.tongue), // d
      (1698, TutorViseme.round), // u
      (1775, TutorViseme.sh), // s
      (1840, TutorViseme.tongue), // t
      (1888, TutorViseme.wide), // e
      (2028, TutorViseme.tongue), // s, t
      (2175, TutorViseme.closed), // the "." pause
      (2325, TutorViseme.rest), // his smile
      (2705, TutorViseme.tongue), // d
      (2735, TutorViseme.open), // a
      (2778, TutorViseme.tongue), // nn
      (2865, TutorViseme.round), // k, ö
      (2990, TutorViseme.tongue), // nn, en
      (3112, TutorViseme.fv), // w
      (3148, TutorViseme.ee), // i
      (3220, TutorViseme.open), // r
      (3262, TutorViseme.wide), // g, e
      (3380, TutorViseme.open), // r
      (3418, TutorViseme.tongue), // n
      (3458, TutorViseme.wide), // e
      (3512, TutorViseme.tongue), // l
      (3578, TutorViseme.round), // o
      (3705, TutorViseme.tongue), // s, l
      (3858, TutorViseme.wide), // e, g
      (4005, TutorViseme.tongue), // en
      (4190, TutorViseme.round), // u
      (4222, TutorViseme.tongue), // n, d
      (4282, TutorViseme.open), // a
      (4345, TutorViseme.tongue), // n
      (4455, TutorViseme.open), // A
      (4535, TutorViseme.round), // u
      (4578, TutorViseme.tongue), // s, d
      (4755, TutorViseme.round), // r, u, ck
      (4892, TutorViseme.closed), // a breath
      (5165, TutorViseme.tongue), // T
      (5228, TutorViseme.wide), // e
      (5312, TutorViseme.bmp), // m, p
      (5400, TutorViseme.round), // o, u
      (5685, TutorViseme.tongue), // n, d, N
      (5812, TutorViseme.round), // u
      (5885, TutorViseme.open), // an
      (6015, TutorViseme.tongue), // c, en
      (6190, TutorViseme.fv), // f
      (6283, TutorViseme.open), // e
      (6350, TutorViseme.ee), // i
      (6415, TutorViseme.tongue), // l, en
      (6535, TutorViseme.wide), // his smile
    ]),
  );

  /// "Beeindruckend… jetzt weiß ich, wo du stehst. Dann können wir gerne
  /// loslegen – auf Augenhöhe und bis ins Detail!" (7.17 s)
  ///
  /// A tilt and a blink as he takes it in, then proud, his brows going up
  /// as he says "Beeindruckend": its own content blink and slow nods come in
  /// the first pause; the brows on "stehst", his warm smile in the pause
  /// before "Dann", a nod on "loslegen", a tilt on "Augenhöhe", a nod on
  /// "Detail".
  static const closingC1 = OnboardingLine(
    text:
        'Beeindruckend… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können '
        'wir gerne loslegen\u00A0– auf\u00A0Augenhöhe und bis '
        'ins\u00A0Detail!',
    clip: 'audio/onboarding/closing_c1.wav',
    takesIn: (TutorMood.attentive, TutorGesture.tilt),
    clearAt: 780,
    end: 7080,
    face: [
      FaceCue(0, mood: TutorMood.proud),
      FaceCue(245, gesture: TutorGesture.browFlash), // BeEINdruckend
      FaceCue(2330, gesture: TutorGesture.browFlash), // STEHST
      FaceCue(2750, mood: TutorMood.welcome),
      FaceCue(4090, gesture: TutorGesture.nod), // LOSlegen
      FaceCue(5200, gesture: TutorGesture.tilt), // AUgenhöhe
      FaceCue(6780, gesture: TutorGesture.nod), // DeTAIL
    ],
    mouth: VisemeTrack([
      (35, TutorViseme.bmp), // B
      (68, TutorViseme.wide), // e
      (185, TutorViseme.open), // e
      (245, TutorViseme.ee), // i
      (325, TutorViseme.tongue), // n, d
      (415, TutorViseme.round), // r, u, ck
      (648, TutorViseme.wide), // e
      (695, TutorViseme.tongue), // n, d
      (845, TutorViseme.closed), // the "…" pause
      (1215, TutorViseme.ee), // j
      (1255, TutorViseme.wide), // e
      (1325, TutorViseme.tongue), // t, z, t
      (1480, TutorViseme.fv), // w
      (1538, TutorViseme.open), // e
      (1652, TutorViseme.ee), // i
      (1718, TutorViseme.tongue), // ß
      (1818, TutorViseme.wide), // i
      (1892, TutorViseme.ee), // ch
      (1985, TutorViseme.closed), // a breath
      (2068, TutorViseme.fv), // w
      (2115, TutorViseme.round), // o
      (2185, TutorViseme.tongue), // d
      (2222, TutorViseme.round), // u
      (2295, TutorViseme.sh), // s
      (2355, TutorViseme.tongue), // t
      (2422, TutorViseme.wide), // e
      (2558, TutorViseme.tongue), // s, t
      (2705, TutorViseme.closed), // the "." pause
      (2855, TutorViseme.rest), // his smile
      (3325, TutorViseme.tongue), // d
      (3358, TutorViseme.open), // a
      (3398, TutorViseme.tongue), // nn
      (3475, TutorViseme.round), // k, ö
      (3605, TutorViseme.tongue), // nn, en
      (3740, TutorViseme.fv), // w
      (3770, TutorViseme.ee), // i
      (3820, TutorViseme.open), // r
      (3862, TutorViseme.wide), // g, e
      (3935, TutorViseme.open), // r
      (3968, TutorViseme.tongue), // n
      (4008, TutorViseme.wide), // e
      (4065, TutorViseme.tongue), // l
      (4130, TutorViseme.round), // o
      (4225, TutorViseme.tongue), // s, l
      (4385, TutorViseme.wide), // e, g
      (4515, TutorViseme.tongue), // en
      (4665, TutorViseme.closed), // the "–" pause
      (5032, TutorViseme.open), // a
      (5110, TutorViseme.round), // u
      (5140, TutorViseme.fv), // f
      (5205, TutorViseme.open), // A
      (5350, TutorViseme.round), // u, g
      (5425, TutorViseme.tongue), // en
      (5570, TutorViseme.round), // h, ö
      (5745, TutorViseme.wide), // e
      (6025, TutorViseme.round), // u
      (6080, TutorViseme.tongue), // n, d
      (6150, TutorViseme.bmp), // b
      (6248, TutorViseme.wide), // i
      (6342, TutorViseme.tongue), // s
      (6495, TutorViseme.wide), // i
      (6535, TutorViseme.tongue), // n, s, D
      (6716, TutorViseme.wide), // e
      (6762, TutorViseme.tongue), // t
      (6878, TutorViseme.open), // a
      (6995, TutorViseme.ee), // i, l
      (7075, TutorViseme.wide), // his smile
    ]),
  );

  /// What he says to each level.
  static const levelReplies = {
    CefrLevel.a0: levelA0,
    CefrLevel.a1: levelA1,
    CefrLevel.a2: levelA2,
    CefrLevel.b1: levelB1,
    CefrLevel.b2: levelB2,
    CefrLevel.c1: levelC1,
  };

  /// What he says to the goals, for each level: simple words for A0–A2,
  /// everyday ones for B1 and B2, rich ones for C1+. Three clips: the wording
  /// isn't about one goal, as any number can be picked.
  static const goalsReplies = {
    CefrLevel.a0: goalsReplyA,
    CefrLevel.a1: goalsReplyA,
    CefrLevel.a2: goalsReplyA,
    CefrLevel.b1: goalsReplyB,
    CefrLevel.b2: goalsReplyB,
    CefrLevel.c1: goalsReplyC,
  };

  /// What he says to each level when it's all he asked: his reply to it and
  /// the closing line in one.
  static const levelClosings = {
    CefrLevel.a0: closingA0,
    CefrLevel.a1: closingA1,
    CefrLevel.a2: closingA2,
    CefrLevel.b1: closingB1,
    CefrLevel.b2: closingB2,
    CefrLevel.c1: closingC1,
  };

  /// What [level] reads under this line in English: its [hint], for the
  /// bridge's (the level isn't known yet) and for A0 and A1. Everyone else
  /// follows the German.
  String? hintFor(CefrLevel? level) => switch (level) {
    null || CefrLevel.a0 || CefrLevel.a1 => hint,
    _ => null,
  };

  /// What he asks: lines that wait for an answer.
  static const questions = [bridge, level, goals, style];

  /// What he says in answer; the [closings] too.
  static const statements = [
    levelA0,
    levelA1,
    levelA2,
    levelB1,
    levelB2,
    levelC1,
    goalsReplyA,
    goalsReplyB,
    goalsReplyC,
    ...closings,
  ];

  /// His last line, and what it's in answer to: the styles, or just the
  /// level. After it he hands over.
  static const closings = [
    closing,
    closingA0,
    closingA1,
    closingA2,
    closingB1,
    closingB2,
    closingC1,
  ];

  /// Every line, in the order they may be needed: the order they're loaded
  /// in.
  static const all = [
    bridge,
    level,
    levelA0,
    levelA1,
    levelA2,
    levelB1,
    levelB2,
    levelC1,
    closingA0,
    closingA1,
    closingA2,
    closingB1,
    closingB2,
    closingC1,
    goals,
    goalsReplyA,
    goalsReplyB,
    goalsReplyC,
    style,
    closing,
  ];
}
