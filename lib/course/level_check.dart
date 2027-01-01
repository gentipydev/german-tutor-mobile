import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../data/course_state_repository.dart';
import '../grammar/grammar.dart';
import '../grammar/path.dart';
import '../learner/learner_profile.dart';
import '../review/review_cards.dart';
import '../topics/topic_models.dart';
import 'personal_order.dart';

/// What the check looks at, each for itself: one can't make up for another.
enum CheckArea { grammar, words, listening }

/// One exercise of the Stufen-Check: the unit it is from (a rule's: the unit it
/// goes with on the path), its area, and the rule it tests, if it does.
@immutable
class CheckItem {
  const CheckItem({
    required this.topicId,
    required this.step,
    required this.area,
    this.rule,
    this.core = false,
  });

  final String topicId;
  final TopicStep step;
  final CheckArea area;
  final String? rule;

  /// Asked because its rule is one of the level's core rules. (A unit's own
  /// exercise may test a rule, too.)
  final bool core;
}

/// A core rule of the level with its grammar card, and the unit it goes with.
typedef CoreRule = ({GrammarCard card, String topicId});

/// The Stufen-Check (the course, phase 4): mixed exercises from a level's
/// units, offered once its core is done. Passing it offers the next level;
/// the learner decides. Its outcome is a card of the course's state
/// ("check:a1"), so another phone knows it too.
///
/// A level's first [coreUnits] units are its **core** (2026-12-28). The units
/// after them ("Mehr Themen") are extra: the check never waits for them, and
/// asks from one only once the learner has finished it ([askedOf]). B1's topics to
/// discuss are no units, so nothing waits for them either.
///
/// Since 2026-12-21 it asks every core rule of the level ([GrammarPath.coreOf])
/// once, and [rest] exercises more for words and listening. To pass, 70 % is
/// right and at least half in each area ([CheckScore]). On a phone without the
/// path, or its cards, it is the twelve exercises of the units it was.
abstract final class LevelCheck {
  /// How many exercises without the rules, and the share right that passes.
  static const size = 12;
  static const pass = 0.7;

  /// Beside the rules: so many of words and listening, at least [least] of each
  /// where there are as many.
  static const rest = 8, least = 3;

  /// The share right each area needs.
  static const passArea = 0.5;

  /// How many units make a level's core: its first ones, by their number.
  static const coreUnits = 4;

  /// Whether [unit] belongs to its level's core (a training with no number in the
  /// course isn't one of the extra ones).
  static bool isCore(Topic unit) =>
      unit.isUnit && (unit.course?.unit ?? 0) <= coreUnits;

  /// Which of a level's [units] its check asks: the core, and those beyond it
  /// that the learner has finished.
  static List<Topic> askedOf(List<Topic> units) => [
    for (final unit in units)
      if (isCore(unit) || unit.finished) unit,
  ];

  static String keyOf(CefrLevel level) => 'check:${level.wire.toLowerCase()}';

  static bool passes(int right, int of) => of > 0 && right / of >= pass;

  /// The level after [level], as the course offers it; null after the last.
  static CefrLevel? after(CefrLevel level) =>
      level.index + 1 < CefrLevel.values.length
      ? CefrLevel.values[level.index + 1]
      : null;

  /// The exercises of one check: as many from each unit, its kinds in turn
  /// (a gap, a build, an article, something heard …), mixed by [random]; a
  /// new draw each time. With [rules], one exercise of each rule, and the units'
  /// words and what is heard in them.
  static List<CheckItem> draw(
    List<ReviewUnit> units,
    math.Random random, {
    List<CoreRule> rules = const [],
    TopicLevel level = TopicLevel.a1,
  }) {
    final asked = [for (final rule in rules) ?_ofRule(rule, level, random)];
    final perUnit = _perUnit(units, random);
    return (asked.isEmpty
          ? _evenly(perUnit, size)
          : [...asked, ..._besides(perUnit)])
      ..shuffle(random);
  }

  /// An exercise of [rule] to pick or to build, at [level]; null: none.
  static CheckItem? _ofRule(
    CoreRule rule,
    TopicLevel level,
    math.Random random,
  ) {
    final (:card, :topicId) = rule;
    final its = RuleCard(card: card, level: level);
    final step = its.kinds.isEmpty
        ? (card.exercises.isEmpty
              ? null
              : card.exercises[random.nextInt(card.exercises.length)])
        : its.askedWith(ReviewKind.choose, random.nextInt(1 << 20)).step;
    return step == null
        ? null
        : CheckItem(
            topicId: topicId,
            step: step,
            area: CheckArea.grammar,
            rule: card.key,
            core: true,
          );
  }

  /// [rest] of words and listening, evenly from the units, [least] of each
  /// first. With more units than places for one area, the words begin further
  /// on: so every unit is asked something.
  static List<CheckItem> _besides(List<List<CheckItem>> perUnit) {
    final on = math.max(0, perUnit.length - rest ~/ 2);
    final by = {
      for (final area in [CheckArea.words, CheckArea.listening])
        area: _evenly([
          for (final mine
              in area == CheckArea.words
                  ? [...perUnit.skip(on), ...perUnit.take(on)]
                  : perUnit)
            [
              for (final item in mine)
                if (item.area == area) item,
            ],
        ], rest),
    };
    final out = [for (final items in by.values) ...items.take(least)];
    for (var n = least; out.length < rest && n < rest; n++) {
      for (final items in by.values) {
        if (n < items.length && out.length < rest) out.add(items[n]);
      }
    }
    return out;
  }

  /// [many] items, one from each unit in turn.
  static List<CheckItem> _evenly(List<List<CheckItem>> perUnit, int many) {
    final out = <CheckItem>[];
    for (var round = 0; out.length < many; round++) {
      var any = false;
      for (final mine in perUnit) {
        if (round >= mine.length || out.length >= many) continue;
        any = true;
        out.add(mine[round]);
      }
      if (!any) break;
    }
    return out;
  }

  static CheckArea _areaOf(TopicStep step, String? rule) => switch (step) {
    HearPickStep() || HearBuildStep() || HearWordStep() => CheckArea.listening,
    _ when rule != null && step is! ArticleStep => CheckArea.grammar,
    _ => CheckArea.words,
  };

  /// Each unit's exercises, its kinds in turn.
  static List<List<CheckItem>> _perUnit(
    List<ReviewUnit> units,
    math.Random random,
  ) {
    final perUnit = <List<CheckItem>>[];
    for (final (:topic, :detail) in units) {
      final byKind = <Type, List<TopicStep>>{};
      final rules = Map<TopicStep, String>.identity();
      for (final (i, step) in detail.steps.indexed) {
        if (GrammarPath.current.ruleOf(detail.pieceOf(i)?.id)
            case final rule?) {
          rules[step] = rule;
        }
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
          if (k.isEmpty) continue;
          final step = k.removeLast(), rule = rules[step];
          mine.add(
            CheckItem(
              topicId: topic.id,
              step: step,
              area: _areaOf(step, rule),
              rule: rule,
            ),
          );
        }
      }
      perUnit.add(mine);
    }
    return perUnit;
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
    final core = units.where(isCore);
    // (The first units of a new course come one after the other. Its check waits
    // for all of them: nobody leaves a level after one of four.)
    if (units.any((u) => u.needsCourse) && core.length < coreUnits) {
      return CheckStanding.closed;
    }
    final done = core.where((u) => u.finished).length;
    if (done < order.checkAfter(core.length)) return CheckStanding.closed;
    return kept == null ? CheckStanding.open : CheckStanding.tried;
  }
}

/// How a check went, area by area.
class CheckScore {
  final _areas = <CheckArea, ({int right, int of})>{};

  void add(CheckArea area, {required bool right}) {
    final was = _areas[area] ?? (right: 0, of: 0);
    _areas[area] = (right: was.right + (right ? 1 : 0), of: was.of + 1);
  }

  int get right => _areas.values.fold(0, (n, a) => n + a.right);
  int get of => _areas.values.fold(0, (n, a) => n + a.of);

  /// Whether it passes: 70 %, and with [eachArea] half in every area too.
  bool passes({required bool eachArea}) =>
      LevelCheck.passes(right, of) &&
      (!eachArea ||
          _areas.values.every((a) => a.right / a.of >= LevelCheck.passArea));
}

enum CheckStanding {
  /// Units of the core are still to be done (or there is no level after this
  /// one).
  closed,

  /// Open, not taken yet.
  open,

  /// Taken without passing: open again whenever they like.
  tried,

  /// Passed; the next level is theirs to take.
  passed,
}
