import 'cheat_sheet_items.dart';

export 'cheat_sheet_items.dart';

/// Where the Spickzettel's items come from: what a learner has within reach
/// during a call, and how. The tutor page and the sheet know only this and
/// the item kinds ([CheatSheetItem]), so a source that knows more can stand
/// in front of today's [LevelCheatSheet] with no change to them: a unit's
/// three phrases first in its Sprechzeit, a few words that are due and the
/// pattern being practised in a free conversation
/// ([CheatSheetPlan.withFirst]).
abstract interface class CheatSheetSource {
  /// What the sheet holds for [learner] in the call that is starting;
  /// [topic] is the topic it is about (a Sprechzeit, "Diskutier es live"),
  /// null for a free conversation.
  Future<CheatSheetPlan> sheetFor(CheatSheetLearner learner, {String? topic});

  /// Whether the Spickzettel is on for [learner] unless they chose.
  bool onByDefault(CheatSheetLearner learner);
}
