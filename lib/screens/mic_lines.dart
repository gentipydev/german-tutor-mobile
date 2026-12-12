import '../live/viseme_track.dart';
import '../widgets/tutor_character.dart';
import 'onboarding_lines.dart';

/// What Nico says on the mic page (`MicScreen`): he asks for the mic, asks
/// the learner to say hello, and answers what happens. Each line is an
/// [OnboardingLine], timed and checked the same way (but not one of
/// [OnboardingLine.all]): its English [OnboardingLine.hint] shows under it
/// for A0, A1 or an unknown level; [OnboardingLine.chipsAt] is the word the
/// page's buttons come in on.
///
/// The clips are takes of his live voice (GPT-Live `gpt-live-1`, `cedar`, as
/// onboarding's), recorded and gain-matched to the greetings by
/// german-tutor-backend/scripts/record_greetings.py (lines `mic_…`), picked
/// with a speech recogniser and the alignment's letter scores
/// (tools/face_check/onboarding_audio_2026_12_04/pick_takes.py). The mouths
/// come from tools/voice_timing (MMS letters snapped to the clip's frames),
/// short shapes dropped, each line ending in his smile (wide).
/// test/screens/mic_lines_test.dart checks they still fit; a re-take needs
/// its line re-timed.
///
/// His face: the Lesson screen's, calm. Each line starts attentive or
/// encouraging, has at most one gesture on a stressed word and at most one
/// blink a sentence, in a pause.
abstract final class MicLines {
  /// "Gleich sprechen wir zusammen… dafür brauche ich dein Mikrofon."
  /// (3.81 s)
  ///
  /// He asks for the mic, warmly: the buttons come in on "Mikrofon", and he
  /// nods on its last, stressed syllable ("-FON").
  static const ask = OnboardingLine(
    text: 'Gleich sprechen wir zusammen… dafür brauche ich dein Mikrofon.',
    hint: "We'll talk in a moment… for that I need your microphone.",
    clip: 'audio/mic/ask.wav',
    end: 3750,
    chipsAt: 3140, // Mikrofon
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(1500, gesture: TutorGesture.blink), // the "…" pause
      FaceCue(3460, gesture: TutorGesture.nod), // MikroFON
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.tongue), // G, l
      (140, TutorViseme.open), // e
      (240, TutorViseme.wide), // i, ch
      (330, TutorViseme.sh), // s
      (410, TutorViseme.bmp), // p
      (460, TutorViseme.wide), // r, e
      (600, TutorViseme.ee), // ch, e
      (700, TutorViseme.tongue), // n, w
      (830, TutorViseme.ee), // i
      (900, TutorViseme.open), // r
      (940, TutorViseme.tongue), // z
      (1020, TutorViseme.round), // u
      (1090, TutorViseme.tongue), // s
      (1160, TutorViseme.open), // a
      (1250, TutorViseme.bmp), // mm
      (1300, TutorViseme.tongue), // e, n
      (1480, TutorViseme.closed), // the "…" pause
      (1630, TutorViseme.rest), // his smile
      (1940, TutorViseme.tongue), // d
      (1970, TutorViseme.open), // a
      (2120, TutorViseme.fv), // f
      (2200, TutorViseme.round), // ü
      (2280, TutorViseme.open), // r
      (2320, TutorViseme.bmp), // b
      (2340, TutorViseme.open), // r, a
      (2510, TutorViseme.round), // u, ch
      (2600, TutorViseme.wide), // e, i
      (2780, TutorViseme.ee), // ch
      (2850, TutorViseme.tongue), // d
      (2920, TutorViseme.open), // e
      (3020, TutorViseme.ee), // i
      (3060, TutorViseme.tongue), // n
      (3140, TutorViseme.bmp), // M
      (3250, TutorViseme.wide), // i, k
      (3290, TutorViseme.open), // r
      (3380, TutorViseme.round), // o
      (3460, TutorViseme.fv), // f
      (3520, TutorViseme.round), // o
      (3700, TutorViseme.tongue), // n
      (3790, TutorViseme.wide), // his smile
    ]),
  );

  /// "Sag mal: „Hallo, Nico!“" (1.71 s)
  ///
  /// He asks for a hello, a short pause at the colon, then the words for
  /// the learner to say, a brow flash on "HALlo".
  static const say = OnboardingLine(
    text: 'Sag mal: „Hallo, Nico!“',
    hint: 'Say: “Hallo, Nico!”',
    clip: 'audio/mic/say.wav',
    end: 1650,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(560, gesture: TutorGesture.blink), // the colon's pause
      FaceCue(1080, gesture: TutorGesture.browFlash), // HALlo
    ],
    mouth: VisemeTrack([
      (30, TutorViseme.tongue), // S
      (100, TutorViseme.open), // a, g
      (220, TutorViseme.bmp), // m
      (320, TutorViseme.open), // a
      (460, TutorViseme.tongue), // l
      (520, TutorViseme.closed), // the colon's pause
      (670, TutorViseme.rest), // his smile
      (1060, TutorViseme.open), // H, a
      (1180, TutorViseme.tongue), // ll
      (1220, TutorViseme.round), // o
      (1300, TutorViseme.tongue), // N
      (1440, TutorViseme.ee), // i, c
      (1490, TutorViseme.round), // o
      (1690, TutorViseme.wide), // his smile
    ]),
  );

  /// "Super… ich höre dich gut!" (1.72 s)
  ///
  /// He has heard them: glad, a nod on "GUT".
  static const heard = OnboardingLine(
    text: 'Super… ich höre dich gut!',
    hint: 'Great… I can hear you well!',
    clip: 'audio/mic/heard.wav',
    end: 1640,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(540, gesture: TutorGesture.blink), // the "…" pause
      FaceCue(1370, gesture: TutorGesture.nod), // GUT
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.tongue), // S
      (170, TutorViseme.round), // u
      (280, TutorViseme.bmp), // p
      (350, TutorViseme.open), // e, r
      (500, TutorViseme.closed), // the "…" pause
      (840, TutorViseme.wide), // i
      (890, TutorViseme.ee), // ch
      (950, TutorViseme.round), // h, ö
      (1110, TutorViseme.open), // r
      (1150, TutorViseme.wide), // e, d, i
      (1300, TutorViseme.ee), // ch
      (1370, TutorViseme.round), // g, u
      (1580, TutorViseme.tongue), // t
      (1690, TutorViseme.wide), // his smile
    ]),
  );

  /// "Hmm… ich höre dich noch nicht. Versuche es noch einmal!" (2.92 s)
  ///
  /// He didn't hear them: listening closely ("Hmm", his lips together),
  /// then warmly, a nod on "verSUche"; the buttons come in on "Versuche".
  static const quiet = OnboardingLine(
    text: 'Hmm… ich höre dich noch nicht. Versuche es noch einmal!',
    hint: "Hmm… I can't hear you yet. Try again!",
    clip: 'audio/mic/quiet.wav',
    end: 2820,
    chipsAt: 1920, // Versuche
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(1560, gesture: TutorGesture.blink), // the "." pause
      FaceCue(2060, gesture: TutorGesture.nod), // verSUche
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.bmp), // H, mm
      (500, TutorViseme.closed), // the "…" pause
      (700, TutorViseme.wide), // i
      (740, TutorViseme.ee), // ch
      (800, TutorViseme.round), // h, ö
      (970, TutorViseme.wide), // r, e, d, i
      (1120, TutorViseme.ee), // ch
      (1190, TutorViseme.tongue), // n
      (1220, TutorViseme.round), // o, ch
      (1370, TutorViseme.tongue), // n
      (1420, TutorViseme.wide), // i
      (1480, TutorViseme.ee), // ch, t
      (1530, TutorViseme.closed), // the "." pause
      (1680, TutorViseme.rest), // his smile
      (1920, TutorViseme.fv), // V
      (1980, TutorViseme.wide), // e, r
      (2050, TutorViseme.tongue), // s
      (2080, TutorViseme.round), // u, ch
      (2210, TutorViseme.wide), // e, e
      (2280, TutorViseme.tongue), // s, n
      (2380, TutorViseme.round), // o, ch
      (2510, TutorViseme.open), // e, i
      (2610, TutorViseme.tongue), // n
      (2650, TutorViseme.bmp), // m
      (2670, TutorViseme.open), // a
      (2780, TutorViseme.tongue), // l
      (2870, TutorViseme.wide), // his smile
    ]),
  );

  /// "Kein Problem! Du kannst das Mikrofon später in den Einstellungen
  /// erlauben." (3.54 s)
  ///
  /// The learner said no: he's fine with it, a nod on "ProBLEM"; the
  /// buttons come in on "Einstellungen".
  static const denied = OnboardingLine(
    text:
        'Kein Problem! Du kannst das Mikrofon später in den '
        'Einstellungen erlauben.',
    hint: 'No problem! You can allow the microphone later in Settings.',
    clip: 'audio/mic/denied.wav',
    end: 3480,
    chipsAt: 2540, // Einstellungen
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(410, gesture: TutorGesture.nod), // ProBLEM
      FaceCue(720, gesture: TutorGesture.blink), // the "!" pause
    ],
    mouth: VisemeTrack([
      (30, TutorViseme.open), // K, e, i
      (180, TutorViseme.tongue), // n
      (250, TutorViseme.bmp), // P
      (280, TutorViseme.round), // r, o
      (390, TutorViseme.bmp), // b
      (410, TutorViseme.tongue), // l
      (480, TutorViseme.wide), // e
      (600, TutorViseme.bmp), // m
      (680, TutorViseme.closed), // the "!" pause
      (990, TutorViseme.tongue), // D
      (1020, TutorViseme.round), // u
      (1080, TutorViseme.open), // k, a
      (1200, TutorViseme.tongue), // nn, s, t, d
      (1380, TutorViseme.open), // a
      (1410, TutorViseme.tongue), // s
      (1480, TutorViseme.bmp), // M
      (1520, TutorViseme.wide), // i, k
      (1590, TutorViseme.open), // r
      (1650, TutorViseme.round), // o
      (1720, TutorViseme.fv), // f
      (1780, TutorViseme.round), // o
      (1880, TutorViseme.tongue), // n
      (1940, TutorViseme.sh), // s
      (2000, TutorViseme.bmp), // p
      (2070, TutorViseme.wide), // ä
      (2200, TutorViseme.tongue), // t
      (2260, TutorViseme.wide), // e, r, i
      (2390, TutorViseme.tongue), // n, d
      (2460, TutorViseme.wide), // e
      (2500, TutorViseme.tongue), // n
      (2540, TutorViseme.open), // E
      (2650, TutorViseme.ee), // i
      (2690, TutorViseme.tongue), // n
      (2740, TutorViseme.sh), // s
      (2780, TutorViseme.tongue), // t
      (2840, TutorViseme.wide), // e
      (2870, TutorViseme.tongue), // ll
      (2920, TutorViseme.round), // u, n, g
      (3020, TutorViseme.wide), // e
      (3050, TutorViseme.tongue), // n
      (3100, TutorViseme.wide), // e, r
      (3200, TutorViseme.tongue), // l
      (3230, TutorViseme.open), // a
      (3310, TutorViseme.round), // u
      (3350, TutorViseme.bmp), // b
      (3390, TutorViseme.tongue), // e, n
      (3530, TutorViseme.wide), // his smile
    ]),
  );

  /// "Dein Mikrofon ist noch aus… du kannst es in den Einstellungen
  /// anschalten." (4.11 s)
  ///
  /// The mic was already off when he came to it: a calm reminder, a nod on
  /// "AUS"; the buttons come in on "Einstellungen".
  static const off = OnboardingLine(
    text:
        'Dein Mikrofon ist noch aus… du kannst es in den Einstellungen '
        'anschalten.',
    hint: 'Your microphone is still off… you can turn it on in Settings.',
    clip: 'audio/mic/off.wav',
    end: 4040,
    chipsAt: 3000, // Einstellungen
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(1110, gesture: TutorGesture.nod), // AUS
      FaceCue(1480, gesture: TutorGesture.blink), // the "…" pause
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.open), // D, e, i
      (160, TutorViseme.tongue), // n
      (190, TutorViseme.bmp), // M
      (250, TutorViseme.wide), // i, k
      (320, TutorViseme.open), // r
      (400, TutorViseme.round), // o
      (470, TutorViseme.fv), // f
      (570, TutorViseme.round), // o
      (690, TutorViseme.tongue), // n
      (740, TutorViseme.wide), // i
      (810, TutorViseme.tongue), // s, t, n
      (950, TutorViseme.round), // o, ch
      (1110, TutorViseme.open), // a
      (1270, TutorViseme.round), // u
      (1320, TutorViseme.tongue), // s
      (1440, TutorViseme.closed), // the "…" pause
      (1590, TutorViseme.rest), // his smile
      (1960, TutorViseme.tongue), // d
      (1980, TutorViseme.round), // u
      (2130, TutorViseme.open), // k, a
      (2330, TutorViseme.tongue), // nn, s, t
      (2510, TutorViseme.wide), // e
      (2550, TutorViseme.tongue), // s
      (2660, TutorViseme.wide), // i
      (2770, TutorViseme.tongue), // n, d
      (2860, TutorViseme.wide), // e
      (2890, TutorViseme.tongue), // n
      (3000, TutorViseme.open), // E, i
      (3120, TutorViseme.tongue), // n
      (3160, TutorViseme.sh), // s
      (3230, TutorViseme.tongue), // t
      (3280, TutorViseme.wide), // e
      (3350, TutorViseme.tongue), // ll
      (3390, TutorViseme.round), // u, n, g
      (3500, TutorViseme.wide), // e
      (3530, TutorViseme.tongue), // n
      (3680, TutorViseme.open), // a
      (3760, TutorViseme.tongue), // n
      (3830, TutorViseme.sh), // sch
      (3930, TutorViseme.open), // a
      (3980, TutorViseme.tongue), // l, t, e, n
      (4090, TutorViseme.wide), // his smile
    ]),
  );

  /// Every line, in the order the page loads them: the likeliest first.
  static const all = [ask, say, heard, quiet, denied, off];
}
