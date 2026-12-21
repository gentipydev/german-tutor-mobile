import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../topics/topic_models.dart';
import 'gap_build.dart';
import 'practice.dart';
import 'rule_practice.dart';
import 'rule_task.dart';

/// One exercise of a rule's practice, asked in one of the four ways
/// ([RuleStage], 2026-12-21): the exercise itself to pick from or to build
/// ([step]), or what to write or say ([task]).
@immutable
class RuleAsk {
  const RuleAsk._(this._item, this.stage, {this.step, this.task});

  /// Something to write or to say that isn't out of a card's practice: one of
  /// the learner's own sentences.
  const RuleAsk.own(this.stage, RuleTask this.task) : _item = null, step = null;

  final PracticeItem? _item;
  final RuleStage stage;

  /// The exercise it came from (not of [RuleAsk.own]).
  PracticeItem get item => _item!;

  /// What [RuleStage.choose] and [RuleStage.build] show.
  final TopicStep? step;

  /// What [RuleStage.write] and [RuleStage.say] ask for.
  final RuleTask? task;

  /// [item] asked at [stage]; null: it can't be.
  static RuleAsk? of(
    PracticeItem item,
    RuleStage stage, {
    required String rule,
  }) {
    final step = item.step;
    if (step == null) return null;
    switch (stage) {
      case RuleStage.choose:
        return step is BuildStep ? null : RuleAsk._(item, stage, step: step);
      case RuleStage.build:
        final built = switch (step) {
          BuildStep() => step,
          GapStep() => buildFromGap(step, rule: rule),
          ChoiceStep() when rule == 'article.missing_or_extra' =>
            buildFromArticles(step),
          ChangeStep(:final to) when rule == 'word_order.question' => _question(
            to.text,
            to.en,
            step,
          ),
          _ => null,
        };
        return built == null ? null : RuleAsk._(item, stage, step: built);
      case RuleStage.write:
        final task = RuleTask.of(step, rule: rule);
        return task == null || !task.writable
            ? null
            : RuleAsk._(item, stage, task: task);
      case RuleStage.say:
        final task = RuleTask.of(step, rule: rule);
        return task == null ? null : RuleAsk._(item, stage, task: task);
    }
  }

  /// [item] as near to [stage] as it can be asked: that way, else an easier
  /// one, else a harder.
  static RuleAsk? near(
    PracticeItem item,
    RuleStage stage, {
    required String rule,
  }) {
    for (final way in [
      for (var i = stage.index; i >= 0; i--) RuleStage.values[i],
      for (var i = stage.index + 1; i < RuleStage.values.length; i++)
        RuleStage.values[i],
    ]) {
      if (of(item, way, rule: rule) case final ask?) return ask;
    }
    return null;
  }

  /// A yes/no question to build ("Magst du Bier?"): its capital letter and its
  /// question mark leave one order for a few words.
  static BuildStep? _question(String text, String en, ChangeStep step) {
    final words = text.replaceAll('?', '').split(' ');
    return !text.endsWith('?') || words.length > 4 || words.length < 3
        ? null
        : BuildStep(
            sentence: '${List.filled(words.length, '___').join(' ')}?',
            tiles: words,
            en: en,
            show: step.to.show,
          );
  }

  // ---- A round -------------------------------------------------------------------

  /// What a round asks at each stage, from its first exercise to its last: the
  /// easier ways first, more and more of the one the rule has come to. (The
  /// first stage's rounds are mixed as they always were: [PracticeRound.draw].)
  static const _rounds = {
    RuleStage.build: [
      RuleStage.choose,
      RuleStage.choose,
      RuleStage.build,
      RuleStage.build,
      RuleStage.build,
      RuleStage.build,
    ],
    RuleStage.write: [
      RuleStage.choose,
      RuleStage.build,
      RuleStage.build,
      RuleStage.write,
      RuleStage.write,
      RuleStage.write,
    ],
    RuleStage.say: [
      RuleStage.choose,
      RuleStage.build,
      RuleStage.write,
      RuleStage.write,
      RuleStage.say,
      RuleStage.say,
    ],
  };

  /// A round of [rule] for a learner at [level]: six of [all] (fewer where
  /// there are fewer), asked as far as [stage]. What was missed comes back
  /// first, then what they haven't met, then what rested longest.
  static List<RuleAsk> round(
    List<PracticeItem> all, {
    required String rule,
    required TopicLevel level,
    required RuleStage stage,
    PracticeMarks marks = PracticeMarks.none,
    required int seed,
  }) {
    final ways = _rounds[stage];
    if (ways == null) {
      return [
        for (final item in PracticeRound.draw(
          all,
          level: level,
          marks: marks,
          seed: seed,
        ))
          RuleAsk._(item, RuleStage.choose, step: item.step),
      ];
    }
    final left = PracticeRound.poolOf(all, level)..shuffle(math.Random(seed));
    final met = {for (final (i, m) in marks.right.indexed) m: i};
    final missed = {...marks.missed.take(PracticeRound.missedAtMost)};
    double turn(PracticeItem item) => missed.contains(item.mark)
        ? -1
        : marks.missed.contains(item.mark)
        ? 500
        : switch (met[item.mark]) {
            null => 0,
            final at => 1.0 + at,
          };
    final asked = List<RuleAsk?>.filled(ways.length, null);
    // The hardest are given out first: not every exercise can be asked so.
    for (var i = ways.length - 1; i >= 0; i--) {
      final answers = {for (final a in asked) ?a?.item.answer};
      RuleAsk? best;
      var bestAt = double.infinity;
      for (final item in left) {
        var at = turn(item);
        // (A whole table is for the first stage, the same answer twice for when
        // there is nothing else.)
        if (item.table && at >= 0) at += 2000;
        if (answers.contains(item.answer)) at += 1000;
        if (at >= bestAt) continue;
        if (of(item, ways[i], rule: rule) case final ask?) {
          best = ask;
          bestAt = at;
        }
      }
      if (best == null) continue;
      asked[i] = best;
      left.remove(best.item);
    }
    // A way that has too few exercises: the rest as near to it as they can be.
    for (final (i, way) in ways.indexed) {
      if (asked[i] != null) continue;
      for (final item in [
        ...left,
      ]..sort((a, b) => turn(a).compareTo(turn(b)))) {
        if (near(item, way, rule: rule) case final ask?) {
          asked[i] = ask;
          left.remove(item);
          break;
        }
      }
    }
    // From the easiest to the hardest, as they turned out.
    final out = [...asked.nonNulls];
    final order = {for (final (i, a) in out.indexed) a: i};
    return out..sort((a, b) {
      final byStage = a.stage.index.compareTo(b.stage.index);
      return byStage != 0 ? byStage : order[a]!.compareTo(order[b]!);
    });
  }
}
