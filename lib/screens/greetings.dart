import '../live/viseme_track.dart';
import '../widgets/tutor_lip_sync.dart';

/// Nico's first words on the sign-in screen: the greeting shown, and the
/// recording of him saying it, then "Ich bin Nico." and the [Invitation] to
/// sign in, with his mouth for all of it. Once signed in, the [Welcome].
class Greeting {
  /// [greeting] is the mouth for the greeting take; the invitation's
  /// follows from [inviteAt].
  Greeting({
    required this.text,
    required this.clip,
    required VisemeTrack greeting,
    required this.introAt,
    required this.inviteAt,
    required this.wordAt,
    required this.nameAt,
    this.pauseAt,
  }) : mouth = greeting.then(Invitation.mouth, at: inviteAt);

  final String text;

  /// The recording, a path under `assets/`: the greeting take, a short pause
  /// and the invitation take, spliced by
  /// german-tutor-backend/scripts/record_greetings.py (which keeps the takes).
  final String clip;

  /// The mouth shapes, timed by hand to [clip]'s sounds. A re-take needs
  /// them re-timed; test/screens/greetings_test.dart checks they still fit.
  final VisemeTrack mouth;

  /// Where "Ich bin Nico." starts in [clip], in ms.
  final int introAt;

  /// Where the greeting word's first sound is in [clip], in ms (his brow
  /// flash comes with it): the mouth's first key.
  final int wordAt;

  /// Where the stressed "Ni" of "Nico" is in [clip], in ms (his nod comes
  /// down onto it): the mouth's `ee` key of its i ("bin" and "Nico" share
  /// one long n, so the N has no key of its own).
  final int nameAt;

  /// Where he blinks in a long pause of the greeting take, if it has one
  /// ("Na, noch wach? … Ich bin Nico."), in ms: the greeting sentence's one
  /// blink, away from its brow flash and its nod. Null: none.
  final int? pauseAt;

  /// Where the invitation take starts in [clip], in ms (the splice prints
  /// it). [Invitation]'s times count from here.
  final int inviteAt;

  /// Where [Invitation] time [ms] falls in [clip].
  Duration invitationAt(int ms) => Duration(milliseconds: inviteAt + ms);

  static final gutenMorgen = Greeting(
    text: 'Guten Morgen!',
    clip: 'audio/greetings/guten_morgen.wav',
    greeting: _gutenMorgen,
    introAt: 813,
    inviteAt: 1920,
    wordAt: 80,
    nameAt: 1183,
  );
  static final hallo = Greeting(
    text: 'Hallo!',
    clip: 'audio/greetings/hallo.wav',
    greeting: _hallo,
    introAt: 620,
    inviteAt: 1560,
    wordAt: 80,
    nameAt: 915,
  );
  static final gutenAbend = Greeting(
    text: 'Guten Abend!',
    clip: 'audio/greetings/guten_abend.wav',
    greeting: _gutenAbend,
    introAt: 685,
    inviteAt: 1650,
    wordAt: 80,
    nameAt: 963,
  );
  static final nochWach = Greeting(
    text: 'Na, noch wach?',
    clip: 'audio/greetings/noch_wach.wav',
    greeting: _nochWach,
    introAt: 1983,
    inviteAt: 3020,
    wordAt: 80,
    nameAt: 2340,
    pauseAt: 1450,
  );

  static final all = [gutenMorgen, hallo, gutenAbend, nochWach];
}

/// The greeting for the time of day.
Greeting greetingFor(DateTime now) => switch (now.hour) {
  >= 5 && < 11 => Greeting.gutenMorgen,
  >= 11 && < 18 => Greeting.hallo,
  >= 18 => Greeting.gutenAbend,
  _ => Greeting.nochWach,
};

/// What Nico says after every greeting, while the sign-in buttons come in:
/// one take, spliced onto each greeting's (see [Greeting.inviteAt]). Times
/// are ms into the take.
abstract final class Invitation {
  static const text =
      'Melde dich mit Google oder Facebook an, dann können wir sprechen.';

  /// "Google" starts: its G is voiced from here (the burst is at 880).
  static const google = 830;

  /// "Facebook" starts: the f's hiss.
  static const facebook = 1420;

  /// "an," has ended: he looks back at you for "dann können wir sprechen".
  static const lookBack = 2090;

  /// "sprechen." has ended.
  static const end = 3255;

  /// Timed like the greetings (below), from a forced alignment of the take
  /// (wav2vec2 MMS) snapped to the clip's own 10 ms frames. How it's said:
  /// - "Melde": the m hums from 55 ms; the e of "-de" is a short schwa.
  /// - "dich mit": the lips close right after the ch, through the hummed m.
  /// - "Google" is said "Gugel": the lips round already in the closure of
  ///   its G, ahead of the u; the second g opens into a loud schwa, then l.
  /// - "oder" starts with a glottal stop; its "-er" is an open a.
  /// - "Facebook" is said "Fäisbuck": e then i, s, the lips pressed for the
  ///   b, then round for "-buck", staying round through the k.
  /// - The comma is a 0.3 s pause: lips together.
  /// - "können" swallows its e ("könn'n"): round from the k, then one long
  ///   n; w = upper teeth on the lip; "sprechen" = sch, p, a short r, e, ch,
  ///   and a syllabic n.
  static const mouth = VisemeTrack([
    (50, TutorViseme.bmp), // M
    (110, TutorViseme.wide), // e
    (180, TutorViseme.tongue), // l, d
    (248, TutorViseme.wide), // e
    (335, TutorViseme.tongue), // d
    (360, TutorViseme.wide), // i
    (478, TutorViseme.ee), // ch
    (570, TutorViseme.bmp), // m
    (678, TutorViseme.wide), // i
    (725, TutorViseme.tongue), // t
    (785, TutorViseme.round), // G, u
    (1042, TutorViseme.open), // g, e
    (1118, TutorViseme.tongue), // l
    (1218, TutorViseme.round), // o
    (1305, TutorViseme.tongue), // d
    (1330, TutorViseme.open), // er
    (1415, TutorViseme.fv), // F
    (1518, TutorViseme.wide), // a ("ä")
    (1585, TutorViseme.ee), // (i)
    (1625, TutorViseme.tongue), // s
    (1675, TutorViseme.bmp), // b
    (1725, TutorViseme.round), // oo, k
    (1858, TutorViseme.open), // a
    (1965, TutorViseme.tongue), // n
    (2090, TutorViseme.closed), // the comma
    (2385, TutorViseme.tongue), // d
    (2418, TutorViseme.open), // a
    (2488, TutorViseme.tongue), // nn
    (2578, TutorViseme.round), // k, ö
    (2688, TutorViseme.tongue), // nn
    (2766, TutorViseme.fv), // w
    (2788, TutorViseme.ee), // ie
    (2826, TutorViseme.sh), // sch
    (2886, TutorViseme.bmp), // p
    (2948, TutorViseme.open), // r
    (2978, TutorViseme.wide), // e
    (3068, TutorViseme.ee), // ch
    (3138, TutorViseme.tongue), // n
    (3255, TutorViseme.closed),
  ]);
}

/// What Nico says once a learner has signed in, as the screen shows it: one
/// take on its own, recorded and gain-matched to the greetings by
/// german-tutor-backend/scripts/record_greetings.py (line `willkommen`).
/// Times are ms into the clip.
abstract final class Welcome {
  static const text = 'Herzlich willkommen!';

  static const clip = 'audio/greetings/willkommen.wav';

  /// "willkommen." has ended: the n's hum dies away.
  static const end = 890;

  /// Timed like [Invitation.mouth]: a forced alignment of the take (wav2vec2
  /// MMS) snapped to the clip's own 10 ms frames. How it's said:
  /// - "Herz": the breathy H already has the e's spread lips; the r keeps
  ///   them; the z is a t and a long s (tongue), which runs into the l.
  /// - "lich": a short spread i, then the soft palatal ch (ee), as in "Ich".
  /// - "will": w = upper teeth on the lip; a short i; ll.
  /// - "kommen": the lips round already in the k's closure, ahead of the o;
  ///   pressed for the hummed mm; the e is a short schwa; then a long n.
  /// - After the word he smiles with closed lips (`wide`, quiet): exactly the
  ///   `TutorMood.welcome` pose, so when his voice lets go of the mouth
  ///   nothing moves. Ending `closed` made the mouth jump into the smile.
  static const mouth = VisemeTrack([
    (60, TutorViseme.wide), // H, e
    (185, TutorViseme.tongue), // rz, l
    (335, TutorViseme.wide), // i
    (380, TutorViseme.ee), // ch
    (435, TutorViseme.fv), // w
    (455, TutorViseme.wide), // i
    (490, TutorViseme.tongue), // ll
    (530, TutorViseme.round), // k, o
    (665, TutorViseme.bmp), // mm
    (710, TutorViseme.wide), // e
    (770, TutorViseme.tongue), // n
    (890, TutorViseme.wide), // the smile after the word
  ]);
}

// The greeting tracks, read off each clip's spectrum (level, formants, hiss)
// at 10 ms: each key is where a sound starts. Notes on how they're said:
// - "Ich": a short spread i, then the soft palatal ch, spread too (ee, not
//   sh, which rounds the lips).
// - "bin Nico": the n of "bin" and the N of "Nico" are one long n; the long
//   i of "Ni" spreads more than the short ones (ee vs wide); the lips round
//   for the o already during the k, as real lips do.
// - Lip closures (b, m) start where the sound drops out, before the burst.
// - Short pauses keep the lips together (closed); a long one gives the
//   mouth back to his smile (rest).
// Each ends `closed`, which holds through the pause into the invitation.

/// "Guten Morgen! Ich bin Nico." (1.63 s)
const _gutenMorgen = VisemeTrack([
  (80, TutorViseme.round), // Gu
  (140, TutorViseme.tongue), // t, n
  (245, TutorViseme.bmp), // M
  (290, TutorViseme.round), // o
  (415, TutorViseme.open), // r, g
  (500, TutorViseme.tongue), // n
  (600, TutorViseme.closed), // pause
  (813, TutorViseme.wide), // I
  (885, TutorViseme.ee), // ch
  (965, TutorViseme.bmp), // b
  (1020, TutorViseme.wide), // i
  (1080, TutorViseme.tongue), // n N
  (1183, TutorViseme.ee), // i
  (1255, TutorViseme.round), // k, o
  (1460, TutorViseme.closed),
]);

/// "Hallo! Ich bin Nico." (1.27 s), said "ha-LLO".
const _hallo = VisemeTrack([
  (80, TutorViseme.open), // H, a
  (150, TutorViseme.tongue), // ll
  (170, TutorViseme.round), // o
  (365, TutorViseme.closed), // pause
  (620, TutorViseme.wide), // I
  (660, TutorViseme.ee), // ch
  (725, TutorViseme.bmp), // b
  (770, TutorViseme.wide), // i
  (825, TutorViseme.tongue), // n N
  (915, TutorViseme.ee), // i
  (985, TutorViseme.round), // k, o
  (1180, TutorViseme.closed),
]);

/// "Guten Abend! Ich bin Nico." (1.37 s), "Abend" said "Abmd": the lips
/// close for the b and stay closed through the hummed m.
const _gutenAbend = VisemeTrack([
  (80, TutorViseme.round), // Gu
  (163, TutorViseme.tongue), // t, n
  (240, TutorViseme.open), // A
  (400, TutorViseme.bmp), // b, m
  (540, TutorViseme.tongue), // d
  (575, TutorViseme.closed), // pause
  (685, TutorViseme.wide), // I
  (735, TutorViseme.ee), // ch
  (790, TutorViseme.bmp), // b
  (840, TutorViseme.wide), // i
  (903, TutorViseme.tongue), // n N
  (963, TutorViseme.ee), // i
  (1050, TutorViseme.round), // k, o
  (1285, TutorViseme.closed),
]);

/// "Na, noch wach? Ich bin Nico." (2.74 s), with a long pause before "Ich".
const _nochWach = VisemeTrack([
  (80, TutorViseme.tongue), // N
  (173, TutorViseme.open), // a
  (445, TutorViseme.closed), // "Na," ends in a hum; pause
  (743, TutorViseme.tongue), // n
  (813, TutorViseme.round), // o, ch
  (970, TutorViseme.fv), // w
  (1023, TutorViseme.open), // a, ch
  (1230, TutorViseme.rest), // the long pause: his smile
  (1983, TutorViseme.wide), // I
  (2050, TutorViseme.ee), // ch
  (2115, TutorViseme.bmp), // b
  (2190, TutorViseme.wide), // i
  (2243, TutorViseme.tongue), // n N
  (2340, TutorViseme.ee), // i
  (2430, TutorViseme.round), // k, o
  (2630, TutorViseme.closed),
]);
