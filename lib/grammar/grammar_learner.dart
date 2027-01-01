import '../review/review_scheduler.dart' show Recall;
import 'practice.dart';
import 'rule_practice.dart';

/// Something the learner said in a conversation, and its correct form.
typedef OwnExample = ({String said, String correct});

/// What the grammar cards know of the learner (kept with the course's
/// state, `CourseStateRepository`): an example of their own for a pattern,
/// and what they have practised of each card (the phone's mark, never the
/// brain's status of the pattern).
abstract interface class GrammarLearner {
  /// The newest thing they said that this pattern is about; null: none.
  OwnExample? ownExample(String pattern);

  /// Whether they have been through a round of the card's exercises.
  bool practised(String pattern);

  /// What they have done of the card's exercises.
  PracticeMarks marksOf(String pattern);

  /// They answered the exercise [mark] ([PracticeItem.mark]): kept on the
  /// phone at once, so a round that is left early isn't lost. It counts for
  /// the rule ([practiceOf]) too.
  void answered(String pattern, String mark, {required bool right});

  /// What they have practised of the rule, wherever they met it.
  RulePractice practiceOf(String pattern);

  /// When they last answered something of the rule, right or wrong, wherever
  /// it was; null: never.
  DateTime? lastPractised(String pattern);

  /// They answered an exercise that tests the rule outside its card: in a
  /// unit, in the review.
  void practisedRule(String pattern, {required bool right});

  /// They finished a round. [how] it went puts the rule into the review, to be
  /// recalled days later (with the course); null: it stays out of it.
  void practisedNow(String pattern, {Recall? how});

  /// The review asked the rule itself, with the exercise [mark]: it counts for
  /// the rule and its card, and says when the rule is due again.
  void recalled(String pattern, String mark, Recall recall);
}
