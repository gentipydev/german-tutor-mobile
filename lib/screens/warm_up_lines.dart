import '../live/viseme_track.dart';
import '../tutors/tutor_lines.dart';
import '../widgets/tutor_character.dart';
import 'onboarding_lines.dart';

/// What Nico says around the warm-up before a call (`LiveTutorScreen`,
/// 2026-12-16): one line as it opens, every time, and one of two, in turn,
/// as the learner starts ("Los geht's", "Direkt starten"); the call connects
/// while that one plays, and its own sound waits for it
/// (`LiveTutorSession.audioAfter`). True whatever the warm-up shows. Each
/// line is an [OnboardingLine], timed and checked the same way (but not one
/// of [OnboardingLine.all]); its English ([OnboardingLine.hint]) isn't shown:
/// the warm-up's heading is the line's written form.
///
/// The clips are takes of his live voice (GPT-Live `gpt-live-1.1`, `cedar`),
/// recorded and built by german-tutor-backend/scripts/record_greetings.py
/// (lines `warmup_…`), picked against his other 76 clips on the same sounds
/// (pitch, timbre, pace), with a speech recogniser and the alignment's letter
/// scores. The mouths are phones.py's keys on each clip with the hand pass
/// as rules, as Emma's lines were made (~/tools/warmup_session/tools/timing/
/// warmup_lines.py writes this file); test/screens/warm_up_lines_test.dart
/// checks they still fit. A re-take needs its line made again.
///
/// His face: calm, as on the mic page. Each line starts encouraging and has
/// one gesture on its stressed word; the opening line a blink in the colon's
/// pause.
abstract final class WarmUpLines {
  /// "Bevor wir anfangen: ein paar Dinge für heute." (3.16 s)
  static const opening = OnboardingLine(
    text: 'Bevor wir anfangen: ein paar Dinge für heute.',
    hint: 'Before we start: a few things for today.',
    clip: 'audio/warmup/opening.m4a',
    end: 3070,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(1200, gesture: TutorGesture.blink), // the colon's pause
      FaceCue(2780, gesture: TutorGesture.browFlash), // HEUte
    ],
    mouth: VisemeTrack([
      (70, TutorViseme.wide), // e
      (110, TutorViseme.fv), // v
      (230, TutorViseme.round), // o
      (390, TutorViseme.fv), // w
      (430, TutorViseme.ee), // i
      (500, TutorViseme.open), // r, a
      (670, TutorViseme.tongue), // n
      (740, TutorViseme.fv), // f
      (840, TutorViseme.open), // a, ng
      (970, TutorViseme.wide), // e
      (1020, TutorViseme.tongue), // n
      (1190, TutorViseme.closed), // pause
      (1580, TutorViseme.open), // e
      (1720, TutorViseme.bmp), // p
      (1780, TutorViseme.open), // aa, r
      (2100, TutorViseme.wide), // i, ng, e
      (2420, TutorViseme.fv), // f
      (2550, TutorViseme.round), // ü
      (2690, TutorViseme.open), // r
      (2780, TutorViseme.round), // h, eu
      (2910, TutorViseme.tongue), // t
      (3000, TutorViseme.wide), // e
    ]),
  );

  /// "Bereit? Dann los!" (1.52 s)
  static const goA = OnboardingLine(
    text: 'Bereit? Dann los!',
    hint: 'Ready? Then off we go!',
    clip: 'audio/warmup/go_a.m4a',
    end: 1440,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(1170, gesture: TutorGesture.nod), // LOS
    ],
    mouth: VisemeTrack([
      (30, TutorViseme.bmp), // b
      (60, TutorViseme.wide), // e
      (150, TutorViseme.open), // r, e
      (310, TutorViseme.ee), // i
      (370, TutorViseme.tongue), // t
      (500, TutorViseme.closed), // pause
      (660, TutorViseme.rest), // his smile
      (970, TutorViseme.tongue), // d
      (1000, TutorViseme.open), // a
      (1060, TutorViseme.tongue), // nn, l
      (1190, TutorViseme.round), // o
      (1340, TutorViseme.tongue), // s
      (1440, TutorViseme.wide), // his smile
    ]),
  );

  /// "Gut, fangen wir an!" (1.45 s)
  static const goB = OnboardingLine(
    text: 'Gut, fangen wir an!',
    hint: "Good, let's begin!",
    clip: 'audio/warmup/go_b.m4a',
    end: 1370,
    face: [
      FaceCue(0, mood: TutorMood.encouraging),
      FaceCue(1090, gesture: TutorGesture.nod), // AN
    ],
    mouth: VisemeTrack([
      (60, TutorViseme.round), // g, u
      (290, TutorViseme.closed), // pause
      (650, TutorViseme.fv), // f
      (680, TutorViseme.open), // a, ng
      (820, TutorViseme.wide), // e
      (870, TutorViseme.tongue), // n
      (990, TutorViseme.ee), // i
      (1070, TutorViseme.open), // r, a
      (1250, TutorViseme.tongue), // n
      (1370, TutorViseme.wide), // his smile
    ]),
  );

  /// The lines as a tutor's script.
  static const script = WarmUpScript(opening: opening, go: [goA, goB]);
}
