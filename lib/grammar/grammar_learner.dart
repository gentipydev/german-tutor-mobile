/// Something the learner said in a conversation, and its correct form.
typedef OwnExample = ({String said, String correct});

/// What the grammar cards know of the learner (kept with the course's
/// state, `CourseStateRepository`): an example of their own for a pattern,
/// and which cards they have practised ("geübt"; the phone's mark, never the
/// brain's status of the pattern).
abstract interface class GrammarLearner {
  /// The newest thing they said that this pattern is about; null: none.
  OwnExample? ownExample(String pattern);

  /// Whether they have been through the card's exercises.
  bool practised(String pattern);

  /// They just were.
  void practisedNow(String pattern);
}
