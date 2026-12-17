import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../data/course_state_repository.dart';
import '../learner/learner_profile.dart';
import '../review/review_cards.dart';
import '../topics/topic_models.dart';
import 'personal_order.dart';

/// One exercise of the Stufen-Check, and the unit it is from.
typedef CheckItem = ({String topicId, TopicStep step});

/// The Stufen-Check (the course, phase 4): about twelve mixed exercises
/// from all of a level's units, offered once they are done. Passing it
/// offers the next level; the learner decides. Its outcome is a card of the
/// course's state ("check:a1"), so another phone knows it too.
abstract final class LevelCheck {
  /// How many exercises, and the share right that passes.
  static const size = 12;
  static const pass = 0.7;

  static String keyOf(CefrLevel level) => 'check:${level.wire.toLowerCase()}';

  static bool passes(int right, int of) => of > 0 && right / of >= pass;

  /// The level after [level], as the course offers it; null after the last.
  static CefrLevel? after(CefrLevel level) =>
      level.index + 1 < CefrLevel.values.length
      ? CefrLevel.values[level.index + 1]
      : null;

  /// The exercises of one check: as many from each unit, its kinds in turn
  /// (a gap, a build, an article, something heard …), mixed by [random]; a
  /// new draw each time.
  static List<CheckItem> draw(List<ReviewUnit> units, math.Random random) {
    final perUnit = <List<CheckItem>>[];
    for (final (:topic, :detail) in units) {
      final byKind = <Type, List<TopicStep>>{};
      for (final step in detail.steps) {
        final asks = switch (step) {
          GapStep() ||
          BuildStep() ||
          ArticleStep() ||
          HearPickStep() ||
          HearBuildStep() ||
          HearWordStep() => true,
          _ => false,
        };
        if (asks) (byKind[step.runtimeType] ??= []).add(step);
      }
      // (A unit has few exercises of its own; its words' articles and the
      // learner's lines fill up, as the review asks them.)
      for (final item in reviewItems(
        units: [
          (topic: topic.withReported({...topic.stations}), detail: detail),
        ],
      )) {
        for (final kind in item.kinds) {
          final step = item.stepFor(kind, random.nextInt(1 << 20));
          if (step is ArticleStep ||
              (item is UnitLineCard && step is BuildStep)) {
            final list = byKind[step.runtimeType] ??= [];
            if (!list.any((s) => _same(s, step as TopicStep))) {
              list.add(step as TopicStep);
            }
          }
        }
      }
      final kinds = [
        for (final list in byKind.values) [...list]..shuffle(random),
      ]..shuffle(random);
      final mine = <CheckItem>[];
      while (kinds.any((k) => k.isNotEmpty)) {
        for (final k in kinds) {
          if (k.isNotEmpty) mine.add((topicId: topic.id, step: k.removeLast()));
        }
      }
      perUnit.add(mine);
    }
    final out = <CheckItem>[];
    for (var round = 0; out.length < size; round++) {
      var any = false;
      for (final mine in perUnit) {
        if (round >= mine.length || out.length >= size) continue;
        any = true;
        out.add(mine[round]);
      }
      if (!any) break;
    }
    return out..shuffle(random);
  }

  static bool _same(TopicStep a, TopicStep b) => switch ((a, b)) {
    (ArticleStep a, ArticleStep b) => a.noun == b.noun,
    (BuildStep a, BuildStep b) =>
      a.sentence == b.sentence && listEquals(a.tiles, b.tiles),
    _ => false,
  };

  /// Where the learner stands with the check of their level.
  static CheckStanding standing({
    required CefrLevel level,
    required List<Topic> units,
    required Map<String, KeptCard> cards,
    required PersonalOrder order,
  }) {
    if (units.isEmpty || after(level) == null) return CheckStanding.closed;
    final kept = cards[keyOf(level)];
    if (kept?.state['passed'] == true) return CheckStanding.passed;
    final done = units.where((u) => u.finished).length;
    if (done < order.checkAfter(units.length)) return CheckStanding.closed;
    return kept == null ? CheckStanding.open : CheckStanding.tried;
  }
}

enum CheckStanding {
  /// Units are still to be done (or there is no level after this one).
  closed,

  /// Open, not taken yet.
  open,

  /// Taken without passing: open again whenever they like.
  tried,

  /// Passed; the next level is theirs to take.
  passed,
}
