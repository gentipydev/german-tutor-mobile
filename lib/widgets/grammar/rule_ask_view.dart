import 'dart:async';

import 'package:flutter/material.dart';

import '../../grammar/case_board.dart';
import '../../grammar/form_row.dart';
import '../../grammar/rule_ask.dart';
import '../../grammar/rule_practice.dart';
import '../../review/review_scheduler.dart' show Recall;
import '../exercise/form_strip.dart';
import '../spoken_language.dart';
import '../topics/single_step.dart';
import '../topics/step_cues.dart';
import 'cases/case_board.dart';
import 'deciding_word_view.dart';
import 'loose_word_view.dart';
import 'task_views.dart';
import 'word_parts_view.dart';

/// The page of one exercise, by the way it is asked (2026-12-23): **the one
/// place that decides which page that is**, for a round on a rule's card and
/// for the review alike. [RuleAsk] says the way; this only draws it.
///
/// Whatever the page, it answers with a [Recall]: a pick or a line to the word
/// that decides is known or not; a sentence written, said or put together can
/// also be nearly right.
class RuleAskView extends StatelessWidget {
  const RuleAskView({
    super.key,
    required this.ask,
    required this.help,
    required this.seed,
    required this.cues,
    required this.onRecall,
    this.rule,
    this.explains = true,
    this.tutor,
  });

  final RuleAsk ask;

  /// English under the German (A0–A1).
  final bool help;

  /// The order its words, tiles or pictures are in.
  final int seed;
  final StepCues cues;

  /// The grammar rule it tests; null: none (a unit's exercise in the review).
  final String? rule;

  /// The learner is told why a wrong answer is wrong (in the course).
  final bool explains;

  /// Whose voice comes first where both tutors recorded something.
  final String? tutor;

  /// The learner answered.
  final ValueChanged<Recall> onRecall;

  void _picked(bool right) => onRecall(right ? Recall.knew : Recall.notYet);

  /// On a rule about cases, the row of forms under a wrong answer opens the
  /// board of the cases, where the exercise's own form stands.
  StripDoor? _toBoard(BuildContext context, FormRow row) {
    final cell = switch (rule) {
      final rule? => CaseCell.of(row, rule: rule),
      null => null,
    };
    if (cell == null) return null;
    final label = german(CaseBoard.opens);
    return (
      open: () => unawaited(CaseBoard.open(context, at: cell, help: help)),
      label: help ? label + english(', ${CaseBoard.opensEn}') : label,
    );
  }

  @override
  Widget build(BuildContext context) =>
      FormStripDoor(doorOf: _toBoard, child: _page(context));

  Widget _page(BuildContext context) => switch (ask) {
    RuleAsk(way: AskWay.why, :final why?) => DecidingWordView(
      ask: why,
      help: help,
      cues: cues,
      onAnswer: _picked,
    ),
    RuleAsk(way: AskWay.rail, :final loose?) => LooseWordView(
      ask: loose,
      help: help,
      explains: explains,
      cues: cues,
      onAnswer: onRecall,
    ),
    RuleAsk(way: AskWay.parts, :final parts?) => WordPartsView(
      ask: parts,
      seed: seed,
      help: help,
      explains: explains,
      cues: cues,
      onAnswer: onRecall,
    ),
    RuleAsk(:final task?, stage: RuleStage.say) => SayTaskView(
      task: task,
      help: help,
      seed: seed,
      cues: cues,
      onRecall: onRecall,
    ),
    RuleAsk(:final task?) => WriteTaskView(
      task: task,
      // (One of the learner's own sentences names its rule; so does a card.)
      rule: rule!,
      help: help,
      seed: seed,
      cues: cues,
      onAnswer: onRecall,
    ),
    RuleAsk(:final step?) => SingleStepView(
      step: step,
      help: help,
      seed: seed,
      cues: cues,
      tutor: tutor,
      rule: rule,
      explains: explains,
      onAnswer: _picked,
    ),
    _ => throw StateError('nothing to ask: $ask'),
  };
}
