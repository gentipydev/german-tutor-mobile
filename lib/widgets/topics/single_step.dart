import 'package:flutter/material.dart';

import '../../topics/topic_models.dart';
import 'choice_view.dart';
import 'exercise_view.dart';
import 'hear_views.dart';
import 'step_cues.dart';

/// One exercise with one answer, on a page of its own: the training's own
/// view of it (a gap, a build, der/die/das, Was passt?, the heard ones), for
/// the pages that ask exercises outside a training (a grammar card, the
/// review, the level check).
class SingleStepView extends StatelessWidget {
  const SingleStepView({
    super.key,
    required this.step,
    required this.help,
    required this.seed,
    required this.cues,
    required this.onAnswer,
    this.tutor,
  });

  final TopicStep step;
  final bool help;
  final int seed;
  final StepCues cues;
  final String? tutor;

  /// Right at the first try or not.
  final ValueChanged<bool> onAnswer;

  /// Whether this shows [step].
  static bool shows(TopicStep step) => switch (step) {
    GapStep() ||
    BuildStep() ||
    ArticleStep() ||
    HearBuildStep() ||
    HearPickStep() ||
    HearWordStep() ||
    ChoiceStep() => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context) => switch (step) {
    final ChoiceStep step => ChoiceStepView(
      step: step,
      seed: seed,
      cues: cues,
      help: help,
      promptAsHeading: true,
      onAnswer: onAnswer,
    ),
    HearPickStep() || HearWordStep() => HearStepView(
      step: step,
      help: help,
      seed: seed,
      cues: cues,
      tutor: tutor,
      onAnswer: onAnswer,
    ),
    _ => ExerciseStepView(
      step: step,
      help: help,
      seed: seed,
      cues: cues,
      tutor: tutor,
      onAnswer: onAnswer,
    ),
  };
}
