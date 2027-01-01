import 'package:flutter/material.dart';

import '../../pieces/piece_views.dart';
import '../../pieces/pieces.dart';
import '../../topics/topic_models.dart';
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
    this.rule,
    this.explains = true,
  });

  final TopicStep step;
  final bool help;
  final int seed;
  final StepCues cues;
  final String? tutor;

  /// Right at the first try or not.
  final ValueChanged<bool> onAnswer;

  /// The grammar rule it tests.
  final String? rule;

  /// The learner is told why a wrong answer is wrong (in the course).
  final bool explains;

  /// Whether this shows [step]: its type has a page of its own in the
  /// piece registry ([PieceViews.single]).
  static bool shows(TopicStep step) =>
      PieceViews.single.containsKey(Pieces.ofStep(step).name);

  @override
  Widget build(BuildContext context) =>
      PieceViews.single[Pieces.ofStep(step).name]!(
        PieceScene(
          step: step,
          help: help,
          seed: seed,
          cues: cues,
          topic: '',
          tutor: tutor,
          rule: rule,
          explains: explains,
          onAnswer: (_, right) => onAnswer(right),
          onDone: () {},
        ),
      );
}
