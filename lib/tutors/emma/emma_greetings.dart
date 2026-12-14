// Made by tools/timing/make_emma.py of the tutors session from the forced
// alignment of her takes (record_greetings.py --tutor emma), Nico's moments
// moved onto the same words. A re-take needs its line made again;
// the line tests fail until it fits.
import '../../live/viseme_track.dart';
import '../../screens/greetings.dart';
import '../../widgets/tutor_lip_sync.dart';
import '../tutor_lines.dart';

/// Emma's greetings: "Guten Morgen! Ich bin Emma.", then the invitation.
final emmaGreetings = Greetings(
  morning: Greeting(
    text: 'Guten Morgen!',
    clip: 'audio/emma/greetings/guten_morgen.wav',
    greeting: _gutenMorgen,
    invitation: _invitation,
    introAt: 1640,
    inviteAt: 2690,
    wordAt: 60,
    nameAt: 2050,
  ),
  day: Greeting(
    text: 'Hallo!',
    clip: 'audio/emma/greetings/hallo.wav',
    greeting: _hallo,
    invitation: _invitation,
    introAt: 1030,
    inviteAt: 2150,
    wordAt: 60,
    nameAt: 1460,
  ),
  evening: Greeting(
    text: 'Guten Abend!',
    clip: 'audio/emma/greetings/guten_abend.wav',
    greeting: _gutenAbend,
    invitation: _invitation,
    introAt: 1550,
    inviteAt: 2800,
    wordAt: 50,
    nameAt: 2050,
  ),
  night: Greeting(
    text: 'Na, noch wach?',
    clip: 'audio/emma/greetings/noch_wach.wav',
    greeting: _nochWach,
    invitation: _invitation,
    introAt: 1230,
    inviteAt: 2450,
    wordAt: 60,
    nameAt: 1750,
    pauseAt: 980,
  ),
);

const emmaInvitation = InvitationLine(
  text: 'Melde dich mit Google oder Facebook an, dann können wir sprechen.',
  clip: 'audio/emma/greetings/alone/invite.wav',
  mouth: _invitation,
  google: 790,
  facebook: 1450,
  lookBack: 2320,
  end: 3830,
);

const emmaWelcome = WelcomeLine(
  text: 'Herzlich willkommen!',
  clip: 'audio/emma/greetings/willkommen.wav',
  mouth: _welcome,
  end: 1400,
);

/// "Melde dich mit Google oder Facebook an, dann können wir sprechen."
/// (3.89 s)
const _invitation = VisemeTrack([
  (60, TutorViseme.bmp), // M
  (110, TutorViseme.wide), // e
  (250, TutorViseme.tongue), // l, d
  (300, TutorViseme.wide), // e
  (500, TutorViseme.ee), // ch
  (570, TutorViseme.bmp), // m
  (610, TutorViseme.wide), // i
  (660, TutorViseme.tongue), // t
  (760, TutorViseme.round), // G, u
  (970, TutorViseme.open), // g
  (1010, TutorViseme.tongue), // l, e
  (1250, TutorViseme.round), // o
  (1340, TutorViseme.open), // er
  (1450, TutorViseme.fv), // F
  (1560, TutorViseme.wide), // a ("ä")
  (1700, TutorViseme.tongue), // s
  (1800, TutorViseme.bmp), // b
  (1840, TutorViseme.round), // oo, k
  (1980, TutorViseme.open), // a
  (2160, TutorViseme.tongue), // n
  (2340, TutorViseme.closed), // the comma
  (2650, TutorViseme.open), // a
  (2760, TutorViseme.tongue), // nn
  (2870, TutorViseme.round), // k, ö
  (3070, TutorViseme.tongue), // nn
  (3240, TutorViseme.ee), // ie
  (3330, TutorViseme.sh), // sch
  (3400, TutorViseme.bmp), // p
  (3460, TutorViseme.open), // r
  (3510, TutorViseme.wide), // e
  (3610, TutorViseme.ee), // ch
  (3760, TutorViseme.tongue), // n
  (3830, TutorViseme.closed),
]);

/// "Herzlich willkommen!" (1.46 s)
const _welcome = VisemeTrack([
  (80, TutorViseme.wide), // H, e
  (350, TutorViseme.tongue), // rz, l
  (510, TutorViseme.wide), // i
  (610, TutorViseme.ee), // ch
  (690, TutorViseme.fv), // w
  (740, TutorViseme.wide), // i
  (810, TutorViseme.tongue), // ll
  (880, TutorViseme.round), // k, o
  (1090, TutorViseme.bmp), // mm
  (1160, TutorViseme.wide), // e
  (1220, TutorViseme.tongue), // n
  (1400, TutorViseme.wide), // the smile after the word
]);

/// "Guten Morgen! Ich bin Emma." (2.41 s)
const _gutenMorgen = VisemeTrack([
  (60, TutorViseme.round), // Gu
  (220, TutorViseme.tongue), // t, n
  (480, TutorViseme.bmp), // M
  (560, TutorViseme.round), // o
  (780, TutorViseme.open), // r, g
  (880, TutorViseme.tongue), // n
  (1110, TutorViseme.closed), // pause
  (1270, TutorViseme.rest), // her smile
  (1640, TutorViseme.wide), // I
  (1700, TutorViseme.ee), // ch
  (1780, TutorViseme.bmp), // b
  (1840, TutorViseme.wide), // i
  (1910, TutorViseme.tongue), // n N
  (2050, TutorViseme.wide), // e
  (2110, TutorViseme.bmp), // mm
  (2200, TutorViseme.open), // a
  (2320, TutorViseme.closed),
]);

/// "Hallo! Ich bin Emma." (1.86 s)
const _hallo = VisemeTrack([
  (60, TutorViseme.open), // H, a
  (200, TutorViseme.tongue), // ll
  (340, TutorViseme.round), // o
  (500, TutorViseme.closed), // pause
  (660, TutorViseme.rest), // her smile
  (1020, TutorViseme.wide), // I
  (1120, TutorViseme.ee), // ch
  (1200, TutorViseme.bmp), // b
  (1270, TutorViseme.wide), // i
  (1330, TutorViseme.tongue), // n N
  (1460, TutorViseme.wide), // e
  (1550, TutorViseme.bmp), // mm
  (1620, TutorViseme.open), // a
  (1770, TutorViseme.closed),
]);

/// "Guten Abend! Ich bin Emma." (2.51 s)
const _gutenAbend = VisemeTrack([
  (50, TutorViseme.round), // Gu
  (200, TutorViseme.tongue), // t, n
  (470, TutorViseme.open), // A
  (690, TutorViseme.bmp), // b, m
  (920, TutorViseme.tongue), // d
  (1020, TutorViseme.closed), // pause
  (1180, TutorViseme.rest), // the long pause: her smile
  (1540, TutorViseme.wide), // I
  (1670, TutorViseme.ee), // ch
  (1770, TutorViseme.bmp), // b
  (1870, TutorViseme.wide), // i
  (1940, TutorViseme.tongue), // n N
  (2050, TutorViseme.wide), // e
  (2160, TutorViseme.bmp), // mm
  (2220, TutorViseme.open), // a
  (2410, TutorViseme.closed),
]);

/// "Na, noch wach? Ich bin Emma." (2.17 s)
const _nochWach = VisemeTrack([
  (60, TutorViseme.tongue), // n
  (130, TutorViseme.open), // a
  (350, TutorViseme.tongue), // n
  (470, TutorViseme.round), // o, ch
  (620, TutorViseme.fv), // w
  (680, TutorViseme.open), // a, ch
  (940, TutorViseme.closed), // pause
  (1230, TutorViseme.wide), // I
  (1330, TutorViseme.ee), // ch
  (1420, TutorViseme.bmp), // b
  (1510, TutorViseme.wide), // i
  (1580, TutorViseme.tongue), // n N
  (1750, TutorViseme.wide), // e
  (1840, TutorViseme.bmp), // mm
  (1920, TutorViseme.open), // a
  (2090, TutorViseme.closed),
]);
