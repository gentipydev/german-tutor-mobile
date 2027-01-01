/// The widget each registered piece type is drawn with (2026-12-18): the
/// other half of the registry (`pieces.dart`), kept apart so that the
/// models never depend on widgets. One builder per type version, under the
/// name `X-Pieces` writes (`gap@1`): a step of a topic in [PieceViews.all],
/// a part of a grammar card in [PieceViews.parts];
/// `test/pieces/registry_test.dart` holds the lists to the same names.
///
/// Today's widgets are version 1 of the fifteen types, unchanged.
library;

import 'package:flutter/widgets.dart';

import '../grammar/grammar.dart';
import '../grammar/grammar_learner.dart';
import '../grammar/scene.dart';
import '../topics/topic_models.dart';
import '../widgets/grammar/change_view.dart';
import '../widgets/grammar/endings_view.dart';
import '../widgets/grammar/grammar_card_view.dart';
import '../widgets/grammar/grammar_example_view.dart';
import '../widgets/grammar/place_view.dart';
import '../widgets/grammar/sort_view.dart';
import '../widgets/grammar/stage/rule_scene_view.dart';
import '../widgets/topics/argue_view.dart';
import '../widgets/topics/choice_view.dart';
import '../widgets/topics/dialogue_view.dart';
import '../widgets/topics/exercise_view.dart';
import '../widgets/topics/hear_views.dart';
import '../widgets/topics/listen_view.dart';
import '../widgets/topics/match_view.dart';
import '../widgets/topics/reading_view.dart';
import '../widgets/topics/step_cues.dart';
import '../widgets/topics/word_cards.dart';
import 'pieces.dart';

/// What a step's page is built with: the step, and what its topic and the
/// learner bring.
@immutable
class PieceScene {
  const PieceScene({
    required this.step,
    required this.help,
    required this.seed,
    required this.cues,
    required this.topic,
    required this.onAnswer,
    required this.onDone,
    this.tutor,
    this.mission,
    this.grammar,
    this.level,
    this.rule,
    this.explains = true,
  });

  final TopicStep step;

  /// English help lines (A0 and A1).
  final bool help;

  /// What the page shuffles its options with.
  final int seed;
  final StepCues cues;

  /// The topic's id (recordings are named after it).
  final String topic;

  /// Question [question] of the step was answered, [right] or not.
  final void Function(int question, bool right) onAnswer;

  /// A step without questions was heard or read to its end.
  final VoidCallback onDone;

  /// Whose voice its recordings are in.
  final String? tutor;

  /// The unit's mission (Hören names the partner by it).
  final TopicMission? mission;

  /// Where a grammar card keeps what was practised.
  final GrammarLearner? grammar;

  /// The level a grammar card practises at (the topic's); null: by [help].
  final TopicLevel? level;

  /// The grammar rule the step tests.
  final String? rule;

  /// The learner is told why a wrong answer is wrong (in the course).
  final bool explains;
}

typedef PieceBuilder = Widget Function(PieceScene scene);

/// What a part of a grammar card (its example) is built with.
@immutable
class PartScene {
  const PartScene({
    required this.help,
    this.play = true,
    this.delay = Duration.zero,
    this.rule,
    this.filled = false,
    this.showcase,
    this.at = 0,
  });

  /// The state a scene opens at.
  final int at;

  /// English help lines (A0 and A1).
  final bool help;

  /// Whether its motion runs (the card has begun).
  final bool play;

  /// How long after [play] it starts (an example waits for the one before).
  final Duration delay;

  /// The card's key; null: a part shown by itself.
  final String? rule;

  /// The learner has practised the card: its scene has been played with.
  final bool filled;

  /// How the card knows what its scene has shown.
  final ShowcaseController? showcase;
}

typedef PartBuilder = Widget Function(Object part, PartScene scene);

abstract final class PieceViews {
  /// The builder of every type version the app draws, by its name.
  static final Map<String, PieceBuilder> all = Map.unmodifiable({
    'words@1': (s) => WordsStepView(
      step: s.step as WordsStep,
      help: s.help,
      cues: s.cues,
      topic: s.topic,
      tutor: s.tutor,
    ),
    'listen@1': (s) => ListenStepView(
      step: s.step as ListenStep,
      help: s.help,
      cues: s.cues,
      tutor: s.tutor,
      mission: s.mission,
      onHeard: s.onDone,
    ),
    // (Its card not on the phone: never shown, `Pieces.shows`; built
    // anyway, it is the plain exercise page, as before the registry.)
    'grammar@1': (s) => switch (s.step) {
      GrammarStep(:final card?) => GrammarCardView(
        card: card,
        help: s.help,
        level: s.level,
        // (A unit's Grammatik: only the course has one.)
        course: true,
        cues: s.cues,
        seed: s.seed,
        learner: s.grammar,
        onDone: s.onDone,
      ),
      _ => _exercise(s),
    },
    'hear_pick@1': (s) => HearStepView(
      step: s.step as HearPickStep,
      help: s.help,
      seed: s.seed,
      cues: s.cues,
      tutor: s.tutor,
      onAnswer: (right) => s.onAnswer(0, right),
    ),
    'hear_word@1': (s) => HearStepView(
      step: s.step as HearWordStep,
      help: s.help,
      seed: s.seed,
      cues: s.cues,
      tutor: s.tutor,
      onAnswer: (right) => s.onAnswer(0, right),
    ),
    'hear_build@1': _exercise,
    'expressions@1': (s) => WordsStepView.expressions(
      step: s.step as ExpressionsStep,
      cues: s.cues,
    ),
    'dialogue@1': (s) => DialogueStepView(
      step: s.step as DialogueStep,
      help: s.help,
      seed: s.seed,
      cues: s.cues,
      onAnswer: s.onAnswer,
    ),
    'match@1': (s) => MatchStepView(
      step: s.step as MatchStep,
      help: s.help,
      seed: s.seed,
      cues: s.cues,
      onAnswer: s.onAnswer,
    ),
    'reading@1': (s) => ReadingStepView(
      step: s.step as ReadingStep,
      seed: s.seed,
      cues: s.cues,
      onAnswer: s.onAnswer,
    ),
    'choice@1': _choice,
    'argue@1': (s) => ArgueStepView(
      step: s.step as ArgueStep,
      seed: s.seed,
      cues: s.cues,
      onAnswer: s.onAnswer,
    ),
    'gap@1': _exercise,
    'build@1': _exercise,
    'article@1': _exercise,
    'grammar.sort@1': (s) => SortStepView(
      step: s.step as SortStep,
      help: s.help,
      seed: s.seed,
      cues: s.cues,
      onAnswer: (right) => s.onAnswer(0, right),
    ),
    'grammar.endings@1': (s) => EndingsStepView(
      step: s.step as EndingsStep,
      help: s.help,
      cues: s.cues,
      onAnswer: (right) => s.onAnswer(0, right),
    ),
    'grammar.change@1': (s) => ChangeStepView(
      step: s.step as ChangeStep,
      help: s.help,
      cues: s.cues,
      rule: s.rule,
      onAnswer: (right) => s.onAnswer(0, right),
    ),
    'grammar.place@1': (s) => PlaceStepView(
      step: s.step as PlaceStep,
      help: s.help,
      seed: s.seed,
      cues: s.cues,
      rule: s.rule,
      explains: s.explains,
      onAnswer: (right) => s.onAnswer(0, right),
    ),
  });

  /// The page of [scene]'s step: its type's builder.
  static Widget build(PieceScene scene) =>
      all[Pieces.ofStep(scene.step).name]!(scene);

  /// The builders of the types that are parts of a grammar card, not steps
  /// of a topic.
  static final Map<String, PartBuilder> parts = Map.unmodifiable({
    'grammar.example@1': (part, s) => GrammarExampleView(
      example: part as GrammarExample,
      help: s.help,
      play: s.play,
      delay: s.delay,
    ),
    'grammar.scene@1': (part, s) => RuleSceneView(
      scene: part as RuleScene,
      rule: s.rule,
      help: s.help,
      play: s.play,
      delay: s.delay,
      filled: s.filled,
      at: s.at,
      controller: s.showcase,
    ),
  });

  /// The widget of a [part] of type [type] at version [v].
  static Widget part(String type, Object part, PartScene scene, {int v = 1}) =>
      parts['$type@$v']!(part, scene);

  /// One exercise with one answer on a page of its own: how the types that
  /// can be asked outside a training are drawn there (a grammar card, the
  /// review, the level check). `SingleStepView` shows these.
  static final Map<String, PieceBuilder> single = Map.unmodifiable({
    'choice@1': _choice,
    'hear_pick@1': all['hear_pick@1']!,
    'hear_word@1': all['hear_word@1']!,
    'gap@1': _exercise,
    'build@1': _exercise,
    'article@1': _exercise,
    'hear_build@1': _exercise,
    for (final name in const [
      'grammar.sort@1',
      'grammar.endings@1',
      'grammar.change@1',
      'grammar.place@1',
    ])
      name: all[name]!,
  });

  /// The right sentence of three.
  static Widget _choice(PieceScene s) => ChoiceStepView(
    step: s.step as ChoiceStep,
    help: s.help,
    seed: s.seed,
    cues: s.cues,
    rule: s.rule,
    explains: s.explains,
    onAnswer: (right) => s.onAnswer(0, right),
  );

  /// One sentence, one answer: a gap, a sentence to build (heard or not),
  /// an article.
  static Widget _exercise(PieceScene s) => ExerciseStepView(
    step: s.step,
    help: s.help,
    seed: s.seed,
    cues: s.cues,
    tutor: s.tutor,
    rule: s.rule,
    explains: s.explains,
    onAnswer: (right) => s.onAnswer(0, right),
  );
}
