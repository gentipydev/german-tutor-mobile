import '../../live/viseme_estimator.dart';
import '../tutor.dart';
import '../tutor_figure.dart';
import '../tutor_lines.dart';
import 'emma_greetings.dart';
import 'emma_mic.dart';
import 'emma_minutes.dart';
import 'emma_onboarding.dart';
import 'emma_outline.dart';
import 'emma_placement.dart';
import 'emma_words.dart';

/// Emma, the second tutor: her own face, voice (`marin`) and recordings.
/// She says the same lines as Nico, each timed to her own take.
final emma = Tutor(
  id: 'emma',
  name: 'Emma',
  gender: TutorGender.female,
  teaches: 'Herzlich und klar, mit\u00A0vielen\u00A0Beispielen.',
  teachesEn: 'Warm and clear, with lots of examples.',
  // Her curls reach 42 units past the right edge at most (2026-12-26: every
  // gesture on every mood, her head turned and her hair swinging that way), 16
  // past the left one, and nowhere near the top.
  figure: const TutorFigure('assets/rive/emma.riv', beside: 48),
  outline: emmaOutline,
  // Read off her recordings against their timed mouths (5,207 vowel frames):
  // with Nico's bands one in eight of her e's and i's came out round.
  voice: const TutorVoice(
    'marin',
    vowels: VowelBands(open: 0.36, round: 0.1125),
  ),
  clips: 'audio/emma',
  lines: TutorLines(
    greetings: emmaGreetings,
    invitation: emmaInvitation,
    welcome: emmaWelcome,
    onboarding: emmaOnboarding,
    mic: emmaMic,
    placement: emmaPlacement,
    minutes: emmaMinutes,
    words: {...emmaWordStarts, ...emmaMinutesWordStarts},
  ),
);
