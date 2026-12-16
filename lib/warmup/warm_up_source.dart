import 'warm_up_items.dart';

export 'warm_up_items.dart';

/// Where a warm-up's items come from (2026-12-16): what to show a learner
/// before a call, and how. The warm-up's pages know only this and the item
/// kinds ([WarmUpItem]), so a source built from the notebook (words being
/// learned, patterns being practised), the last conversation and the chosen
/// topic can replace today's [LevelWarmUp] with no change to them.
abstract interface class WarmUpSource {
  /// The items for [learner], their shape and whether the warm-up is on by
  /// default for them.
  Future<WarmUpPlan> itemsFor(WarmUpLearner learner);

  /// Whether the warm-up is on for [learner] unless they chose.
  bool onByDefault(WarmUpLearner learner);
}

/// Where the items a learner was shown go with the call: one line for the
/// tutor's instructions ([WarmUpPlan.tutorLine]). Today nowhere
/// ([NoWarmUpCarry]); later the backend.
abstract interface class WarmUpCarry {
  /// The call is starting after [plan] was shown; [seen] are the ids of the
  /// tiles the learner turned or answered.
  void withCall(WarmUpPlan plan, {Set<String> seen});
}

/// Sends nothing (2026-12-16: the backend doesn't take it yet).
class NoWarmUpCarry implements WarmUpCarry {
  const NoWarmUpCarry();

  @override
  void withCall(WarmUpPlan plan, {Set<String> seen = const {}}) {}
}
