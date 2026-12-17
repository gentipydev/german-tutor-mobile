import 'package:flutter/foundation.dart';
import 'package:fsrs/fsrs.dart' as fsrs;

/// How well the learner knew a card: not yet, nearly, or knew it. An
/// exercise answered right at the first try is [knew]; a recall card says
/// so itself.
enum Recall {
  notYet(fsrs.Rating.again),
  nearly(fsrs.Rating.hard),
  knew(fsrs.Rating.good);

  const Recall(this.rating);

  final fsrs.Rating rating;
}

/// A card's schedule (FSRS: its stability, difficulty, when it is due next)
/// and how often it was reviewed ([reps], which also turns its exercise).
@immutable
class ReviewState {
  const ReviewState(this.card, {this.reps = 0});

  final fsrs.Card card;
  final int reps;

  DateTime get due => card.due;

  /// Kept small and plain (the backend keeps it as sent).
  Map<String, dynamic> toJson() => {
    'st': card.state.value,
    if (card.step != null) 'sp': card.step,
    if (card.stability != null) 's': _round(card.stability!),
    if (card.difficulty != null) 'd': _round(card.difficulty!),
    'due': card.due.toUtc().toIso8601String(),
    if (card.lastReview != null)
      'last': card.lastReview!.toUtc().toIso8601String(),
    'n': reps,
  };

  static double _round(double v) => (v * 10000).roundToDouble() / 10000;

  /// A kept state; null for one that can't be read (it starts again).
  static ReviewState? fromJson(Map<String, dynamic> json, {int id = 0}) {
    try {
      final due = DateTime.tryParse('${json['due']}');
      if (due == null) return null;
      return ReviewState(
        fsrs.Card(
          cardId: id,
          state: fsrs.State.fromValue((json['st'] as num).toInt()),
          step: (json['sp'] as num?)?.toInt(),
          stability: (json['s'] as num?)?.toDouble(),
          difficulty: (json['d'] as num?)?.toDouble(),
          due: due.toUtc(),
          lastReview: DateTime.tryParse('${json['last']}')?.toUtc(),
        ),
        reps: (json['n'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }
}

/// The review's scheduler: FSRS (the `fsrs` package), chosen over a box
/// system (DECISIONS.md, 2026-12-17): each card's next time follows how
/// well it was known, so an easy word comes back after weeks and a hard one
/// tomorrow, from the same answers a box system needs.
///
/// Days, not minutes: a beginner reviews once a day, so there are no
/// learning steps (a card not known comes back tomorrow, and once more at
/// the end of today's session, unscored). No fuzz: the same answers give
/// the same days (tests, and two phones agree). At most a year apart.
class ReviewScheduler {
  ReviewScheduler()
    : _fsrs = fsrs.Scheduler(
        learningSteps: const [],
        relearningSteps: const [],
        maximumInterval: 365,
        enableFuzzing: false,
      );

  final fsrs.Scheduler _fsrs;

  /// [key]'s state after being reviewed at [now] with [recall]; [was] is
  /// its state before (null: a new card).
  ReviewState review(
    String key,
    ReviewState? was,
    Recall recall,
    DateTime now,
  ) {
    final at = now.toUtc();
    final card =
        was?.card ?? fsrs.Card(cardId: key.hashCode & 0x7fffffff, due: at);
    final next = _fsrs.reviewCard(card, recall.rating, reviewDateTime: at).card;
    return ReviewState(next, reps: (was?.reps ?? 0) + 1);
  }

  /// Whether [state] is due on the day of [now] (by the end of that day in
  /// the phone's time).
  static bool isDue(ReviewState state, DateTime now) {
    final local = now.toLocal();
    final end = DateTime(local.year, local.month, local.day + 1);
    return state.due.isBefore(end.toUtc());
  }
}
