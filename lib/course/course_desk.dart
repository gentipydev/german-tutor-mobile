import 'dart:math' as math;

import '../cheatsheet/cheat_sheet_items.dart';
import '../data/course_state_repository.dart';
import '../grammar/grammar.dart';
import '../grammar/path.dart';
import '../grammar/rule_memory.dart';
import '../learner/learner_profile.dart';
import '../notebook/notebook_models.dart';
import '../review/review_cards.dart';
import '../review/review_session.dart';
import '../screens/topics_screen.dart';
import '../topics/topic_models.dart';
import '../topics/topic_store.dart';
import 'allowance.dart';
import 'level_check.dart';
import 'personal_order.dart';
import 'station.dart';
import 'today.dart';

/// What the learner did on the course's pages, for the tutor's silent
/// reaction when they come back to the menu (3.9): a nod for a station (or
/// the day's review), the encouraging look for a unit, proud for a level (its
/// core, and once more for all of its units).
enum MenuMoment { nod, encouraging, proud }

/// The course as it stands for one learner now: what the gate and its pages
/// ask of it, worked out from what is on the phone (the topics, the course's
/// state, the profile, the live minutes). It keeps nothing itself.
class CourseDesk {
  const CourseDesk({
    required this.topics,
    required this.state,
    required this.learner,
    required this.level,
    required this.now,
    this.allowance,
    this.offline = false,
    this.source = const RulesToday(),
    this.offers = const [],
  });

  final TopicStore topics;

  /// Their review cards and days; null before they are known (nothing to
  /// review then).
  final CourseStateRepository? state;
  final CourseLearner learner;
  final CefrLevel? level;
  final DateTime now;
  final LiveAllowance? allowance;
  final bool offline;
  final TodaySource source;

  /// What the features' own pages suggest for today.
  final List<TodayPlace> offers;

  PersonalOrder get order => PersonalOrder(learner, now: now);

  Map<String, KeptCard> get _cards => state?.cards ?? const {};

  /// Their level's units, in course order.
  List<Topic> get units => TopicsScreen.ordered(
    topics.list?.at(TopicLevel.ofLearner(level)) ?? const [],
    course: true,
  );

  /// Every unit up to their level they have begun, with its steps, as the
  /// phone has them: what a lower level taught is still reviewed.
  List<ReviewUnit> get _met {
    final top = TopicLevel.ofLearner(level).index;
    final list = topics.list;
    if (list == null) return const [];
    return [
      for (final l in TopicLevel.values.take(top + 1))
        for (final topic in TopicsScreen.ordered(list.at(l), course: true))
          if (topic.course != null &&
              topic.done.any(
                const {
                  Station.words,
                  Station.dialogue,
                  Station.exercises,
                }.contains,
              ))
            if (topics.stepsOf(topic.id) case final detail?)
              (topic: topic, detail: detail),
    ];
  }

  /// Today's review.
  ReviewPlan get review => ReviewPlan.of(
    items: reviewItems(
      units: _met,
      words: state?.words ?? const [],
      patterns: state?.patterns ?? const [],
      rules: _rules,
      varied: _beginner,
    ),
    cards: _cards,
    order: order,
    now: now,
  );

  /// Whether they are at A0 to A2, whose rules come back in the review.
  bool get _beginner => switch (level) {
    final level? => level.index <= CefrLevel.a2.index,
    null => false,
  };

  /// The rules to recall in the review (A0 to A2): those whose grammar card
  /// they have been through. One practised before rules came back at all has
  /// no schedule yet: at most two of these join a day.
  List<RuleCard> get _rules {
    if (!_beginner) return const [];
    final cards = _cards;
    final scheduled = <RuleCard>[], practised = <RuleCard>[];
    var joined = 0; // rules that came into the review today
    for (final card in GrammarSet.current.cards) {
      if (card.practice.isEmpty) continue;
      final marks = CourseStateRepository.marksIn(cards, card.key);
      final memory = RuleMemory.fromState(
        cards[CourseStateRepository.ruleKey(card.key)]?.state,
      );
      final due = memory.schedule;
      if (due == null && !marks.practised) continue;
      if (due != null && due.reps == 1 && _today(due.card.lastReview)) joined++;
      (due == null ? practised : scheduled).add(
        RuleCard(
          card: card,
          level: TopicLevel.ofLearner(level),
          marks: marks,
          stage: memory.practice.stage,
          slipped: _slippedAt(card.key),
        ),
      );
    }
    return [...scheduled, ...practised.take(math.max(0, 2 - joined))];
  }

  bool _today(DateTime? at) =>
      at != null && TodayProgress.dayOf(at) == TodayProgress.dayOf(now);

  /// When a conversation last brought [pattern] up as a mistake; null: none
  /// that still counts.
  DateTime? _slippedAt(String pattern) => (state?.patterns ?? const [])
      .where((p) => p.key == pattern && p.status == PatternStatus.active)
      .firstOrNull
      ?.lastSeenAt;

  TodayFacts get _facts => TodayFacts(
    units: units,
    order: order,
    level: level,
    review: review,
    allowance: allowance,
    offline: offline,
    patterns: state?.patterns ?? const [],
    grammar: GrammarSet.current,
    cards: _cards,
    days: state?.days ?? const {},
    offers: offers,
  );

  /// What the Heute card shows.
  TodayView get today => TodayView(
    source.planFor(_facts),
    progress: TodayProgress.of(
      state?.days ?? const {},
      goalMinutes: learner.goalMinutes,
      now: now,
      liveToday: allowance?.liveOn(now) ?? 0,
    ),
    day: TodayProgress.dayOf(now),
  );

  /// Where they stand with their level's check.
  CheckStanding get check {
    final level = this.level;
    return level == null
        ? CheckStanding.closed
        : LevelCheck.standing(
            level: level,
            units: units,
            cards: _cards,
            order: order,
          );
  }

  /// The core rules of the level that go with [asked], those whose cards are on
  /// the phone: a rule taught in a unit beyond the core is asked with its unit.
  List<CoreRule> _coreRules(List<Topic> asked) => [
    if (_beginner)
      for (final step in GrammarPath.current.coreOf(
        TopicLevel.ofLearner(level),
      ))
        if (asked.any((unit) => unit.id == step.unit))
          if (GrammarSet.current[step.pattern] case final card?)
            (card: card, topicId: step.unit),
  ];

  /// A draw of the level's check ([LevelCheck.askedOf] its units); empty while
  /// the units it asks aren't all on the phone.
  List<CheckItem> checkItems(math.Random random) {
    final asked = LevelCheck.askedOf(units);
    final all = [
      for (final topic in asked)
        if (topics.stepsOf(topic.id) case final detail?)
          (topic: topic, detail: detail),
    ];
    return all.length < asked.length
        ? const []
        : LevelCheck.draw(
            all,
            random,
            rules: _coreRules(asked),
            level: TopicLevel.ofLearner(level),
          );
  }

  /// What the Spickzettel holds of the learner's own in a free
  /// conversation: up to three words due today, each with a sentence that
  /// uses it, and the pattern being practised, as a sentence to lean on
  /// (its grammar card's first example; the second behind it). Empty when
  /// there is neither.
  List<CheatSheetItem> get sheetItems {
    final words = <CheatSheetItem>[];
    for (final turn in review.turns) {
      if (words.length == 3 || turn.fresh) break;
      final item = turn.item;
      if (item is! UnitWordCard) continue;
      final word = item.word;
      final example = _exampleOf(word, topics.stepsOf(item.topic));
      if (example == null) continue;
      words.add(
        word.article == null
            ? PhraseItem(
                phrase: Said(word.de, word.en),
                example: example,
                drawing: word.drawing,
              )
            : WordItem(
                article: word.article!,
                word: Said(word.de, word.en),
                example: example,
                drawing: word.drawing,
              ),
      );
    }
    final key = order.grammarFor([
      for (final p in state?.patterns ?? const <PracticePattern>[])
        if (p.status == PatternStatus.active && GrammarSet.current.has(p.key))
          (key: p.key, lastSeen: p.lastSeenAt, occurrences: p.occurrences),
    ]);
    final card = GrammarSet.current[key];
    return [
      ...words,
      if (card != null)
        PatternItem(
          rule: Said(card.examples.first.de, card.examples.first.en),
          example: Said(card.examples.last.de, card.examples.last.en),
          moved: card.examples.last.focus.first
              .replaceAll(RegExp(r'[\[\]]'), '')
              .split('=')
              .first,
        ),
    ];
  }

  /// A sentence that uses [word]: its own, else the line of the unit's
  /// dialogue that has it.
  static Said? _exampleOf(TopicWord word, TopicDetail? detail) {
    if (word.example case final own?) return Said(own.de, own.en);
    final has = RegExp(
      '(?<![\\wäöüÄÖÜß])${RegExp.escape(word.de)}(?![\\wäöüÄÖÜß])',
    );
    for (final line in detail?.dialogue?.lines ?? const <DialogueLine>[]) {
      if (has.hasMatch(line.said)) return Said(line.said, line.saidEn);
    }
    return null;
  }

  /// What is done of each unit now, to tell later what came new.
  Map<String, Set<Station>> get doneNow => {
    for (final topic in units) topic.id: {...topic.done},
  };

  /// What came new since [before] ([doneNow] as it was): the last unit of the
  /// level's core, or of all its units; a unit; a station; null: nothing.
  MenuMoment? momentSince(Map<String, Set<Station>> before) {
    final units = this.units;
    // (Another level's units: nothing to say.)
    if (units.any((topic) => !before.containsKey(topic.id))) return null;
    bool wasDone(Topic topic) =>
        topic.stations.every(before[topic.id]!.contains);
    bool justDone(Iterable<Topic> some) =>
        some.every((topic) => topic.finished) && !some.every(wasDone);
    if (justDone(units.where(LevelCheck.isCore)) || justDone(units)) {
      return MenuMoment.proud;
    }
    if (units.any((topic) => justDone([topic]))) return MenuMoment.encouraging;
    return units.any(
          (topic) => topic.done.difference(before[topic.id]!).isNotEmpty,
        )
        ? MenuMoment.nod
        : null;
  }
}
