import '../../screens/greetings.dart';
import '../../screens/mic_lines.dart';
import '../../screens/minutes_lines.dart';
import '../../screens/onboarding_lines.dart';
import '../../screens/placement_lines.dart';
import '../../screens/spoken_words.dart';
import '../../widgets/placement/nico_outline.dart';
import '../tutor.dart';
import '../tutor_figure.dart';
import '../tutor_lines.dart';

/// Nico, the first tutor. What he says lives where it always has (greetings.dart,
/// onboarding_lines.dart, mic_lines.dart, placement_lines.dart); this only
/// names it as a [Tutor]'s.
final nico = Tutor(
  id: 'nico',
  name: 'Nico',
  gender: TutorGender.male,
  teaches: 'Ruhig und geduldig, Schritt für\u00A0Schritt.',
  teachesEn: 'Calm and patient, step by step.',
  figure: TutorFigure.nico,
  outline: NicoOutline.outline,
  voice: const TutorVoice('cedar'),
  clips: 'audio',
  lines: TutorLines(
    greetings: Greetings(
      morning: Greeting.gutenMorgen,
      day: Greeting.hallo,
      evening: Greeting.gutenAbend,
      night: Greeting.nochWach,
    ),
    invitation: const InvitationLine(
      text: Invitation.text,
      clip: 'audio/greetings/alone/invite.m4a',
      mouth: Invitation.mouth,
      google: Invitation.google,
      facebook: Invitation.facebook,
      lookBack: Invitation.lookBack,
      end: Invitation.end,
    ),
    welcome: const WelcomeLine(
      text: Welcome.text,
      clip: Welcome.clip,
      mouth: Welcome.mouth,
      end: Welcome.end,
    ),
    onboarding: const OnboardingScript(
      bridge: OnboardingLine.bridge,
      level: OnboardingLine.level,
      goals: OnboardingLine.goals,
      style: OnboardingLine.style,
      levelReplies: OnboardingLine.levelReplies,
      goalsReplies: OnboardingLine.goalsReplies,
      closing: OnboardingLine.closing,
      levelClosings: OnboardingLine.levelClosings,
    ),
    mic: const MicScript(
      ask: MicLines.ask,
      say: MicLines.say,
      heard: MicLines.heard,
      quiet: MicLines.quiet,
      denied: MicLines.denied,
      off: MicLines.off,
    ),
    placement: const PlacementScript(
      offer: PlacementLines.offer,
      intro: PlacementLines.intro,
      decline: PlacementLines.decline,
      results: PlacementLines.results,
      same: PlacementLines.same,
      higher: PlacementLines.higher,
      lower: PlacementLines.lower,
      prompts: PlacementLines.prompts,
      gapPrompts: PlacementLines.gapPrompts,
      buildPrompts: PlacementLines.buildPrompts,
      right: PlacementLines.right,
      wrong: PlacementLines.wrong,
      unsure: PlacementLines.unsure,
      harder: PlacementLines.mKniffliger,
      last: PlacementLines.mLetzte,
      done: PlacementLines.mFertig,
    ),
    minutes: MinutesLines.script,
    words: {...spokenWordStarts, ..._greetingWords, ...minutesWordStarts},
  ),
);

/// The carousel's greetings, word by word ("Hallo! Ich bin Nico."): the
/// forced alignment of each clip, as in spoken_words.dart.
const _greetingWords = <String, List<int>>{
  'audio/greetings/alone/guten_morgen.m4a': [40, 262, 1070, 1231, 1373],
  'audio/greetings/alone/hallo.m4a': [41, 672, 834, 997],
  'audio/greetings/alone/guten_abend.m4a': [40, 384, 1273, 1474, 1656],
  'audio/greetings/alone/noch_wach.m4a': [61, 405, 588, 1175, 1276, 1398],
};
