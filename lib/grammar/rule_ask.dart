import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../topics/topic_models.dart';
import 'deciding_word.dart';
import 'gap_build.dart';
import 'loose_word.dart';
import 'practice.dart';
import 'rule_practice.dart';
import 'rule_task.dart';
import 'word_parts.dart';

/// The way an exercise is put to the learner (2026-12-23). The three new ones
/// are made on the phone out of an exercise that is there, and each stands in
/// the place of one of the four stages ([RuleStage]): so the stages, the marks
/// and what the server is told stay as they are.
enum AskWay {
  /// As it always was: picked, built, written or said, as its stage says.
  usual,

  /// Warum?: a line to the word that decides. In the place of a choose.
  why,

  /// Satzbahn: one word of the sentence, put where it belongs. In the place of
  /// a build.
  rail,

  /// Wortbau: a word built out of its parts. In the place of a build.
  parts;

  /// The stage it stands for; null: whichever it is asked at.
  RuleStage? get stage => switch (this) {
    usual => null,
    why => RuleStage.choose,
    rail || parts => RuleStage.build,
  };
}

/// One exercise of a rule's practice, asked in one of the four ways
/// ([RuleStage], 2026-12-21): the exercise itself to pick from or to build
/// ([step]), or what to write or say ([task]). And since 2026-12-23 how it is
/// put ([way]): as usual, or as Warum? ([why]), Satzbahn ([loose]) or Wortbau
/// ([parts]). **This is the one place that says how an exercise is asked;**
/// `RuleAskView` draws what it says.
@immutable
class RuleAsk {
  const RuleAsk._(
    this._item,
    this.stage, {
    this.step,
    this.task,
    this.way = AskWay.usual,
    this.why,
    this.loose,
    this.parts,
  });

  /// Something to write or to say that isn't out of a card's practice: one of
  /// the learner's own sentences.
  const RuleAsk.own(this.stage, RuleTask this.task)
    : _item = null,
      step = null,
      way = AskWay.usual,
      why = null,
      loose = null,
      parts = null;

  /// One of the learner's own sentences in which only a word's place was wrong:
  /// that word, to put where it belongs.
  const RuleAsk.ownPlace(LooseWord this.loose)
    : _item = null,
      stage = RuleStage.build,
      step = null,
      task = null,
      way = AskWay.rail,
      why = null,
      parts = null;

  /// An exercise as it is, that isn't out of a card's practice: a card's own,
  /// from a set without practice; a unit's, in the review.
  const RuleAsk.plain(TopicStep this.step)
    : _item = null,
      stage = RuleStage.choose,
      task = null,
      way = AskWay.usual,
      why = null,
      loose = null,
      parts = null;

  final PracticeItem? _item;
  final RuleStage stage;

  /// The exercise it came from (not of [RuleAsk.own], [RuleAsk.ownPlace] or
  /// [RuleAsk.plain]).
  PracticeItem get item => _item!;

  /// What the learner's marks know it by; null: it is none of a card's practice.
  String? get mark => _item?.mark;

  /// What [RuleStage.choose] and [RuleStage.build] show; of a new way, the
  /// exercise it was made of.
  final TopicStep? step;

  /// What [RuleStage.write] and [RuleStage.say] ask for.
  final RuleTask? task;

  /// How it is put, and what the new ways ask for.
  final AskWay way;
  final DecidingWord? why;
  final LooseWord? loose;
  final WordParts? parts;

  /// [item] asked at [stage] as usual; null: it can't be.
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

  /// [item] put in one of the new ways; null: it can't be asked so
  /// ([AskWay.usual]: see [of]).
  static RuleAsk? so(PracticeItem item, AskWay way, {required String rule}) {
    final step = item.step, stage = way.stage;
    if (step == null || stage == null) return null;
    return switch (way) {
      AskWay.why => switch (DecidingWord.of(step, rule: rule)) {
        final why? => RuleAsk._(item, stage, step: step, way: way, why: why),
        null => null,
      },
      AskWay.rail => switch (LooseWord.of(step, rule: rule)) {
        final loose? => RuleAsk._(
          item,
          stage,
          step: step,
          way: way,
          loose: loose,
        ),
        null => null,
      },
      AskWay.parts => switch (WordParts.of(step, rule: rule)) {
        final parts? => RuleAsk._(
          item,
          stage,
          step: step,
          way: way,
          parts: parts,
        ),
        null => null,
      },
      AskWay.usual => null,
    };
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
  /// easier ways first, more and more of the one the rule has come to. Since
  /// 2026-12-23 with the new ways among them, wherever an exercise of the rule
  /// can be asked so; where none can, the place is asked as it always was.
  /// Two of the same way never stand side by side while there is another.
  /// (The first stage's rounds are drawn mixed, as they always were:
  /// [PracticeRound.draw]; one of their six becomes a Warum?.)
  static const _rounds = {
    RuleStage.build: [_choose, _why, _new, _build, _new, _build],
    RuleStage.write: [_why, _new, _build, _write, _write, _write],
    RuleStage.say: [_why, _new, _write, _write, _say, _say],
  };

  static const _choose = (ways: <AskWay>[], stage: RuleStage.choose);
  static const _why = (ways: [AskWay.why], stage: RuleStage.choose);
  static const _new = (
    ways: [AskWay.rail, AskWay.parts],
    stage: RuleStage.build,
  );
  static const _build = (ways: <AskWay>[], stage: RuleStage.build);
  static const _write = (ways: <AskWay>[], stage: RuleStage.write);
  static const _say = (ways: <AskWay>[], stage: RuleStage.say);

  /// A round of [rule] for a learner at [level]: six of [all] (fewer where
  /// there are fewer), asked as far as [stage]. What was missed comes back
  /// first, then what they haven't met, then what rested longest. No sentence
  /// is asked about twice, and the same [seed] gives the same round.
  static List<RuleAsk> round(
    List<PracticeItem> all, {
    required String rule,
    required TopicLevel level,
    required RuleStage stage,
    PracticeMarks marks = PracticeMarks.none,
    required int seed,
  }) {
    final places = _rounds[stage];
    if (places == null) {
      return _withWhy([
        for (final item in PracticeRound.draw(
          all,
          level: level,
          marks: marks,
          seed: seed,
        ))
          RuleAsk._(item, RuleStage.choose, step: item.step),
      ], rule);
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
    final asked = List<RuleAsk?>.filled(places.length, null);
    bool told(PracticeItem item) =>
        asked.any((a) => a != null && a.item.sentence == item.sentence);
    // (A whole table is for the first stage, the same answer twice for when
    // there is nothing else.)
    double turnIn(PracticeItem item) {
      final answers = {for (final a in asked) ?a?.item.answer};
      var at = turn(item);
      if (item.table && at >= 0) at += 2000;
      if (answers.contains(item.answer)) at += 1000;
      return at;
    }

    void give(int place, RuleAsk ask) {
      asked[place] = ask;
      left.remove(ask.item);
    }

    // One that was right rests until a dozen others were, as in a drawn round
    // (fewer where the rule has few): a rule with two words to build doesn't
    // have them built in every round.
    final rest = math.min(PracticeRound.rest, left.length - places.length);
    bool rests(PracticeItem item) => switch (met[item.mark]) {
      final at? => at >= met.length - rest,
      null => false,
    };

    // The new ways first: few exercises can be asked so, and a harder place
    // would take them away. Of two new ways the one this round hasn't had yet.
    for (final (i, place) in places.indexed) {
      final used = {for (final a in asked) ?a?.way};
      RuleAsk? best;
      var bestAt = double.infinity;
      for (final way in [
        ...place.ways.where((w) => !used.contains(w)),
        ...place.ways.where(used.contains),
      ]) {
        for (final item in left) {
          if (told(item) || rests(item)) continue;
          final at = turnIn(item);
          if (at >= bestAt) continue;
          final ask = so(item, way, rule: rule);
          if (ask == null) continue;
          best = ask;
          bestAt = at;
        }
        if (best != null) break;
      }
      if (best != null) give(i, best);
    }
    // Then the hardest of the others: not every exercise can be asked so.
    for (var i = places.length - 1; i >= 0; i--) {
      if (asked[i] != null) continue;
      RuleAsk? best;
      var bestAt = double.infinity;
      for (final item in left) {
        if (told(item)) continue;
        final at = turnIn(item);
        if (at >= bestAt) continue;
        final ask = of(item, places[i].stage, rule: rule);
        if (ask == null) continue;
        best = ask;
        bestAt = at;
      }
      if (best != null) give(i, best);
    }
    // What was missed comes first, however it can be asked: one that found no
    // place takes that of an exercise that wasn't missed, where it can be
    // asked as that place's stage has it. Rather a place asked as usual than
    // one of a new way.
    for (final item in [...left].where((i) => missed.contains(i.mark))) {
      if (told(item)) continue;
      final free =
          [
            for (final (i, place) in places.indexed)
              if (asked[i] case final there?
                  when !missed.contains(there.item.mark) &&
                      of(item, place.stage, rule: rule) != null)
                i,
          ]..sort((a, b) {
            final usual = [
              a,
              b,
            ].map((i) => asked[i]!.way == AskWay.usual ? 0 : 1);
            return usual.first != usual.last
                ? usual.first.compareTo(usual.last)
                : a.compareTo(b);
          });
      if (free.isEmpty) continue;
      left.add(asked[free.first]!.item);
      give(free.first, of(item, places[free.first].stage, rule: rule)!);
    }
    // A way that has too few exercises: the rest as near to it as they can be.
    for (final (i, place) in places.indexed) {
      if (asked[i] != null) continue;
      for (final item in [
        ...left,
      ]..sort((a, b) => turn(a).compareTo(turn(b)))) {
        if (told(item)) continue;
        if (near(item, place.stage, rule: rule) case final ask?) {
          give(i, ask);
          break;
        }
      }
    }
    // From the easiest to the hardest, as they turned out.
    final out = [...asked.nonNulls];
    final order = {for (final (i, a) in out.indexed) a: i};
    out.sort((a, b) {
      final byStage = a.stage.index.compareTo(b.stage.index);
      return byStage != 0 ? byStage : order[a]!.compareTo(order[b]!);
    });
    return _apart(out);
  }

  /// [round] with no new way twice in a row, while there is another exercise
  /// to stand between the two: the one before them does (a rule that has
  /// nothing to build as usual would end on two Satzbahn side by side).
  static List<RuleAsk> _apart(List<RuleAsk> round) {
    for (var i = 2; i < round.length; i++) {
      final way = round[i].way;
      if (way == AskWay.usual || round[i - 1].way != way) continue;
      if (round[i - 2].way == way) continue;
      final between = round.removeAt(i - 2);
      round.insert(i - 1, between);
    }
    return round;
  }

  /// A round of the first stage with one of its exercises as a Warum?: never
  /// the first, which is asked as usual, and rather one that stands beside
  /// another of its kind.
  static List<RuleAsk> _withWhy(List<RuleAsk> round, String rule) {
    RuleAsk? found;
    var at = -1, beside = false;
    for (var i = 1; i < round.length; i++) {
      final kind = round[i].item.kind;
      final neighbour =
          round[i - 1].item.kind == kind ||
          i + 1 < round.length && round[i + 1].item.kind == kind;
      if (found != null && (beside || !neighbour)) continue;
      final ask = so(round[i].item, AskWay.why, rule: rule);
      if (ask == null) continue;
      found = ask;
      at = i;
      beside = neighbour;
      if (beside) break;
    }
    return found == null ? round : ([...round]..[at] = found);
  }
}
