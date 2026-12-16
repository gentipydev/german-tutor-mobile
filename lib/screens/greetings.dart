import '../live/viseme_track.dart';
import '../widgets/tutor_lip_sync.dart';

/// Nico's first words on the sign-in screen: the greeting shown, and the
/// recording of him saying it, then "Ich bin Nico." and the [Invitation] to
/// sign in, with his mouth for all of it. Once signed in, the [Welcome].
class Greeting {
  /// [greeting] is the mouth for the greeting take; the [invitation]'s
  /// (another tutor's own; Nico's by default) follows from [inviteAt].
  Greeting({
    required this.text,
    required this.clip,
    required VisemeTrack greeting,
    required this.introAt,
    required this.inviteAt,
    required this.wordAt,
    required this.nameAt,
    this.pauseAt,
    VisemeTrack invitation = Invitation.mouth,
  }) : alone = greeting,
       mouth = greeting.then(invitation, at: inviteAt);

  final String text;

  /// The recording, a path under `assets/`: the greeting take, a short pause
  /// and the invitation take, spliced by
  /// german-tutor-backend/scripts/record_greetings.py (which keeps the takes).
  final String clip;

  /// The mouth shapes, timed by hand to [clip]'s sounds. A re-take needs
  /// them re-timed; test/screens/greetings_test.dart checks they still fit.
  final VisemeTrack mouth;

  /// The same for the greeting take by itself, up to "Nico." ([aloneClip]).
  final VisemeTrack alone;

  /// The greeting take by itself, without the invitation: what a tutor says
  /// in the carousel (`TutorChoiceScreen`). The recorder cuts it out of the
  /// same build as [clip], so every time up to the name holds for both.
  String get aloneClip => clip.replaceFirstMapped(
    RegExp(r'/([^/]+)$'),
    (file) => '/alone/${file[1]}',
  );

  /// "Nico." has ended, in ms.
  int get introEnd => alone.keys.last.$1;

  /// Where "Ich bin Nico." starts in [clip], in ms.
  final int introAt;

  /// Where the greeting word's first sound is in [clip], in ms (his brow
  /// flash comes with it): the mouth's first key.
  final int wordAt;

  /// Where the stressed "Ni" of "Nico" is in [clip], in ms (his nod comes
  /// down onto it): the mouth's `ee` key of its i ("bin" and "Nico" share
  /// one long n, so the N has no key of its own).
  final int nameAt;

  /// When his brows go up, and when his nod sets off: the flash rises over
  /// 117 ms, so it comes just before the word; the nod comes down onto the
  /// name's stressed syllable.
  int get browAt => wordAt - 50;
  int get nodAt => nameAt - 30;

  /// Where he blinks in a pause of the greeting take, if it has one (after
  /// "Na, noch wach?"), in ms: the greeting sentence's one
  /// blink, away from its brow flash and its nod. Null: none.
  final int? pauseAt;

  /// Where the invitation take starts in [clip], in ms (the splice prints
  /// it). [Invitation]'s times count from here.
  final int inviteAt;

  /// Where [Invitation] time [ms] falls in [clip].
  Duration invitationAt(int ms) => Duration(milliseconds: inviteAt + ms);

  static final gutenMorgen = Greeting(
    text: 'Guten Morgen!',
    clip: 'audio/greetings/guten_morgen.m4a',
    greeting: _gutenMorgen,
    introAt: 1050,
    inviteAt: 2100,
    wordAt: 40,
    nameAt: 1400,
  );
  static final hallo = Greeting(
    text: 'Hallo!',
    clip: 'audio/greetings/hallo.m4a',
    greeting: _hallo,
    introAt: 650,
    inviteAt: 1670,
    wordAt: 60,
    nameAt: 1010,
  );
  static final gutenAbend = Greeting(
    text: 'Guten Abend!',
    clip: 'audio/greetings/guten_abend.m4a',
    greeting: _gutenAbend,
    introAt: 1250,
    inviteAt: 2370,
    wordAt: 50,
    nameAt: 1700,
  );
  static final nochWach = Greeting(
    text: 'Na, noch wach?',
    clip: 'audio/greetings/noch_wach.m4a',
    greeting: _nochWach,
    introAt: 1160,
    inviteAt: 2030,
    wordAt: 40,
    nameAt: 1420,
    pauseAt: 800,
  );

  static final all = [gutenMorgen, hallo, gutenAbend, nochWach];
}

/// The part of the day a greeting is for.
enum DayPart {
  morning,
  day,
  evening,
  night;

  static DayPart of(DateTime now) => switch (now.hour) {
    >= 5 && < 11 => morning,
    >= 11 && < 18 => day,
    >= 18 => evening,
    _ => night,
  };
}

/// Nico's greeting for the time of day.
Greeting greetingFor(DateTime now) => switch (DayPart.of(now)) {
  DayPart.morning => Greeting.gutenMorgen,
  DayPart.day => Greeting.hallo,
  DayPart.evening => Greeting.gutenAbend,
  DayPart.night => Greeting.nochWach,
};

/// What Nico says after every greeting, while the sign-in buttons come in:
/// one take, spliced onto each greeting's (see [Greeting.inviteAt]). Times
/// are ms into the take.
abstract final class Invitation {
  static const text =
      'Melde dich mit Google oder Facebook an, dann können wir sprechen.';

  /// "Google" starts: its G is voiced from here, after its closure (the t
  /// of "mit" is released just before it).
  static const google = 760;

  /// "Facebook" starts: the f's hiss.
  static const facebook = 1240;

  /// "an," has ended: he looks back at you for "dann können wir sprechen".
  static const lookBack = 1970;

  /// "sprechen." has ended.
  static const end = 3280;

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
    (60, TutorViseme.bmp), // M
    (110, TutorViseme.wide), // e
    (200, TutorViseme.tongue), // l, d
    (290, TutorViseme.wide), // e
    (450, TutorViseme.ee), // ch
    (550, TutorViseme.bmp), // m
    (580, TutorViseme.wide), // i
    (630, TutorViseme.tongue), // t
    (700, TutorViseme.round), // G, u
    (880, TutorViseme.tongue), // l, e
    (1050, TutorViseme.round), // o
    (1160, TutorViseme.open), // er
    (1230, TutorViseme.fv), // F
    (1330, TutorViseme.wide), // a ("ä")
    (1420, TutorViseme.tongue), // s
    (1540, TutorViseme.bmp), // b
    (1590, TutorViseme.round), // oo, k
    (1680, TutorViseme.open), // a
    (1840, TutorViseme.tongue), // n
    (1990, TutorViseme.closed), // the comma
    (2280, TutorViseme.open), // a
    (2380, TutorViseme.tongue), // nn
    (2480, TutorViseme.round), // k, ö
    (2640, TutorViseme.tongue), // nn
    (2820, TutorViseme.ee), // ie
    (2910, TutorViseme.sh), // sch
    (2970, TutorViseme.bmp), // p
    (3020, TutorViseme.open), // r
    (3060, TutorViseme.wide), // e
    (3150, TutorViseme.ee), // ch
    (3240, TutorViseme.tongue), // n
    (3280, TutorViseme.closed),
  ]);
}

/// What Nico says once a learner has signed in, as the screen shows it: one
/// take on its own, recorded and gain-matched to the greetings by
/// german-tutor-backend/scripts/record_greetings.py (line `willkommen`).
/// Times are ms into the clip.
abstract final class Welcome {
  static const text = 'Herzlich willkommen!';

  static const clip = 'audio/greetings/willkommen.m4a';

  /// "willkommen." has ended: the n's hum dies away.
  static const end = 1210;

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
    (30, TutorViseme.wide), // H, e
    (240, TutorViseme.tongue), // rz, l
    (430, TutorViseme.wide), // i
    (500, TutorViseme.ee), // ch
    (630, TutorViseme.fv), // w
    (650, TutorViseme.wide), // i
    (740, TutorViseme.tongue), // ll
    (800, TutorViseme.round), // k, o
    (980, TutorViseme.bmp), // mm
    (1010, TutorViseme.wide), // e
    (1070, TutorViseme.tongue), // n
    (1210, TutorViseme.wide), // the smile after the word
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

/// "Guten Morgen! Ich bin Nico." (1.82 s)

const _gutenMorgen = VisemeTrack([
  (40, TutorViseme.round), // Gu
  (100, TutorViseme.tongue), // t, n
  (230, TutorViseme.bmp), // M
  (260, TutorViseme.round), // o
  (440, TutorViseme.open), // r, g
  (550, TutorViseme.tongue), // n
  (660, TutorViseme.closed), // pause
  (1050, TutorViseme.wide), // I
  (1130, TutorViseme.ee), // ch
  (1200, TutorViseme.bmp), // b
  (1250, TutorViseme.wide), // i
  (1300, TutorViseme.tongue), // n N
  (1400, TutorViseme.ee), // i
  (1510, TutorViseme.round), // k, o
  (1720, TutorViseme.closed),
]);

/// "Hallo! Ich bin Nico." (1.38 s), said "ha-LLO".

const _hallo = VisemeTrack([
  (60, TutorViseme.open), // H, a
  (130, TutorViseme.tongue), // ll
  (190, TutorViseme.round), // o
  (390, TutorViseme.closed), // pause
  (640, TutorViseme.wide), // I
  (730, TutorViseme.ee), // ch
  (770, TutorViseme.bmp), // b
  (850, TutorViseme.wide), // i
  (900, TutorViseme.tongue), // n N
  (1010, TutorViseme.ee), // i
  (1090, TutorViseme.round), // c, o
  (1280, TutorViseme.closed),
]);

/// "Guten Abend! Ich bin Nico." (2.24 s), "Abend" said "Abmd": the lips
/// close for the b and stay closed through the hummed m; a long pause before
/// "Ich", his smile in it.

const _gutenAbend = VisemeTrack([
  (50, TutorViseme.round), // Gu
  (170, TutorViseme.tongue), // t, n
  (300, TutorViseme.open), // A
  (470, TutorViseme.bmp), // b, m
  (670, TutorViseme.tongue), // d
  (720, TutorViseme.closed), // pause
  (880, TutorViseme.rest), // the long pause: his smile
  (1250, TutorViseme.wide), // I
  (1340, TutorViseme.ee), // ch
  (1440, TutorViseme.bmp), // b
  (1480, TutorViseme.wide), // i
  (1520, TutorViseme.tongue), // n N
  (1700, TutorViseme.ee), // i
  (1770, TutorViseme.round), // k, o
  (2020, TutorViseme.closed),
]);

/// "Na, noch wach? Ich bin Nico." (1.74 s), with short pauses after "Na,"
/// and "wach?"; he blinks in the second.

const _nochWach = VisemeTrack([
  (40, TutorViseme.open), // a
  (300, TutorViseme.tongue), // n
  (430, TutorViseme.round), // o, ch
  (550, TutorViseme.fv), // w
  (590, TutorViseme.open), // a, ch
  (760, TutorViseme.closed), // pause
  (1160, TutorViseme.wide), // I
  (1190, TutorViseme.ee), // ch
  (1220, TutorViseme.bmp), // b
  (1300, TutorViseme.wide), // i
  (1340, TutorViseme.tongue), // n N
  (1420, TutorViseme.ee), // i
  (1490, TutorViseme.round), // k, o
  (1680, TutorViseme.closed),
]);
