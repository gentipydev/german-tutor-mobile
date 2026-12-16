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
/// The clips are takes of his live voice (GPT-Live `gpt-live-1.1`, `cedar`, as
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
  /// (3.36 s)
  ///
  /// He asks for the mic, warmly: the buttons come in on "Mikrofon", and he
  /// nods on its last, stressed syllable ("-FON").
  static const ask = OnboardingLine(
    text: 'Gleich sprechen wir zusammen… dafür brauche ich dein Mikrofon.',
    hint: "We'll talk in a moment… for that I need your microphone.",
    clip: 'audio/mic/ask.m4a',
    end: 3290,
    chipsAt: 2680, // Mikrofon
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(1330, gesture: TutorGesture.blink), // the "…" pause
      FaceCue(2990, gesture: TutorGesture.nod), // MikroFON
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.tongue), // G, l
      (130, TutorViseme.open), // e
      (240, TutorViseme.wide), // i, ch
      (340, TutorViseme.sh), // s
      (410, TutorViseme.bmp), // p
      (450, TutorViseme.wide), // r, e
      (580, TutorViseme.ee), // ch, e
      (680, TutorViseme.tongue), // n, w
      (760, TutorViseme.ee), // i
      (820, TutorViseme.open), // r
      (850, TutorViseme.tongue), // z
      (920, TutorViseme.round), // u
      (990, TutorViseme.tongue), // s
      (1040, TutorViseme.open), // a
      (1130, TutorViseme.bmp), // mm
      (1180, TutorViseme.tongue), // e, n
      (1310, TutorViseme.closed), // the "…" pause
      (1470, TutorViseme.rest), // his smile
      (1830, TutorViseme.open), // a
      (1960, TutorViseme.fv), // f
      (2040, TutorViseme.round), // ü
      (2100, TutorViseme.bmp), // b (lips together, added 2026-12-10)
      (2160, TutorViseme.open), // r, a
      (2310, TutorViseme.round), // u, ch
      (2400, TutorViseme.wide), // e, i
      (2540, TutorViseme.tongue), // d
      (2600, TutorViseme.open), // e
      (2630, TutorViseme.ee), // i
      (2680, TutorViseme.bmp), // M
      (2780, TutorViseme.wide), // i, k
      (2830, TutorViseme.open), // r
      (2910, TutorViseme.round), // o
      (2990, TutorViseme.fv), // f
      (3060, TutorViseme.round), // o
      (3170, TutorViseme.tongue), // n
      (3290, TutorViseme.wide), // his smile
    ]),
  );

  /// "Sag mal: „Hallo, Nico!“" (2.04 s)
  ///
  /// He asks for a hello, a short pause at the colon, then the words for
  /// the learner to say, a brow flash on "HALlo".
  static const say = OnboardingLine(
    text: 'Sag mal: „Hallo, Nico!“',
    hint: 'Say: “Hallo, Nico!”',
    clip: 'audio/mic/say.m4a',
    end: 1960,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(770, gesture: TutorGesture.blink), // the colon's pause
      FaceCue(1280, gesture: TutorGesture.browFlash), // HALlo
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.tongue), // S
      (180, TutorViseme.open), // a, g
      (430, TutorViseme.bmp), // m
      (480, TutorViseme.open), // a
      (640, TutorViseme.tongue), // l
      (760, TutorViseme.closed), // the colon's pause
      (920, TutorViseme.rest), // his smile
      (1260, TutorViseme.open), // H, a
      (1370, TutorViseme.tongue), // ll
      (1420, TutorViseme.round), // o
      (1520, TutorViseme.tongue), // N
      (1690, TutorViseme.ee), // i, c
      (1750, TutorViseme.round), // o
      (1960, TutorViseme.wide), // his smile
    ]),
  );

  /// "Super… ich höre dich gut!" (2.04 s)
  ///
  /// He has heard them: glad, a nod on "GUT".
  static const heard = OnboardingLine(
    text: 'Super… ich höre dich gut!',
    hint: 'Great… I can hear you well!',
    clip: 'audio/mic/heard.m4a',
    end: 1950,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(680, gesture: TutorGesture.blink), // the "…" pause
      FaceCue(1670, gesture: TutorGesture.nod), // GUT
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.tongue), // S
      (250, TutorViseme.round), // u
      (340, TutorViseme.bmp), // p
      (430, TutorViseme.open), // e, r
      (600, TutorViseme.closed), // the "…" pause
      (900, TutorViseme.wide), // i
      (990, TutorViseme.ee), // ch
      (1080, TutorViseme.round), // h, ö
      (1230, TutorViseme.open), // r
      (1270, TutorViseme.wide), // e, d, i
      (1490, TutorViseme.ee), // ch
      (1670, TutorViseme.round), // g, u
      (1840, TutorViseme.tongue), // t
      (1950, TutorViseme.wide), // his smile
    ]),
  );

  /// "Hmm… ich höre dich noch nicht. Versuche es noch einmal!" (3.65 s)
  ///
  /// He didn't hear them: listening closely ("Hmm", his lips together),
  /// then warmly, a nod on "verSUche"; the buttons come in on "Versuche".
  static const quiet = OnboardingLine(
    text: 'Hmm… ich höre dich noch nicht. Versuche es noch einmal!',
    hint: "Hmm… I can't hear you yet. Try again!",
    clip: 'audio/mic/quiet.m4a',
    end: 3580,
    chipsAt: 2430, // Versuche
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(2010, gesture: TutorGesture.blink), // the "." pause
      FaceCue(2550, gesture: TutorGesture.nod), // verSUche
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.bmp), // H, mm
      (800, TutorViseme.closed), // the "…" pause
      (1020, TutorViseme.wide), // i
      (1070, TutorViseme.ee), // ch
      (1160, TutorViseme.round), // h, ö
      (1360, TutorViseme.wide), // r, e, d, i
      (1550, TutorViseme.ee), // ch
      (1600, TutorViseme.tongue), // n
      (1650, TutorViseme.round), // o, ch
      (1760, TutorViseme.tongue), // n
      (1830, TutorViseme.wide), // i
      (1910, TutorViseme.ee), // ch, t
      (1940, TutorViseme.closed), // the "." pause
      (2100, TutorViseme.rest), // his smile
      (2430, TutorViseme.fv), // V
      (2460, TutorViseme.wide), // e, r
      (2540, TutorViseme.tongue), // s
      (2610, TutorViseme.round), // u, ch
      (2760, TutorViseme.wide), // e, e
      (2920, TutorViseme.tongue), // s, n
      (3040, TutorViseme.round), // o, ch
      (3140, TutorViseme.open), // e, i
      (3320, TutorViseme.tongue), // n
      (3360, TutorViseme.bmp), // m
      (3410, TutorViseme.open), // a
      (3520, TutorViseme.tongue), // l
      (3580, TutorViseme.wide), // his smile
    ]),
  );

  /// "Kein Problem! Du kannst das Mikrofon später in den Einstellungen
  /// erlauben." (3.74 s)
  ///
  /// The learner said no: he's fine with it, a nod on "ProBLEM"; the
  /// buttons come in on "Einstellungen".
  static const denied = OnboardingLine(
    text:
        'Kein Problem! Du kannst das Mikrofon später in den '
        'Einstellungen erlauben.',
    hint: 'No problem! You can allow the microphone later in Settings.',
    clip: 'audio/mic/denied.m4a',
    end: 3670,
    chipsAt: 2670, // Einstellungen
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(380, gesture: TutorGesture.nod), // ProBLEM
      FaceCue(690, gesture: TutorGesture.blink), // the "!" pause
    ],
    mouth: VisemeTrack([
      (50, TutorViseme.open), // K, e, i
      (200, TutorViseme.tongue), // n
      (220, TutorViseme.bmp), // p (lips together, added 2026-12-10)
      (260, TutorViseme.round), // r, o
      (360, TutorViseme.bmp), // b (lips together, added 2026-12-10)
      (410, TutorViseme.tongue), // l
      (460, TutorViseme.wide), // e
      (570, TutorViseme.bmp), // m
      (670, TutorViseme.closed), // the "!" pause
      (830, TutorViseme.rest), // his smile
      (1200, TutorViseme.round), // u
      (1280, TutorViseme.open), // k, a
      (1420, TutorViseme.tongue), // nn, s, t, d
      (1560, TutorViseme.open), // a
      (1590, TutorViseme.tongue), // s
      (1650, TutorViseme.bmp), // M
      (1700, TutorViseme.wide), // i, k
      (1770, TutorViseme.open), // r
      (1840, TutorViseme.round), // o
      (1870, TutorViseme.fv), // f
      (1960, TutorViseme.round), // o
      (2060, TutorViseme.tongue), // n
      (2100, TutorViseme.sh), // s
      (2160, TutorViseme.bmp), // p
      (2240, TutorViseme.wide), // ä
      (2530, TutorViseme.tongue), // n, d
      (2600, TutorViseme.wide), // e
      (2630, TutorViseme.tongue), // n
      (2670, TutorViseme.open), // E
      (2830, TutorViseme.tongue), // n
      (2870, TutorViseme.sh), // s
      (2930, TutorViseme.tongue), // t
      (2990, TutorViseme.wide), // e
      (3060, TutorViseme.tongue), // ll
      (3090, TutorViseme.round), // u, n, g
      (3200, TutorViseme.wide), // e
      (3230, TutorViseme.tongue), // n
      (3280, TutorViseme.wide), // e, r
      (3370, TutorViseme.tongue), // l
      (3430, TutorViseme.open), // a
      (3530, TutorViseme.round), // u
      (3550, TutorViseme.bmp), // b (lips together, added 2026-12-10)
      (3610, TutorViseme.tongue), // e, n
      (3670, TutorViseme.wide), // his smile
    ]),
  );

  /// "Dein Mikrofon ist noch aus… du kannst es in den Einstellungen
  /// anschalten." (4.85 s)
  ///
  /// The mic was already off when he came to it: a calm reminder, a nod on
  /// "AUS"; the buttons come in on "Einstellungen".
  static const off = OnboardingLine(
    text:
        'Dein Mikrofon ist noch aus… du kannst es in den Einstellungen '
        'anschalten.',
    hint: 'Your microphone is still off… you can turn it on in Settings.',
    clip: 'audio/mic/off.m4a',
    end: 4780,
    chipsAt: 3340, // Einstellungen
    face: [
      FaceCue(0, mood: TutorMood.attentive),
      FaceCue(1440, gesture: TutorGesture.nod), // AUS
      FaceCue(1950, gesture: TutorGesture.blink), // the "…" pause
    ],
    mouth: VisemeTrack([
      (40, TutorViseme.open), // D, e, i
      (180, TutorViseme.ee), // i
      (210, TutorViseme.tongue), // n
      (260, TutorViseme.bmp), // M
      (390, TutorViseme.wide), // i, k
      (440, TutorViseme.open), // r
      (530, TutorViseme.round), // o
      (600, TutorViseme.fv), // f
      (700, TutorViseme.round), // o
      (880, TutorViseme.tongue), // n
      (1000, TutorViseme.wide), // i
      (1100, TutorViseme.tongue), // s, t, n
      (1300, TutorViseme.round), // o, ch
      (1440, TutorViseme.open), // a
      (1590, TutorViseme.round), // u
      (1700, TutorViseme.tongue), // s
      (1910, TutorViseme.closed), // pause
      (2290, TutorViseme.round), // u
      (2370, TutorViseme.open), // k, a
      (2560, TutorViseme.tongue), // nn, s, t
      (2740, TutorViseme.wide), // e
      (2840, TutorViseme.tongue), // s
      (2970, TutorViseme.wide), // i
      (3090, TutorViseme.tongue), // n, d
      (3340, TutorViseme.open), // E, i
      (3530, TutorViseme.tongue), // n
      (3600, TutorViseme.sh), // s
      (3670, TutorViseme.tongue), // t
      (3710, TutorViseme.wide), // e
      (3770, TutorViseme.tongue), // ll
      (3830, TutorViseme.round), // u, n, g
      (3970, TutorViseme.wide), // e
      (4010, TutorViseme.tongue), // n
      (4220, TutorViseme.open), // a
      (4300, TutorViseme.tongue), // n
      (4360, TutorViseme.sh), // sch
      (4450, TutorViseme.open), // a
      (4530, TutorViseme.tongue), // l, t, e, n
      (4780, TutorViseme.wide), // his smile
    ]),
  );

  /// Every line, in the order the page loads them: the likeliest first.
  static const all = [ask, say, heard, quiet, denied, off];
}
