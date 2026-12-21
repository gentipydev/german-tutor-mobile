import 'package:flutter/foundation.dart';
import 'package:fsrs/fsrs.dart' as fsrs;

import '../review/review_scheduler.dart';
import 'rule_practice.dart';

/// All that is kept of a rule in its card `rule:<pattern>` (2026-12-21): what
/// was practised of it ([practice]), and once a round of its grammar card was
/// done, when it is due again in the review ([schedule], the same FSRS as
/// every card's). One small card for each rule, whatever is done with it.
@immutable
class RuleMemory {
  const RuleMemory({this.practice = RulePractice.none, this.schedule});

  factory RuleMemory.fromState(Map<String, dynamic>? state) => RuleMemory(
    practice: RulePractice.fromState(state),
    schedule: state == null ? null : ReviewState.fromJson(state),
  );

  final RulePractice practice;

  /// Null: no round of its card yet, so nothing to recall.
  final ReviewState? schedule;

  static final _scheduler = ReviewScheduler();

  /// One more answer that tested the rule, wherever it was given; [today] is
  /// the learner's calendar day of [at]. A wrong one brings the rule back by
  /// tomorrow, however far off it was.
  RuleMemory answered({
    required bool right,
    required DateTime at,
    required String today,
  }) => RuleMemory(
    practice: practice.answered(right: right, today: today),
    schedule: right ? schedule : _byTomorrow(at),
  );

  /// The rule was recalled at [at] ([today], the learner's calendar): in the
  /// review, or in a whole round. It says when the rule is due again, and how it
  /// is asked then ([RulePractice.stage]).
  RuleMemory recalled(
    Recall recall, {
    required DateTime at,
    required String today,
  }) => RuleMemory(
    practice: practice.recalled(recall, today: today),
    schedule: _scheduler.review('rule', schedule, recall, at),
  );

  ReviewState? _byTomorrow(DateTime at) {
    final was = schedule;
    if (was == null) return null;
    final day = at.toLocal();
    final tomorrow = DateTime(day.year, day.month, day.day + 1).toUtc();
    if (!was.due.isAfter(tomorrow)) return was;
    return ReviewState(
      fsrs.Card(
        cardId: was.card.cardId,
        state: was.card.state,
        step: was.card.step,
        stability: was.card.stability,
        difficulty: was.card.difficulty,
        due: tomorrow,
        lastReview: was.card.lastReview,
      ),
      reps: was.reps,
    );
  }

  /// As the card keeps it, beside whatever else [was] in it.
  Map<String, dynamic> into(Map<String, dynamic>? was) => {
    ...practice.into(was),
    ...?schedule?.toJson(),
  };
}
