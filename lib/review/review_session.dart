import 'package:flutter/foundation.dart';

import '../course/personal_order.dart';
import '../data/course_state_repository.dart';
import 'review_cards.dart';
import 'review_scheduler.dart';

/// One card of a session, asked one way. [again]: it was not known a
/// moment ago and comes once more at the end, for practice: nothing is
/// scheduled from it.
@immutable
class ReviewTurn {
  const ReviewTurn(
    this.item,
    this.kind, {
    this.fresh = false,
    this.again = false,
  });

  final ReviewItem item;
  final ReviewKind kind;

  /// Never reviewed before.
  final bool fresh;
  final bool again;
}

/// What there is to review today: the cards due, then a few new ones.
@immutable
class ReviewPlan {
  const ReviewPlan(this.turns, {required this.due, required this.fresh});

  static const empty = ReviewPlan([], due: 0, fresh: 0);

  final List<ReviewTurn> turns;

  /// How many of [turns] were due, and how many are new.
  final int due, fresh;

  bool get isEmpty => turns.isEmpty;

  /// About how long it takes (ten seconds a card), at least a minute.
  int get minutes => (turns.length / 6).ceil().clamp(1, 10);

  /// Today's session from [items] (course order) and the learner's [cards]:
  /// - the cards due by the end of today, and those that slipped since they
  ///   were last reviewed ([ReviewItem.slipped]), the longest due first, the
  ///   learner's own order ([PersonalOrder.reviewRank]) before that;
  /// - then new ones in course order, at most [PersonalOrder.newPerSession]
  ///   a day: those already met today ([metToday]) count.
  /// At most [PersonalOrder.sessionSize] cards in all.
  factory ReviewPlan.of({
    required List<ReviewItem> items,
    required Map<String, KeptCard> cards,
    required PersonalOrder order,
    required DateTime now,
  }) {
    final due = <(ReviewItem, ReviewState, DateTime)>[];
    final fresh = <ReviewItem>[];
    var metToday = 0;
    for (final item in items) {
      final kept = cards[item.key];
      final state = kept == null ? null : ReviewState.fromJson(kept.state);
      if (state == null) {
        fresh.add(item);
        continue;
      }
      // (A rule was met on its grammar card, not here.)
      if (item is! RuleCard &&
          state.reps == 1 &&
          _sameDay(state.card.lastReview, now)) {
        metToday++;
      }
      if (_slippedSince(item, state) case final slipped?) {
        due.add((
          item,
          state,
          slipped.isBefore(state.due) ? slipped : state.due,
        ));
      } else if (ReviewScheduler.isDue(state, now)) {
        due.add((item, state, state.due));
      }
    }
    final place = {for (final (i, item) in items.indexed) item.key: i};
    due.sort((a, b) {
      final byRank = order.reviewRank(a.$1).compareTo(order.reviewRank(b.$1));
      if (byRank != 0) return byRank;
      final byDue = a.$3.compareTo(b.$3);
      if (byDue != 0) return byDue;
      return place[a.$1.key]!.compareTo(place[b.$1.key]!);
    });
    final size = order.sessionSize;
    final old = [
      for (final (item, state, _) in due.take(size))
        ReviewTurn(item, item.kindAt(state.reps)),
    ];
    final room = [
      size - old.length,
      order.newPerSession - metToday,
    ].reduce((a, b) => a < b ? a : b);
    final young = [
      if (room > 0)
        for (final item in fresh.take(room))
          ReviewTurn(item, item.kindAt(0), fresh: true),
    ];
    return ReviewPlan(
      List.unmodifiable([...old, ...young]),
      due: old.length,
      fresh: young.length,
    );
  }

  /// When [item] went wrong elsewhere after its last review; null: it didn't.
  static DateTime? _slippedSince(ReviewItem item, ReviewState state) {
    final slipped = item.slipped?.toUtc();
    final last = state.card.lastReview;
    return slipped != null && last != null && slipped.isAfter(last)
        ? slipped
        : null;
  }

  static bool _sameDay(DateTime? a, DateTime b) {
    if (a == null) return false;
    final x = a.toLocal(), y = b.toLocal();
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }
}

/// One go through a [ReviewPlan]: which card is asked now, and the new
/// schedules of the cards answered ([changed], to be kept as they come, so
/// leaving half way loses nothing). A card not known comes once more at the
/// end, unscored.
class ReviewRun {
  ReviewRun(ReviewPlan plan, {required this._cards, ReviewScheduler? scheduler})
    : _turns = [...plan.turns],
      _scheduler = scheduler ?? ReviewScheduler();

  final List<ReviewTurn> _turns;
  final Map<String, KeptCard> _cards;
  final ReviewScheduler _scheduler;

  int _at = 0;
  bool _answered = false;

  /// The card asked now; null once all are through.
  ReviewTurn? get now => _at < _turns.length ? _turns[_at] : null;

  /// Which card this is, and how many there are (the ones that come again
  /// included).
  int get index => _at;
  int get length => _turns.length;
  bool get finished => _at >= _turns.length;

  /// The learner answered the card asked now, at [at]. What to keep: the
  /// card's new schedule by its key; null when nothing changes (a card that
  /// came again, a second answer).
  ({String key, Map<String, dynamic> state})? answer(
    Recall recall,
    DateTime at,
  ) {
    final turn = now;
    if (turn == null || _answered) return null;
    _answered = true;
    if (turn.again) return null;
    final item = turn.item;
    final kept = _cards[item.key];
    final was = kept == null ? null : ReviewState.fromJson(kept.state);
    if (recall == Recall.notYet) {
      _turns.add(ReviewTurn(item, turn.kind, again: true));
    }
    return (
      key: item.key,
      state: _scheduler.review(item.key, was, recall, at).toJson(),
    );
  }

  /// On to the next card.
  void next() {
    if (finished) return;
    _at++;
    _answered = false;
  }
}
