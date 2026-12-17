import 'dart:math' as math;

import '../data/course_state_repository.dart';
import '../grammar/grammar.dart';
import '../learner/learner_profile.dart';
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
/// the day's review), the encouraging look for a unit, proud for a level.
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
    ),
    cards: _cards,
    order: order,
    now: now,
  );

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
  );

  /// What the Heute card shows.
  TodayView get today => TodayView(
    source.planFor(_facts),
    progress: TodayProgress.of(
      state?.days ?? const {},
      goalMinutes: learner.goalMinutes,
      now: now,
      liveToday: allowance?.usedSeconds ?? 0,
    ),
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

  /// A draw of the level's check; empty while its units aren't all on the
  /// phone.
  List<CheckItem> checkItems(math.Random random) {
    final all = [
      for (final topic in units)
        if (topics.stepsOf(topic.id) case final detail?)
          (topic: topic, detail: detail),
    ];
    return all.length < units.length ? const [] : LevelCheck.draw(all, random);
  }

  /// What is done of each unit now, to tell later what came new.
  Map<String, Set<Station>> get doneNow => {
    for (final topic in units) topic.id: {...topic.done},
  };

  /// What came new since [before] ([doneNow] as it was): the level's last
  /// unit, a unit, a station; null: nothing.
  MenuMoment? momentSince(Map<String, Set<Station>> before) {
    var station = false, unit = false;
    var levelWasDone = true, levelIsDone = units.isNotEmpty;
    for (final topic in units) {
      final was = before[topic.id];
      if (was == null) return null; // another level's units: nothing to say
      final wasDone = topic.stations.every(was.contains);
      levelWasDone = levelWasDone && wasDone;
      levelIsDone = levelIsDone && topic.finished;
      if (topic.finished && !wasDone) unit = true;
      if (topic.done.difference(was).isNotEmpty) station = true;
    }
    if (levelIsDone && !levelWasDone) return MenuMoment.proud;
    if (unit) return MenuMoment.encouraging;
    return station ? MenuMoment.nod : null;
  }
}
