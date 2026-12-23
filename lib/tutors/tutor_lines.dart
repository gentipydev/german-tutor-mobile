import 'package:flutter/foundation.dart';

import '../course/allowance.dart';
import '../learner/learner_profile.dart';
import '../live/viseme_track.dart';
import '../placement/placement_items.dart';
import '../screens/greetings.dart';
import '../screens/onboarding_lines.dart';

/// Everything a tutor says from a recording: the words, the clips, and their
/// mouth and face for each, timed to that very take. One set per tutor
/// (`Tutor.lines`); the pages ask the tutor they show for theirs, and say
/// and time everything off it.
///
/// Each part has the same lines for every tutor, so a page never asks
/// whether someone has one.
@immutable
class TutorLines {
  const TutorLines({
    required this.greetings,
    required this.invitation,
    required this.welcome,
    required this.onboarding,
    required this.mic,
    required this.placement,
    required this.minutes,
    required this.words,
  });

  final Greetings greetings;
  final InvitationLine invitation;
  final WelcomeLine welcome;
  final OnboardingScript onboarding;
  final MicScript mic;
  final PlacementScript placement;

  /// What the tutor says of the day's minutes on the tutor page.
  final MinutesScript minutes;

  /// When each word of a line is heard, in ms into its clip, by the clip's
  /// path: one per word as shown (`SpokenText.words`), for the captions that
  /// light up as it's said. A line that isn't in it is shown whole.
  final Map<String, List<int>> words;
}

/// A tutor's greetings, by the time of day.
@immutable
class Greetings {
  const Greetings({
    required this.morning,
    required this.day,
    required this.evening,
    required this.night,
  });

  final Greeting morning, day, evening, night;

  Greeting at(DateTime now) => switch (DayPart.of(now)) {
    DayPart.morning => morning,
    DayPart.day => day,
    DayPart.evening => evening,
    DayPart.night => night,
  };

  List<Greeting> get all => [morning, day, evening, night];
}

/// The invitation to sign in, after a greeting: on its own here (once a
/// tutor has greeted in the carousel), or spliced onto the greeting
/// ([Greeting.inviteAt]). Times are ms into the take.
@immutable
class InvitationLine {
  const InvitationLine({
    required this.text,
    required this.clip,
    required this.mouth,
    required this.google,
    required this.facebook,
    required this.lookBack,
    required this.end,
  });

  final String text;

  /// The take by itself, a path under `assets/`.
  final String clip;
  final VisemeTrack mouth;

  /// "Google" starts, then "Facebook": the buttons come in on them.
  final int google, facebook;

  /// "an," has ended: the eyes come back from the buttons to the learner.
  final int lookBack;

  /// It's said.
  final int end;
}

/// "Herzlich willkommen!", once a learner has signed in, or has gone over to
/// this tutor.
@immutable
class WelcomeLine {
  const WelcomeLine({
    required this.text,
    required this.clip,
    required this.mouth,
    required this.end,
  });

  final String text, clip;
  final VisemeTrack mouth;
  final int end;
}

/// What a tutor says in onboarding (`OnboardingScreen`).
@immutable
class OnboardingScript {
  const OnboardingScript({
    required this.bridge,
    required this.level,
    required this.goals,
    required this.style,
    required this.levelReplies,
    required this.goalsReplies,
    required this.closing,
    required this.levelClosings,
    this.native = OnboardingLine.native,
    this.exam = OnboardingLine.exam,
    this.examDate = OnboardingLine.examDate,
  });

  /// The questions.
  final OnboardingLine bridge, level, goals, style;

  /// The questions that may have no recording ([OnboardingLine.voiced]).
  final OnboardingLine native, exam, examDate;

  /// What they say to each level, and to the goals at each level.
  final Map<CefrLevel, OnboardingLine> levelReplies, goalsReplies;

  /// The last line, in answer to the styles, or to just the level.
  final OnboardingLine closing;
  final Map<CefrLevel, OnboardingLine> levelClosings;

  List<OnboardingLine> get questions => [bridge, level, goals, style];
  List<OnboardingLine> get closings => [closing, ...levelClosings.values];

  /// What they say in answer.
  List<OnboardingLine> get statements => [
    ...levelReplies.values,
    ...{...goalsReplies.values},
    ...closings,
  ];

  /// Every line with a recording, in the order they may be needed: the order
  /// they're loaded in.
  List<OnboardingLine> get all => [
    bridge,
    level,
    ...levelReplies.values,
    ...levelClosings.values,
    if (native.voiced) native,
    goals,
    ...{...goalsReplies.values},
    if (exam.voiced) exam,
    if (examDate.voiced) examDate,
    style,
    closing,
  ];
}

/// What a tutor says on the mic page (`MicScreen`).
@immutable
class MicScript {
  const MicScript({
    required this.ask,
    required this.say,
    required this.heard,
    required this.quiet,
    required this.denied,
    required this.off,
  });

  final OnboardingLine ask, say, heard, quiet, denied, off;

  /// Every line, the likeliest first: the order they're loaded in.
  List<OnboardingLine> get all => [ask, say, heard, quiet, denied, off];
}

/// What a tutor says of the learner's minutes on the tutor page (2026-12-18,
/// "deine 10 Minuten"): the gift, once, in words.
@immutable
class MinutesScript {
  const MinutesScript({required this.gift, required this.period});

  final OnboardingLine gift;

  /// How often the minutes come back in [gift]'s words: the page plays it
  /// only when that is so for the learner. Both recordings say "jede Woche"
  /// (2026-12-22); a backend from before the week, which counts a day's
  /// minutes, leaves the line out.
  final MinutesPeriod period;

  List<OnboardingLine> get all => [gift];
}

/// What a tutor says in the placement check (`PlacementScreen`).
@immutable
class PlacementScript {
  const PlacementScript({
    required this.offer,
    required this.intro,
    required this.decline,
    required this.results,
    required this.same,
    required this.higher,
    required this.lower,
    required this.prompts,
    required this.gapPrompts,
    required this.buildPrompts,
    required this.right,
    required this.wrong,
    required this.unsure,
    required this.harder,
    required this.last,
    required this.done,
  });

  /// The offer, and the answers to it.
  final OnboardingLine offer, intro, decline;

  /// The estimate by level, and how it compares with the level the learner
  /// gave.
  final Map<CefrLevel, OnboardingLine> results;
  final OnboardingLine same, higher, lower;

  /// The picture and talk cards' own questions by item id, and the ones the
  /// gap and build cards take in turn.
  final Map<String, OnboardingLine> prompts;
  final List<OnboardingLine> gapPrompts, buildPrompts;

  /// The reactions, taken in turn.
  final List<OnboardingLine> right, wrong, unsure;

  /// The game's moments: it gets trickier, the last card, all done.
  final OnboardingLine harder, last, done;

  /// The question of [item]; for a gap or build card, the [nth] (0-based)
  /// of its kind so far picks the shared prompt.
  OnboardingLine promptFor(PlacementItem item, {int nth = 0}) =>
      switch (item.kind) {
        PlacementKind.gap => gapPrompts[nth % gapPrompts.length],
        PlacementKind.build => buildPrompts[nth % buildPrompts.length],
        _ => prompts[item.id]!,
      };

  /// How the [estimate] compares with the level the learner gave.
  OnboardingLine comparing(CefrLevel estimate, CefrLevel self) =>
      switch (estimate.index - self.index) {
        0 => same,
        > 0 => higher,
        _ => lower,
      };

  /// Every line, in the order they're first wanted.
  List<OnboardingLine> get all => [
    offer,
    intro,
    decline,
    ...results.values,
    same,
    higher,
    lower,
    ...prompts.values,
    ...gapPrompts,
    ...buildPrompts,
    ...right,
    ...wrong,
    ...unsure,
    harder,
    last,
    done,
  ];
}
