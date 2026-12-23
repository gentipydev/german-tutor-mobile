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
/// The questions ([bridge], [level], [goals], [style]) wait for answers;
/// each says where he turns curious ([askAt]). The replies ([levelReplies],
/// [goalsReplies]) don't: they carry what his face does as he says them
/// ([face]), timed to the words: the Lesson screen's moods and gestures,
/// one gesture a reply and at most one blink a sentence, in its pauses (the
/// user's brief, 2026-12-08). His reply to the last thing he asks is also
/// the closing line ([closing] after the styles, [levelClosings] after just
/// the level).
///
/// Each clip is one take of his live voice (GPT-Live `gpt-live-1.1`, `cedar`),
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
    this.chipsAt,
    this.askAt,
    this.clearAt,
    this.face = const [],
  });

  /// A question he doesn't say: it has no recording (yet), so its words show
  /// lit, for reading. A tutor who has a take of it brings their own line
  /// (`OnboardingScript`).
  const OnboardingLine.quiet({required this.text, this.hint})
    : clip = '',
      mouth = const VisemeTrack([]),
      end = 0,
      chipsAt = null,
      askAt = null,
      clearAt = null,
      face = const [];

  /// He says it: there is a recording.
  bool get voiced => clip.isNotEmpty;

  final String text;

  /// The same in English, small, under it, for who may need it
  /// ([hintFor]). Every line an A0 or A1 learner can meet has one: the
  /// bridge and the level question, which come before Nico knows the
  /// learner's level (everyone sees those), the other two questions, his
  /// replies to A0 and A1 and to the beginners' goals, and the closing lines
  /// they may hear (since 2026-12-10, the user's choice, with the room the
  /// smaller Nico left; until then only the bridge and the goals reply had
  /// one).
  final String? hint;

  /// The recording, a path under `assets/`.
  final String clip;

  final VisemeTrack mouth;

  /// He has said it: the voice has ended.
  final int end;

  /// The word its answers come in on, when they come with his voice rather
  /// than with the words (the bridge's).
  final int? chipsAt;

  /// A question's: where he turns curious (asking), so that its own head
  /// tilt, which takes 0.55 s, lands on the question's last word (a tilt of
  /// its own on top would be skipped: asking holds one).
  final int? askAt;

  /// Where the question's words make way for this reply's: the pause after
  /// its first word, so the answers stay up (and can still be changed) until
  /// he has said it. Null clears them as he takes the answer in.
  final int? clearAt;

  /// What his face does as he says it, in time order.
  final List<FaceCue> face;

  /// "Bevor wir loslegen: Darf ich dich kurz kennenlernen?" (3.05 s)
  ///
  /// The bridge, right after the welcome: may he get to know the learner?
  /// The two answers come in on "Darf"; he blinks once in the colon's pause
  /// and turns curious so that his tilt lands on "kennenlernen?".
  ///
  /// How it's said:
  /// - "Bevor": the lips together for the B, a short e, the v said as an f
  ///   (a hiss, teeth on the lip), a round o, and the r as an open a
  ///   ("Befoa").
  /// - "wir": w (teeth on the lip), a spread i, the r as an open a.
  /// - "loslegen": l, a round o, the s, and one run of the tongue into the
  ///   l of "legen" through a short gap; the e spread, the g borrowing it,
  ///   and a quick n.
  /// - The ":" is a pause (700 ms): his lips together, then his smile.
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
    clip: 'audio/onboarding/bridge.m4a',
    // "Darf ich dich…": the answers come in.
    chipsAt: 1720,
    // Curious, his tilt on "kennenLERnen?" (2650).
    askAt: 2070,
    end: 2990,
    face: [
      FaceCue(1290, gesture: TutorGesture.blink), // the ":" pause
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.wide), // e
      (130, TutorViseme.fv), // v (said f)
      (240, TutorViseme.round), // o
      (390, TutorViseme.fv), // w
      (430, TutorViseme.ee), // i
      (520, TutorViseme.tongue), // l
      (630, TutorViseme.round), // o
      (750, TutorViseme.tongue), // s, l
      (1000, TutorViseme.wide), // e, g, e
      (1070, TutorViseme.tongue), // n
      (1190, TutorViseme.closed), // pause
      (1350, TutorViseme.rest), // his smile
      (1710, TutorViseme.tongue), // D
      (1740, TutorViseme.open), // a, r
      (1910, TutorViseme.fv), // f
      (1940, TutorViseme.wide), // i
      (2020, TutorViseme.ee), // ch
      (2060, TutorViseme.tongue), // d
      (2100, TutorViseme.wide), // i
      (2160, TutorViseme.ee), // ch
      (2310, TutorViseme.round), // k, u, r
      (2450, TutorViseme.tongue), // tz
      (2500, TutorViseme.wide), // k, e
      (2660, TutorViseme.tongue), // nn
      (2770, TutorViseme.wide), // e
      (2910, TutorViseme.tongue), // n, e, n
      (2990, TutorViseme.closed),
    ]),
  );

  /// "Auf welchem Niveau bist du gerade in Deutsch?" (2.37 s)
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
    hint: 'What level is your German at right now?',
    clip: 'audio/onboarding/level.m4a',
    // Curious, his tilt on "DEUTSCH?" (eu 1705).
    askAt: 1525,
    end: 2260,
    mouth: VisemeTrack([
      (50, TutorViseme.open), // Au
      (120, TutorViseme.round), // (u)
      (190, TutorViseme.fv), // f, w
      (260, TutorViseme.wide), // e
      (370, TutorViseme.tongue), // l
      (440, TutorViseme.ee), // ch
      (570, TutorViseme.bmp), // m
      (680, TutorViseme.tongue), // N
      (820, TutorViseme.ee), // i
      (870, TutorViseme.fv), // v
      (900, TutorViseme.round), // eau
      (1070, TutorViseme.bmp), // b (lips together, added 2026-12-10)
      (1140, TutorViseme.wide), // i
      (1190, TutorViseme.tongue), // s, t, d
      (1330, TutorViseme.round), // u
      (1390, TutorViseme.wide), // g, e
      (1500, TutorViseme.open), // r, a
      (1720, TutorViseme.wide), // e, i
      (1860, TutorViseme.tongue), // n, D
      (1980, TutorViseme.round), // eu
      (2130, TutorViseme.tongue), // t
      (2220, TutorViseme.sh), // sch
      (2260, TutorViseme.closed),
    ]),
  );

  /// "Wofür möchtest du Deutsch vor allem nutzen?" (2.40 s)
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
    hint: 'What do you mainly want to use German for?',
    clip: 'audio/onboarding/goals.m4a',
    // Curious, his tilt on "NUTzen?" (1950).
    askAt: 1505,
    end: 2310,
    mouth: VisemeTrack([
      (40, TutorViseme.fv), // w
      (50, TutorViseme.round), // o
      (160, TutorViseme.fv), // f
      (300, TutorViseme.round), // ü
      (410, TutorViseme.bmp), // m
      (480, TutorViseme.round), // ö
      (570, TutorViseme.ee), // ch
      (680, TutorViseme.wide), // e
      (730, TutorViseme.tongue), // s, t, d
      (870, TutorViseme.round), // u
      (1230, TutorViseme.tongue), // t
      (1260, TutorViseme.sh), // sch
      (1360, TutorViseme.fv), // v
      (1450, TutorViseme.round), // o
      (1560, TutorViseme.open), // r, a
      (1720, TutorViseme.tongue), // ll
      (1780, TutorViseme.wide), // e
      (1830, TutorViseme.bmp), // m
      (1950, TutorViseme.tongue), // n
      (1990, TutorViseme.round), // u
      (2080, TutorViseme.tongue), // tz, en
      (2310, TutorViseme.closed),
    ]),
  );

  /// "Wie lernst du am liebsten?" (1.77 s)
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
    hint: 'How do you like to learn best?',
    clip: 'audio/onboarding/style.m4a',
    // Curious, his tilt on "LIEBsten?" (1190).
    askAt: 750,
    end: 1680,
    mouth: VisemeTrack([
      (60, TutorViseme.fv), // W
      (130, TutorViseme.ee), // ie
      (330, TutorViseme.tongue), // l
      (430, TutorViseme.wide), // e, r
      (620, TutorViseme.tongue), // n, s, t, d
      (830, TutorViseme.round), // u
      (920, TutorViseme.open), // a
      (1050, TutorViseme.bmp), // m
      (1190, TutorViseme.tongue), // l
      (1240, TutorViseme.ee), // ie
      (1310, TutorViseme.bmp), // b
      (1380, TutorViseme.tongue), // s, t, n
      (1680, TutorViseme.closed),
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

  /// "Perfekt… dann starten wir ganz entspannt von Grund auf." (3.03 s)
  ///
  /// To a complete beginner: encouraging, a blink in the pause after
  /// "Perfekt", a nod on "entSPANNT".
  static const levelA0 = OnboardingLine(
    text: 'Perfekt… dann starten wir ganz entspannt von\u00A0Grund\u00A0auf.',
    hint: "Perfect… then we'll start from scratch, nice and relaxed.",
    clip: 'audio/onboarding/level_a0.m4a',
    clearAt: 430,
    end: 2950,
    face: [
      FaceCue(730, gesture: TutorGesture.blink), // the "…" pause
      FaceCue(1990, gesture: TutorGesture.nod), // entSPANNT
    ],
    mouth: VisemeTrack([
      (20, TutorViseme.bmp), // P
      (70, TutorViseme.wide), // e, r
      (100, TutorViseme.open), // r
      (130, TutorViseme.fv), // f
      (200, TutorViseme.wide), // e, k
      (360, TutorViseme.tongue), // t
      (450, TutorViseme.closed), // the "…" pause
      (610, TutorViseme.rest), // his smile
      (850, TutorViseme.tongue), // d
      (890, TutorViseme.open), // a
      (960, TutorViseme.tongue), // nn
      (1020, TutorViseme.sh), // s
      (1110, TutorViseme.tongue), // t
      (1170, TutorViseme.open), // a, r
      (1320, TutorViseme.tongue), // t, en
      (1450, TutorViseme.ee), // i
      (1540, TutorViseme.open), // r, g, a
      (1710, TutorViseme.tongue), // n, z
      (1820, TutorViseme.wide), // e
      (1900, TutorViseme.tongue), // n, t
      (1960, TutorViseme.sh), // s
      (2020, TutorViseme.bmp), // p
      (2080, TutorViseme.open), // a
      (2190, TutorViseme.tongue), // nn, t
      (2310, TutorViseme.fv), // v
      (2430, TutorViseme.round), // o
      (2470, TutorViseme.tongue), // n
      (2560, TutorViseme.round), // G, r, u
      (2700, TutorViseme.tongue), // n, d
      (2820, TutorViseme.open), // a
      (2900, TutorViseme.round), // u
      (2950, TutorViseme.wide), // his smile
    ]),
  );

  /// "Super… auf deinen Grundlagen bauen wir jetzt Schritt für Schritt
  /// auf." (4.37 s)
  ///
  /// Encouraging, a blink in the pause after "Super", a nod on the first
  /// "Schritt".
  static const levelA1 = OnboardingLine(
    text:
        'Super… auf deinen Grundlagen bauen wir jetzt '
        'Schritt\u00A0für\u00A0Schritt\u00A0auf.',
    hint: "Great… now we'll build on your basics, step by step.",
    clip: 'audio/onboarding/level_a1.m4a',
    clearAt: 550,
    end: 4010,
    face: [
      FaceCue(930, gesture: TutorGesture.blink), // the "…" pause
      FaceCue(3000, gesture: TutorGesture.nod), // SCHRITT
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.tongue), // S
      (170, TutorViseme.round), // u
      (320, TutorViseme.bmp), // p
      (410, TutorViseme.open), // er
      (570, TutorViseme.closed), // the "…" pause
      (730, TutorViseme.rest), // his smile
      (1080, TutorViseme.open), // a
      (1170, TutorViseme.round), // u
      (1200, TutorViseme.fv), // f
      (1250, TutorViseme.tongue), // d
      (1320, TutorViseme.open), // e
      (1440, TutorViseme.tongue), // n, en
      (1600, TutorViseme.round), // G, r, u
      (1740, TutorViseme.tongue), // n, d, l
      (1890, TutorViseme.open), // a, g
      (2050, TutorViseme.wide), // e
      (2080, TutorViseme.tongue), // n
      (2250, TutorViseme.bmp), // b
      (2300, TutorViseme.open), // a
      (2440, TutorViseme.round), // u
      (2470, TutorViseme.tongue), // en
      (2600, TutorViseme.ee), // i
      (2670, TutorViseme.open), // r
      (2730, TutorViseme.ee), // j
      (2770, TutorViseme.wide), // e
      (2820, TutorViseme.tongue), // t, z, t
      (2950, TutorViseme.sh), // Sch
      (3080, TutorViseme.wide), // r, i
      (3200, TutorViseme.tongue), // tt
      (3250, TutorViseme.fv), // f
      (3390, TutorViseme.round), // ü
      (3490, TutorViseme.sh), // Sch
      (3620, TutorViseme.wide), // r, i
      (3710, TutorViseme.tongue), // tt
      (3810, TutorViseme.open), // a
      (3970, TutorViseme.round), // u
      (4010, TutorViseme.wide),
    ]),
  );

  /// "Klasse… da können wir gleich mit echten Sätzen anfangen." (2.92 s)
  ///
  /// Encouraging, a blink in the pause after "Klasse", a nod on "echten".
  static const levelA2 = OnboardingLine(
    text: 'Klasse… da können wir gleich mit\u00A0echten Sätzen anfangen.',
    clip: 'audio/onboarding/level_a2.m4a',
    clearAt: 460,
    end: 2860,
    face: [
      FaceCue(850, gesture: TutorGesture.blink), // the "…" pause
      FaceCue(1815, gesture: TutorGesture.nod), // ECHten
    ],
    mouth: VisemeTrack([
      (70, TutorViseme.tongue), // K, l
      (130, TutorViseme.open), // a
      (220, TutorViseme.tongue), // ss
      (350, TutorViseme.wide), // e
      (480, TutorViseme.closed), // the "…" pause
      (640, TutorViseme.rest), // his smile
      (990, TutorViseme.tongue), // d
      (1020, TutorViseme.open), // a
      (1050, TutorViseme.round), // k, ö
      (1210, TutorViseme.tongue), // nn, en
      (1300, TutorViseme.ee), // i
      (1360, TutorViseme.open), // r
      (1390, TutorViseme.tongue), // g, l
      (1470, TutorViseme.open), // e
      (1570, TutorViseme.ee), // i, ch
      (1690, TutorViseme.bmp), // m
      (1730, TutorViseme.wide), // i
      (1820, TutorViseme.tongue), // t
      (1870, TutorViseme.wide), // e
      (1950, TutorViseme.ee), // ch
      (2000, TutorViseme.tongue), // t, en, S
      (2190, TutorViseme.wide), // ä
      (2280, TutorViseme.tongue), // tz, en
      (2450, TutorViseme.open), // a
      (2560, TutorViseme.tongue), // n
      (2630, TutorViseme.fv), // f
      (2710, TutorViseme.open), // a, ng
      (2760, TutorViseme.wide), // en, dying away into his smile
      (2810, TutorViseme.tongue), // n
      (2860, TutorViseme.wide),
    ]),
  );

  /// "Stark… ab jetzt bringen wir noch mehr Fluss in deine Gespräche."
  /// (3.72 s)
  ///
  /// Encouraging, a blink in the pause after "Stark", a nod on "Fluss".
  static const levelB1 = OnboardingLine(
    text:
        'Stark… ab jetzt bringen wir noch mehr Fluss '
        'in\u00A0deine\u00A0Gespräche.',
    clip: 'audio/onboarding/level_b1.m4a',
    clearAt: 510,
    end: 3620,
    face: [
      FaceCue(900, gesture: TutorGesture.blink), // the "…" pause
      FaceCue(2350, gesture: TutorGesture.nod), // FLUSS
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.sh), // S
      (220, TutorViseme.tongue), // t
      (300, TutorViseme.open), // a, r, k
      (530, TutorViseme.closed), // the "…" pause
      (690, TutorViseme.rest), // his smile
      (1050, TutorViseme.open), // a
      (1110, TutorViseme.bmp), // b (lips together, added 2026-12-10)
      (1190, TutorViseme.ee), // j
      (1260, TutorViseme.wide), // e
      (1340, TutorViseme.tongue), // t, z, t
      (1550, TutorViseme.bmp), // b
      (1600, TutorViseme.wide), // r, i, ng
      (1730, TutorViseme.tongue), // en
      (1790, TutorViseme.ee), // i
      (1860, TutorViseme.tongue), // n
      (1940, TutorViseme.round), // o, ch
      (2130, TutorViseme.bmp), // m
      (2180, TutorViseme.wide), // e
      (2290, TutorViseme.fv), // F
      (2420, TutorViseme.tongue), // l
      (2480, TutorViseme.round), // u
      (2570, TutorViseme.tongue), // ss
      (2730, TutorViseme.wide), // i
      (2810, TutorViseme.tongue), // n, d
      (2900, TutorViseme.open), // e
      (2990, TutorViseme.tongue), // n
      (3020, TutorViseme.wide), // e, G, e
      (3170, TutorViseme.sh), // s
      (3240, TutorViseme.bmp), // p
      (3290, TutorViseme.wide), // r, ä
      (3480, TutorViseme.ee), // ch
      (3570, TutorViseme.wide), // e, dying away into his smile
    ]),
  );

  /// "Sehr gut… dann feilen wir an Ausdruck, Tempo und feinen Nuancen."
  /// (4.06 s)
  ///
  /// Encouraging, a blink in the pause after "Sehr gut", a nod on "Tempo".
  static const levelB2 = OnboardingLine(
    text:
        'Sehr gut… dann feilen wir an\u00A0Ausdruck, Tempo '
        'und\u00A0feinen\u00A0Nuancen.',
    clip: 'audio/onboarding/level_b2.m4a',
    clearAt: 520,
    end: 4000,
    face: [
      FaceCue(880, gesture: TutorGesture.blink), // the "…" pause
      FaceCue(2490, gesture: TutorGesture.nod), // TEMpo
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.tongue), // S
      (120, TutorViseme.wide), // e
      (240, TutorViseme.open), // r
      (280, TutorViseme.round), // g, u
      (420, TutorViseme.tongue), // t
      (540, TutorViseme.closed), // the "…" pause
      (700, TutorViseme.rest), // his smile
      (1050, TutorViseme.tongue), // d
      (1080, TutorViseme.open), // a
      (1160, TutorViseme.tongue), // nn
      (1260, TutorViseme.fv), // f
      (1340, TutorViseme.open), // e
      (1510, TutorViseme.tongue), // l, en
      (1630, TutorViseme.ee), // i
      (1690, TutorViseme.open), // r, a
      (1810, TutorViseme.tongue), // n
      (1880, TutorViseme.open), // A
      (2010, TutorViseme.round), // u
      (2070, TutorViseme.tongue), // s, d
      (2200, TutorViseme.round), // r, u, ck
      (2510, TutorViseme.tongue), // T
      (2600, TutorViseme.wide), // e
      (2660, TutorViseme.bmp), // m, p
      (2760, TutorViseme.round), // o, u
      (3060, TutorViseme.tongue), // n, d
      (3140, TutorViseme.fv), // f
      (3230, TutorViseme.open), // e
      (3370, TutorViseme.tongue), // n, en, N
      (3570, TutorViseme.round), // u
      (3670, TutorViseme.open), // an
      (3800, TutorViseme.tongue), // c, en
      (4000, TutorViseme.wide), // his smile
    ]),
  );

  /// "Beeindruckend… da unterhalten wir uns auf Augenhöhe und gehen ins
  /// Detail." (3.97 s)
  ///
  /// Proud, the only time in login and intro (the user's brief,
  /// 2026-12-08), and nothing else: its own sequence, his eyes closing as he
  /// says "Beeindruckend", a deep nod in the pause, his eyes open again for
  /// "da unterhalten".
  static const levelC1 = OnboardingLine(
    text:
        'Beeindruckend… da unterhalten wir uns auf\u00A0Augenhöhe '
        'und gehen ins\u00A0Detail.',
    clip: 'audio/onboarding/level_c1.m4a',
    clearAt: 750,
    end: 3900,
    face: [FaceCue(0, mood: TutorMood.proud)],
    mouth: VisemeTrack([
      (40, TutorViseme.wide), // e
      (100, TutorViseme.open), // e
      (270, TutorViseme.ee), // i
      (310, TutorViseme.tongue), // n, d
      (410, TutorViseme.round), // r, u, ck
      (640, TutorViseme.tongue), // n, d
      (770, TutorViseme.closed), // the "…" pause
      (930, TutorViseme.rest), // his smile
      (1280, TutorViseme.tongue), // d
      (1310, TutorViseme.open), // a
      (1500, TutorViseme.round), // u
      (1530, TutorViseme.tongue), // n, t
      (1610, TutorViseme.open), // er, h, a
      (1810, TutorViseme.tongue), // l, t, en
      (2030, TutorViseme.ee), // i
      (2090, TutorViseme.round), // u
      (2160, TutorViseme.tongue), // n, s
      (2250, TutorViseme.open), // a
      (2320, TutorViseme.round), // u
      (2350, TutorViseme.fv), // f
      (2400, TutorViseme.open), // A
      (2550, TutorViseme.round), // u, g
      (2650, TutorViseme.tongue), // en
      (2760, TutorViseme.round), // h, ö
      (3020, TutorViseme.tongue), // n, d
      (3110, TutorViseme.wide), // g, e
      (3270, TutorViseme.tongue), // en
      (3330, TutorViseme.wide), // i
      (3360, TutorViseme.tongue), // n, s, D
      (3570, TutorViseme.wide), // e
      (3630, TutorViseme.tongue), // t
      (3700, TutorViseme.open), // a
      (3840, TutorViseme.ee), // i
      (3900, TutorViseme.wide), // his smile
    ]),
  );

  /// "Super! Dann suche ich passende Themen für dich aus." (3.30 s)
  ///
  /// His reply to the goals for A0 to A2, whatever was picked, in words a
  /// beginner knows: topics that fit them (the backend picks them by goal).
  /// Until 2026-12-13 it was "Dann wähle ich Themen für dich", which came out
  /// rushed in every take. Encouraging; a brow flash on "Super!", a blink in
  /// the pause after it. A0 and A1 also get it in English ([hintFor]).
  static const goalsReplyA = OnboardingLine(
    text: 'Super! Dann suche ich passende Themen für\u00A0dich\u00A0aus.',
    hint: "Great! Then I'll pick topics for you.",
    clip: 'audio/onboarding/goals_reply_a.m4a',
    end: 3200,
    face: [
      FaceCue(0, gesture: TutorGesture.browFlash), // SUper
      FaceCue(850, gesture: TutorGesture.blink), // the "!" pause
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.tongue), // S
      (220, TutorViseme.round), // u
      (300, TutorViseme.bmp), // p
      (370, TutorViseme.open), // e, r
      (550, TutorViseme.closed), // the "!" pause
      (710, TutorViseme.rest), // his smile
      (1000, TutorViseme.open), // D, a
      (1090, TutorViseme.tongue), // nn, s
      (1280, TutorViseme.round), // u, ch
      (1480, TutorViseme.wide), // e, i
      (1640, TutorViseme.ee), // ch
      (1690, TutorViseme.bmp), // p
      (1790, TutorViseme.open), // a
      (1920, TutorViseme.tongue), // ss, en, d
      (2150, TutorViseme.wide), // e
      (2250, TutorViseme.tongue), // T, h
      (2380, TutorViseme.wide), // e
      (2460, TutorViseme.bmp), // m
      (2530, TutorViseme.tongue), // en
      (2620, TutorViseme.fv), // f
      (2700, TutorViseme.round), // ü
      (2740, TutorViseme.open), // r, d
      (2800, TutorViseme.wide), // i
      (2860, TutorViseme.ee), // ch
      (2910, TutorViseme.open), // a
      (3020, TutorViseme.round), // u
      (3120, TutorViseme.tongue), // s
      (3200, TutorViseme.wide),
    ]),
  );

  /// "Alles klar! Dann suche ich Themen aus, die dir wirklich etwas bringen.
  /// Und jetzt noch eine letzte Frage." (6.17 s)
  ///
  /// His reply to the goals for B1 and B2: topics that are worth it to them,
  /// then on to the last question. Encouraging; a brow flash on "klar", a
  /// blink in the pause after it and one after "bringen".
  static const goalsReplyB = OnboardingLine(
    text:
        'Alles klar! Dann suche ich Themen aus, die dir wirklich etwas '
        'bringen. Und jetzt noch eine letzte Frage.',
    clip: 'audio/onboarding/goals_reply_b.m4a',
    end: 6080,
    face: [
      FaceCue(370, gesture: TutorGesture.browFlash), // KLAR
      FaceCue(1020, gesture: TutorGesture.blink), // the "!" pause
      FaceCue(4160, gesture: TutorGesture.blink), // the "." pause
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.open), // A
      (130, TutorViseme.tongue), // ll
      (170, TutorViseme.wide), // e
      (240, TutorViseme.tongue), // s, k, l
      (430, TutorViseme.open), // a, r
      (710, TutorViseme.closed), // the "!" pause
      (870, TutorViseme.rest), // his smile
      (1230, TutorViseme.open), // D, a
      (1330, TutorViseme.tongue), // nn, s
      (1480, TutorViseme.round), // u, ch
      (1690, TutorViseme.wide), // e, i
      (1820, TutorViseme.ee), // ch
      (1990, TutorViseme.tongue), // T, h
      (2030, TutorViseme.wide), // e
      (2110, TutorViseme.bmp), // m
      (2170, TutorViseme.tongue), // en
      (2270, TutorViseme.open), // a
      (2430, TutorViseme.round), // u
      (2500, TutorViseme.tongue), // s, d
      (2690, TutorViseme.ee), // ie, d, i, r
      (2910, TutorViseme.fv), // w
      (2990, TutorViseme.ee), // i
      (3070, TutorViseme.open), // r
      (3100, TutorViseme.tongue), // k, l
      (3180, TutorViseme.wide), // i
      (3230, TutorViseme.ee), // ch
      (3280, TutorViseme.wide), // e
      (3390, TutorViseme.tongue), // t
      (3450, TutorViseme.fv), // w
      (3480, TutorViseme.open), // a
      (3540, TutorViseme.tongue), // s
      (3610, TutorViseme.bmp), // b
      (3720, TutorViseme.wide), // r, i, ng, e
      (3930, TutorViseme.tongue), // n
      (4070, TutorViseme.closed), // the "." pause
      (4230, TutorViseme.rest), // his smile
      (4550, TutorViseme.round), // U
      (4600, TutorViseme.tongue), // n, d, j
      (4690, TutorViseme.ee), // j
      (4740, TutorViseme.wide), // e
      (4790, TutorViseme.tongue), // t, z, t, n
      (4950, TutorViseme.round), // o, ch
      (5060, TutorViseme.open), // e
      (5220, TutorViseme.tongue), // n
      (5260, TutorViseme.wide), // e
      (5310, TutorViseme.tongue), // l
      (5380, TutorViseme.wide), // e
      (5470, TutorViseme.tongue), // t, z, t
      (5610, TutorViseme.wide), // e
      (5660, TutorViseme.fv), // F, r
      (5800, TutorViseme.open), // a, g
      (6000, TutorViseme.wide), // e, his smile
    ]),
  );

  /// "Gut zu wissen. Dann richte ich unsere Gespräche ganz danach aus.
  /// Bleibt nur noch eine letzte Frage." (5.49 s)
  ///
  /// His reply to the goals for C1+, as between equals: the conversations
  /// will follow what they told him, then on to the last question.
  /// Encouraging; a brow flash on "Gut", a blink in the pause after "wissen"
  /// and one after "aus".
  static const goalsReplyC = OnboardingLine(
    text:
        'Gut zu wissen. Dann richte ich unsere Gespräche ganz danach aus. '
        'Bleibt nur noch eine letzte Frage.',
    clip: 'audio/onboarding/goals_reply_c.m4a',
    end: 5390,
    face: [
      FaceCue(0, gesture: TutorGesture.browFlash), // GUT
      FaceCue(940, gesture: TutorGesture.blink), // the "." pause
      FaceCue(3400, gesture: TutorGesture.blink), // the "." pause
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.round), // G, u
      (160, TutorViseme.tongue), // t, z
      (270, TutorViseme.round), // u
      (310, TutorViseme.fv), // w
      (350, TutorViseme.wide), // i
      (420, TutorViseme.tongue), // ss, en
      (700, TutorViseme.closed), // the "." pause
      (860, TutorViseme.rest), // his smile
      (1220, TutorViseme.open), // a
      (1310, TutorViseme.tongue), // nn
      (1360, TutorViseme.wide), // r, i
      (1510, TutorViseme.ee), // ch
      (1550, TutorViseme.tongue), // t
      (1580, TutorViseme.wide), // e, i
      (1660, TutorViseme.ee), // ch
      (1700, TutorViseme.round), // u
      (1790, TutorViseme.tongue), // n, s
      (1870, TutorViseme.wide), // e, r, e, g, e
      (2120, TutorViseme.sh), // s
      (2160, TutorViseme.bmp), // p
      (2220, TutorViseme.wide), // r, ä
      (2400, TutorViseme.ee), // ch
      (2480, TutorViseme.wide), // e
      (2560, TutorViseme.open), // g, a
      (2680, TutorViseme.tongue), // n, z, d
      (2860, TutorViseme.open), // a
      (2920, TutorViseme.tongue), // n
      (2960, TutorViseme.open), // a, ch, a
      (3210, TutorViseme.round), // u
      (3250, TutorViseme.tongue), // s
      (3340, TutorViseme.closed), // the "." pause
      (3500, TutorViseme.rest), // his smile
      (3860, TutorViseme.tongue), // B, l
      (3920, TutorViseme.open), // e
      (3990, TutorViseme.ee), // i
      (4020, TutorViseme.bmp), // b
      (4090, TutorViseme.tongue), // t, n
      (4290, TutorViseme.round), // u, r
      (4500, TutorViseme.open), // e, i
      (4640, TutorViseme.tongue), // n
      (4680, TutorViseme.wide), // e
      (4720, TutorViseme.tongue), // l
      (4770, TutorViseme.wide), // e
      (4840, TutorViseme.tongue), // t, z, t
      (5010, TutorViseme.wide), // e
      (5040, TutorViseme.fv), // F, r
      (5160, TutorViseme.open), // a, g
      (5350, TutorViseme.wide), // e, his smile
    ]),
  );

  /// "Wunderbar… jetzt habe ich ein gutes Bild von dir und passe mich deinem
  /// Lernstil an. Dann können wir gerne loslegen!" (6.54 s)
  ///
  /// The closing line after all three questions: his reply to the styles,
  /// whatever was picked, and that he has what he needs; "loslegen" answers
  /// the bridge's "Bevor wir loslegen". Attentive, eyes wide open (the
  /// user's choice, 2026-12-08: Reassuring's lower lids looked a little
  /// closed), so his face is already the one he is handed on in; a blink in
  /// the pause after "an", a closing nod on "loslegen".
  static const closing = OnboardingLine(
    text:
        'Wunderbar… jetzt habe ich ein gutes Bild von dir und passe '
        'mich deinem Lernstil an. Dann können wir gerne loslegen!',
    hint: "Wonderful… now I have a good picture of you, and I'll adapt to how you like to learn. Let's get started!",
    clip: 'audio/onboarding/closing.m4a',
    end: 6470,
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(4540, gesture: TutorGesture.blink), // the "." pause
      FaceCue(5920, gesture: TutorGesture.nod), // LOSlegen
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.round), // W, u
      (150, TutorViseme.tongue), // n, d
      (260, TutorViseme.open), // e, r, b, a, r
      (320, TutorViseme.bmp), // b (lips together, added 2026-12-10)
      (390, TutorViseme.open), // e, r, b, a, r
      (580, TutorViseme.closed), // pause
      (740, TutorViseme.rest), // his smile
      (1090, TutorViseme.ee), // j
      (1140, TutorViseme.wide), // e
      (1190, TutorViseme.tongue), // t, z, t
      (1290, TutorViseme.open), // h, a, b
      (1360, TutorViseme.bmp), // b (lips together, added 2026-12-10)
      (1400, TutorViseme.wide), // e, i
      (1480, TutorViseme.open), // e, i
      (1550, TutorViseme.ee), // i
      (1580, TutorViseme.tongue), // n
      (1680, TutorViseme.round), // g, u
      (1820, TutorViseme.tongue), // t
      (1860, TutorViseme.wide), // e
      (1910, TutorViseme.tongue), // s
      (2000, TutorViseme.bmp), // B
      (2070, TutorViseme.wide), // i
      (2160, TutorViseme.tongue), // l, d
      (2220, TutorViseme.fv), // v
      (2300, TutorViseme.round), // o
      (2370, TutorViseme.tongue), // n, d
      (2480, TutorViseme.ee), // i
      (2630, TutorViseme.open), // r
      (2770, TutorViseme.round), // u
      (2810, TutorViseme.tongue), // n, d
      (2830, TutorViseme.bmp), // p (lips together, added 2026-12-10)
      (2890, TutorViseme.open), // a
      (2990, TutorViseme.tongue), // ss, e
      (3060, TutorViseme.wide), // e
      (3090, TutorViseme.bmp), // m
      (3210, TutorViseme.ee), // ch
      (3300, TutorViseme.tongue), // d
      (3340, TutorViseme.open), // e, i, n
      (3480, TutorViseme.ee), // i
      (3510, TutorViseme.tongue), // n
      (3570, TutorViseme.wide), // e
      (3600, TutorViseme.bmp), // m
      (3790, TutorViseme.wide), // e, r
      (3910, TutorViseme.tongue), // n
      (3960, TutorViseme.sh), // s
      (4140, TutorViseme.tongue), // l
      (4270, TutorViseme.open), // a
      (4350, TutorViseme.tongue), // n
      (4480, TutorViseme.closed), // the "." pause
      (4640, TutorViseme.rest), // his smile
      (4990, TutorViseme.tongue), // d
      (5020, TutorViseme.open), // D, a
      (5050, TutorViseme.tongue), // nn
      (5110, TutorViseme.round), // k, ö
      (5290, TutorViseme.tongue), // nn, en, w
      (5430, TutorViseme.ee), // i
      (5510, TutorViseme.open), // r
      (5560, TutorViseme.wide), // g, e, r, n, e
      (5790, TutorViseme.tongue), // n
      (5830, TutorViseme.wide), // e
      (5890, TutorViseme.tongue), // l
      (5990, TutorViseme.round), // o
      (6090, TutorViseme.tongue), // s, l
      (6330, TutorViseme.wide), // e, g, e
      (6390, TutorViseme.tongue), // n
      (6470, TutorViseme.wide), // his smile
    ]),
  );

  // The closing lines after just the level: his reply to it, that he knows
  // where they stand, and "loslegen", as after the questions. They keep what
  // the level's own reply promises (and the backend's plan for it).

  /// "Perfekt… jetzt weiß ich, wo du stehst. Dann können wir gerne loslegen –
  /// ganz entspannt und von Grund auf!" (6.58 s)
  ///
  /// To a complete beginner: encouraging; a blink in the pause after
  /// "stehst" and in the dash's, a nod on "entSPANNT".
  static const closingA0 = OnboardingLine(
    text:
        'Perfekt… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
        'gerne loslegen\u00A0– ganz entspannt und von\u00A0Grund\u00A0auf!',
    hint: "Perfect… now I know where you stand. Let's get started\u00A0– nice and relaxed, from scratch!",
    clip: 'audio/onboarding/closing_a0.m4a',
    clearAt: 340,
    end: 6420,
    face: [
      FaceCue(2360, gesture: TutorGesture.blink), // the "." pause
      FaceCue(4370, gesture: TutorGesture.blink), // the dash
      FaceCue(5105, gesture: TutorGesture.nod), // entSPANNT
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.bmp), // P
      (100, TutorViseme.wide), // e
      (160, TutorViseme.fv), // f
      (250, TutorViseme.wide), // e, k
      (360, TutorViseme.closed), // pause
      (520, TutorViseme.rest), // his smile
      (860, TutorViseme.ee), // j
      (940, TutorViseme.wide), // e
      (1010, TutorViseme.tongue), // t, z, t
      (1170, TutorViseme.open), // e
      (1290, TutorViseme.ee), // i
      (1360, TutorViseme.tongue), // ß
      (1450, TutorViseme.wide), // i
      (1550, TutorViseme.ee), // ch
      (1660, TutorViseme.fv), // w
      (1700, TutorViseme.round), // o
      (1880, TutorViseme.sh), // s
      (1950, TutorViseme.tongue), // t
      (2010, TutorViseme.wide), // e
      (2150, TutorViseme.tongue), // s, t
      (2330, TutorViseme.closed), // pause
      (2490, TutorViseme.rest), // his smile
      (2830, TutorViseme.tongue), // d
      (2850, TutorViseme.open), // a
      (2910, TutorViseme.tongue), // nn
      (3030, TutorViseme.round), // k, ö
      (3130, TutorViseme.tongue), // nn, en
      (3220, TutorViseme.ee), // i
      (3290, TutorViseme.open), // r
      (3340, TutorViseme.wide), // g, e
      (3550, TutorViseme.tongue), // l
      (3680, TutorViseme.round), // o
      (3730, TutorViseme.tongue), // s, l
      (3970, TutorViseme.wide), // e, g
      (4030, TutorViseme.tongue), // en
      (4180, TutorViseme.closed), // pause
      (4340, TutorViseme.rest), // his smile
      (4680, TutorViseme.open), // g, a
      (4830, TutorViseme.tongue), // n, z
      (4960, TutorViseme.wide), // e
      (5040, TutorViseme.tongue), // n, t
      (5110, TutorViseme.sh), // s
      (5160, TutorViseme.bmp), // p
      (5230, TutorViseme.open), // a
      (5320, TutorViseme.tongue), // nn, t
      (5610, TutorViseme.round), // u
      (5720, TutorViseme.tongue), // n, d
      (5810, TutorViseme.fv), // v
      (5920, TutorViseme.round), // o
      (5950, TutorViseme.tongue), // n
      (6050, TutorViseme.round), // G, r, u
      (6150, TutorViseme.tongue), // n, d
      (6260, TutorViseme.open), // a
      (6370, TutorViseme.round), // u
      (6420, TutorViseme.wide),
    ]),
  );

  /// "Super… jetzt weiß ich, wo du stehst. Dann können wir gerne loslegen und
  /// Schritt für Schritt auf deinen Grundlagen aufbauen!" (6.45 s)
  ///
  /// Encouraging; a blink in the pause after "stehst", a nod on the first
  /// "Schritt".
  static const closingA1 = OnboardingLine(
    text:
        'Super… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
        'gerne loslegen und Schritt\u00A0für\u00A0Schritt auf\u00A0deinen '
        'Grundlagen\u00A0aufbauen!',
    hint: "Great… now I know where you stand. Let's get started and build on your basics, step by step!",
    clip: 'audio/onboarding/closing_a1.m4a',
    clearAt: 400,
    end: 6370,
    face: [
      FaceCue(2280, gesture: TutorGesture.blink), // the "." pause
      FaceCue(4250, gesture: TutorGesture.nod), // SCHRITT
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.tongue), // S
      (140, TutorViseme.round), // u
      (230, TutorViseme.bmp), // p
      (280, TutorViseme.open), // er
      (420, TutorViseme.closed), // pause
      (580, TutorViseme.rest), // his smile
      (950, TutorViseme.ee), // j
      (990, TutorViseme.wide), // e
      (1080, TutorViseme.tongue), // t, z, t
      (1210, TutorViseme.fv), // w
      (1240, TutorViseme.open), // e
      (1320, TutorViseme.ee), // i
      (1360, TutorViseme.tongue), // ß
      (1440, TutorViseme.wide), // i
      (1500, TutorViseme.ee), // ch
      (1610, TutorViseme.round), // o
      (1790, TutorViseme.sh), // s
      (1870, TutorViseme.tongue), // t
      (1910, TutorViseme.wide), // e
      (2010, TutorViseme.tongue), // s, t
      (2200, TutorViseme.closed), // pause
      (2360, TutorViseme.rest), // his smile
      (2730, TutorViseme.open), // a
      (2790, TutorViseme.tongue), // nn
      (2870, TutorViseme.round), // k, ö
      (3000, TutorViseme.tongue), // nn, en
      (3090, TutorViseme.ee), // i
      (3200, TutorViseme.wide), // g, e
      (3460, TutorViseme.tongue), // l
      (3530, TutorViseme.round), // o
      (3660, TutorViseme.tongue), // s, l
      (3850, TutorViseme.wide), // e, g
      (3940, TutorViseme.tongue), // en
      (4070, TutorViseme.round), // u
      (4140, TutorViseme.tongue), // n, d
      (4200, TutorViseme.sh), // Sch
      (4310, TutorViseme.wide), // r, i
      (4420, TutorViseme.fv), // f
      (4490, TutorViseme.round), // ü
      (4560, TutorViseme.sh), // Sch
      (4680, TutorViseme.wide), // r, i
      (4780, TutorViseme.tongue), // tt
      (4920, TutorViseme.open), // a
      (4990, TutorViseme.round), // u
      (5020, TutorViseme.fv), // f
      (5090, TutorViseme.tongue), // d
      (5170, TutorViseme.open), // e
      (5250, TutorViseme.ee), // i
      (5330, TutorViseme.tongue), // n, en
      (5420, TutorViseme.round), // G, r, u
      (5540, TutorViseme.tongue), // n, d, l
      (5700, TutorViseme.open), // a, g
      (5860, TutorViseme.tongue), // n
      (5890, TutorViseme.open), // a
      (6000, TutorViseme.round), // u
      (6030, TutorViseme.fv), // f
      (6070, TutorViseme.bmp), // b
      (6160, TutorViseme.round), // au
      (6270, TutorViseme.tongue), // en
      (6370, TutorViseme.wide), // his smile
    ]),
  );

  /// "Klasse… jetzt weiß ich, wo du stehst. Dann können wir gerne gleich mit
  /// echten Sätzen loslegen!" (5.66 s)
  ///
  /// Encouraging; a blink in the pause after "stehst", a nod on "echten".
  static const closingA2 = OnboardingLine(
    text:
        'Klasse… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
        'gerne gleich mit\u00A0echten Sätzen loslegen!',
    clip: 'audio/onboarding/closing_a2.m4a',
    clearAt: 400,
    end: 5590,
    face: [
      FaceCue(2480, gesture: TutorGesture.blink), // the "." pause
      FaceCue(4405, gesture: TutorGesture.nod), // ECHten
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.tongue), // K, l
      (110, TutorViseme.open), // a
      (180, TutorViseme.tongue), // ss
      (290, TutorViseme.wide), // e
      (420, TutorViseme.closed), // the "…" pause
      (580, TutorViseme.rest), // his smile
      (930, TutorViseme.ee), // j
      (990, TutorViseme.wide), // e
      (1050, TutorViseme.tongue), // t, z, t
      (1240, TutorViseme.fv), // w
      (1270, TutorViseme.open), // e
      (1410, TutorViseme.ee), // i
      (1450, TutorViseme.tongue), // ß
      (1550, TutorViseme.wide), // i
      (1660, TutorViseme.ee), // ch
      (1770, TutorViseme.fv), // w
      (1860, TutorViseme.round), // o
      (2040, TutorViseme.sh), // s
      (2130, TutorViseme.tongue), // t
      (2190, TutorViseme.wide), // e
      (2340, TutorViseme.tongue), // s, t
      (2450, TutorViseme.closed), // pause
      (2610, TutorViseme.rest), // his smile
      (2950, TutorViseme.tongue), // d
      (2980, TutorViseme.open), // a
      (3100, TutorViseme.tongue), // nn
      (3240, TutorViseme.round), // k, ö
      (3380, TutorViseme.tongue), // nn, en
      (3500, TutorViseme.ee), // i
      (3590, TutorViseme.open), // r
      (3630, TutorViseme.wide), // g, e
      (3790, TutorViseme.tongue), // n
      (3820, TutorViseme.wide), // e
      (3900, TutorViseme.tongue), // g, l
      (3970, TutorViseme.open), // e
      (4080, TutorViseme.ee), // i, ch
      (4250, TutorViseme.bmp), // m
      (4280, TutorViseme.wide), // i
      (4330, TutorViseme.tongue), // t
      (4460, TutorViseme.wide), // e
      (4530, TutorViseme.ee), // ch
      (4630, TutorViseme.tongue), // t, en, S
      (4830, TutorViseme.wide), // ä
      (4900, TutorViseme.tongue), // tz, en, l
      (5160, TutorViseme.round), // o
      (5260, TutorViseme.tongue), // s, l
      (5440, TutorViseme.wide), // e, g
      (5540, TutorViseme.tongue), // en
      (5590, TutorViseme.wide), // his smile
    ]),
  );

  /// "Stark… jetzt weiß ich, wo du stehst. Dann können wir gerne loslegen –
  /// mit noch mehr Fluss in deinen Gesprächen!" (6.06 s)
  ///
  /// Encouraging; a blink in the pause after "stehst" and in the dash's, a
  /// nod on "Fluss".
  static const closingB1 = OnboardingLine(
    text:
        'Stark… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
        'gerne loslegen\u00A0– mit\u00A0noch mehr Fluss in\u00A0deinen '
        'Gesprächen!',
    clip: 'audio/onboarding/closing_b1.m4a',
    clearAt: 390,
    end: 5890,
    face: [
      FaceCue(2150, gesture: TutorGesture.blink), // the "." pause
      FaceCue(4170, gesture: TutorGesture.blink), // the dash
      FaceCue(4905, gesture: TutorGesture.nod), // FLUSS
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.sh), // S
      (130, TutorViseme.tongue), // t
      (200, TutorViseme.open), // a, r, k
      (410, TutorViseme.closed), // the "…" pause
      (570, TutorViseme.rest), // his smile
      (900, TutorViseme.ee), // j
      (950, TutorViseme.wide), // e
      (1020, TutorViseme.tongue), // t, z, t
      (1120, TutorViseme.fv), // w
      (1170, TutorViseme.open), // e
      (1260, TutorViseme.ee), // i
      (1300, TutorViseme.tongue), // ß
      (1370, TutorViseme.wide), // i
      (1450, TutorViseme.ee), // ch
      (1480, TutorViseme.fv), // w
      (1550, TutorViseme.round), // o
      (1720, TutorViseme.sh), // s
      (1780, TutorViseme.tongue), // t
      (1840, TutorViseme.wide), // e
      (1970, TutorViseme.tongue), // s, t
      (2060, TutorViseme.closed), // the "." pause
      (2220, TutorViseme.rest), // his smile
      (2580, TutorViseme.open), // a
      (2650, TutorViseme.tongue), // nn
      (2720, TutorViseme.round), // k, ö
      (2850, TutorViseme.tongue), // nn, en
      (2970, TutorViseme.ee), // i
      (3040, TutorViseme.open), // r
      (3090, TutorViseme.wide), // g, e
      (3330, TutorViseme.tongue), // l
      (3440, TutorViseme.round), // o
      (3550, TutorViseme.tongue), // s, l
      (3760, TutorViseme.wide), // e, g
      (3830, TutorViseme.tongue), // en
      (4010, TutorViseme.closed), // the "–" pause
      (4370, TutorViseme.wide), // i
      (4450, TutorViseme.tongue), // t, n
      (4550, TutorViseme.round), // o, ch
      (4690, TutorViseme.bmp), // m
      (4740, TutorViseme.wide), // e
      (4850, TutorViseme.fv), // F
      (4960, TutorViseme.tongue), // l
      (5000, TutorViseme.round), // u
      (5070, TutorViseme.tongue), // ss
      (5160, TutorViseme.wide), // i
      (5210, TutorViseme.tongue), // n, d
      (5320, TutorViseme.open), // e
      (5430, TutorViseme.tongue), // n, en
      (5510, TutorViseme.wide), // G, e
      (5570, TutorViseme.sh), // s
      (5620, TutorViseme.bmp), // p
      (5670, TutorViseme.wide), // r, ä
      (5840, TutorViseme.ee), // ch
      (5890, TutorViseme.wide), // his smile
    ]),
  );

  /// "Sehr gut… jetzt weiß ich, wo du stehst. Dann können wir gerne loslegen
  /// und an Ausdruck, Tempo und Nuancen feilen!" (6.87 s)
  ///
  /// Encouraging; a blink in the pause after "stehst", a nod on "Tempo".
  static const closingB2 = OnboardingLine(
    text:
        'Sehr gut… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können wir '
        'gerne loslegen und an\u00A0Ausdruck, Tempo und\u00A0Nuancen '
        'feilen!',
    clip: 'audio/onboarding/closing_b2.m4a',
    clearAt: 560,
    end: 6790,
    face: [
      FaceCue(2470, gesture: TutorGesture.blink), // the "." pause
      FaceCue(5205, gesture: TutorGesture.nod), // TEMpo
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.tongue), // S
      (130, TutorViseme.wide), // e
      (280, TutorViseme.open), // r
      (330, TutorViseme.round), // g, u
      (480, TutorViseme.tongue), // t
      (580, TutorViseme.closed), // the "…" pause
      (740, TutorViseme.rest), // his smile
      (1080, TutorViseme.ee), // j
      (1130, TutorViseme.wide), // e
      (1200, TutorViseme.tongue), // t, z, t
      (1380, TutorViseme.open), // e
      (1500, TutorViseme.ee), // i
      (1540, TutorViseme.tongue), // ß
      (1610, TutorViseme.wide), // i
      (1680, TutorViseme.ee), // ch
      (1750, TutorViseme.fv), // w
      (1800, TutorViseme.round), // o
      (1990, TutorViseme.sh), // s
      (2050, TutorViseme.tongue), // t
      (2110, TutorViseme.wide), // e
      (2240, TutorViseme.tongue), // s, t
      (2400, TutorViseme.closed), // the "." pause
      (2560, TutorViseme.rest), // his smile
      (2930, TutorViseme.open), // a
      (2990, TutorViseme.tongue), // nn
      (3070, TutorViseme.round), // k, ö
      (3190, TutorViseme.tongue), // nn, en
      (3300, TutorViseme.ee), // i
      (3360, TutorViseme.open), // r
      (3390, TutorViseme.wide), // g, e
      (3620, TutorViseme.tongue), // l
      (3730, TutorViseme.round), // o
      (3800, TutorViseme.tongue), // s, l
      (3950, TutorViseme.wide), // e, g
      (4050, TutorViseme.tongue), // en
      (4290, TutorViseme.round), // u
      (4340, TutorViseme.tongue), // n, d
      (4430, TutorViseme.open), // a
      (4470, TutorViseme.tongue), // n
      (4550, TutorViseme.open), // A
      (4670, TutorViseme.round), // u
      (4710, TutorViseme.tongue), // s, d
      (4850, TutorViseme.round), // r, u, ck
      (5000, TutorViseme.closed), // a breath
      (5240, TutorViseme.tongue), // T
      (5290, TutorViseme.wide), // e
      (5370, TutorViseme.bmp), // m, p
      (5470, TutorViseme.round), // o, u
      (5850, TutorViseme.tongue), // n, d, N
      (6020, TutorViseme.round), // u
      (6090, TutorViseme.open), // an
      (6230, TutorViseme.tongue), // c, en
      (6390, TutorViseme.fv), // f
      (6490, TutorViseme.open), // e
      (6580, TutorViseme.ee), // i
      (6690, TutorViseme.tongue), // l, en
      (6790, TutorViseme.wide), // his smile
    ]),
  );

  /// "Beeindruckend… jetzt weiß ich, wo du stehst. Dann können wir gerne
  /// loslegen – auf Augenhöhe und bis ins Detail!" (6.58 s)
  ///
  /// Proud, the only time (its own sequence: his eyes closing as he says
  /// "Beeindruckend", a deep nod, his eyes open again), and nothing else but
  /// a blink in the dash's pause.
  static const closingC1 = OnboardingLine(
    text:
        'Beeindruckend… jetzt weiß ich, wo\u00A0du\u00A0stehst. Dann können '
        'wir gerne loslegen\u00A0– auf\u00A0Augenhöhe und bis '
        'ins\u00A0Detail!',
    clip: 'audio/onboarding/closing_c1.m4a',
    clearAt: 690,
    end: 6520,
    face: [
      FaceCue(0, mood: TutorMood.proud),
      FaceCue(4380, gesture: TutorGesture.blink), // the dash
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.wide), // e
      (100, TutorViseme.open), // e
      (250, TutorViseme.ee), // i
      (280, TutorViseme.tongue), // n, d
      (400, TutorViseme.round), // r, u, ck
      (620, TutorViseme.tongue), // n, d
      (710, TutorViseme.closed), // the "…" pause
      (870, TutorViseme.rest), // his smile
      (1240, TutorViseme.ee), // j
      (1320, TutorViseme.wide), // e
      (1370, TutorViseme.tongue), // t, z, t
      (1520, TutorViseme.open), // e
      (1660, TutorViseme.tongue), // ß
      (1720, TutorViseme.wide), // i
      (1770, TutorViseme.ee), // ch
      (1810, TutorViseme.fv), // w
      (1860, TutorViseme.round), // o
      (2030, TutorViseme.sh), // s
      (2090, TutorViseme.tongue), // t
      (2150, TutorViseme.wide), // e
      (2290, TutorViseme.tongue), // s, t
      (2440, TutorViseme.closed), // the "." pause
      (2600, TutorViseme.rest), // his smile
      (2960, TutorViseme.open), // a
      (3040, TutorViseme.tongue), // nn
      (3120, TutorViseme.round), // k, ö
      (3230, TutorViseme.tongue), // nn, en
      (3320, TutorViseme.fv), // w
      (3360, TutorViseme.ee), // i
      (3420, TutorViseme.open), // r
      (3460, TutorViseme.wide), // g, e
      (3640, TutorViseme.tongue), // n
      (3670, TutorViseme.wide), // e
      (3720, TutorViseme.tongue), // l
      (3850, TutorViseme.round), // o
      (3920, TutorViseme.tongue), // s, l
      (4150, TutorViseme.wide), // e, g
      (4210, TutorViseme.tongue), // en
      (4340, TutorViseme.closed), // the "–" pause
      (4500, TutorViseme.rest), // his smile
      (4810, TutorViseme.open), // a
      (4860, TutorViseme.round), // u
      (4890, TutorViseme.fv), // f
      (5120, TutorViseme.round), // u, g
      (5220, TutorViseme.tongue), // en
      (5340, TutorViseme.round), // h, ö
      (5570, TutorViseme.tongue), // n, d
      (5720, TutorViseme.bmp), // b
      (5750, TutorViseme.wide), // i
      (5820, TutorViseme.tongue), // s
      (5910, TutorViseme.wide), // i
      (5980, TutorViseme.tongue), // n, s, D
      (6180, TutorViseme.wide), // e
      (6230, TutorViseme.tongue), // t
      (6290, TutorViseme.open), // a
      (6430, TutorViseme.ee), // i, l
      (6520, TutorViseme.wide), // his smile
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

  /// What [level] reads under this line in English: its [hint], before the
  /// level is known (null: the bridge and the level question) and for A0
  /// and A1. Everyone else follows the German.
  String? hintFor(CefrLevel? level) => switch (level) {
    null || CefrLevel.a0 || CefrLevel.a1 => hint,
    _ => null,
  };

  /// The questions no tutor has a take of yet (2026-12-22): the native
  /// language, and for those with the exam goal which exam, and when.
  static const native = OnboardingLine.quiet(
    text: 'Was ist deine Muttersprache?',
    hint: 'What is your native language?',
  );
  static const exam = OnboardingLine.quiet(
    text: 'Welche Prüfung möchtest du machen?',
    hint: 'Which exam would you like to take?',
  );
  static const examDate = OnboardingLine.quiet(
    text: 'Wann ist deine Prüfung?',
    hint: 'When is your exam?',
  );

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
