import 'package:flutter/foundation.dart';

import '../course/course_switches.dart';
import '../learner/learner_profile.dart';
import '../settings/learner_settings.dart';
import '../topics/topic_models.dart';

/// One thing that is different in the app at another level.
enum LevelEffect {
  courseEnds,
  courseComes,
  englishGoes,
  englishComes,
  topics,
  faster,
  slower,
  moreGerman,
  lessGerman,
  correctsMore,
  correctsLess,
  sheetOff,
  sheetOn,
}

/// What another level changes for a learner, so they can decide: in the
/// settings before they change it, and on the card that suggests one.
///
/// Worked out from what the app itself goes by, not from a table of its own:
/// it names nothing that doesn't happen, and leaves out what the learner has
/// chosen themselves (their pace stays theirs at every level). That the
/// German gets harder is never said: the tutor begins where they spoke last
/// time, whatever level is set.
@immutable
class LevelChange {
  const LevelChange._(this.from, this.to, this.effects, this.courseUpTo);

  /// From the level [learner] has (there has to be one) to [to]. [sheetAt]:
  /// whether the Spickzettel is on for them at a level; null: it isn't
  /// offered here.
  factory LevelChange.of(
    LearnerSettings learner,
    CefrLevel to, {
    required CourseSwitches course,
    bool Function(CefrLevel level)? sheetAt,
  }) {
    final from = learner.level!;
    final then = learner.withValue(Setting.level, to.wire);
    final hasCourse = course.courseFor(from), getsCourse = course.courseFor(to);
    final sheet = sheetAt?.call(from), sheetThen = sheetAt?.call(to);

    /// How far a preference goes up or down in the order of its [choices]:
    /// their own choice, else what is automatic at each of the two levels.
    int step(Setting setting, List<SettingChoice> choices) {
      int at(CefrLevel level) {
        final wire = learner[setting] ?? learner.automaticAt(level)[setting];
        return choices.indexWhere((choice) => choice.wire == wire);
      }

      return at(to) - at(from);
    }

    final pace = step(Setting.pace, SpeakingPace.values);
    final german = step(Setting.explanationAmount, ExplanationAmount.values);
    final corrections = step(Setting.corrections, Corrections.values);
    return LevelChange._(from, to, [
      if (hasCourse && !getsCourse) LevelEffect.courseEnds,
      if (getsCourse && !hasCourse) LevelEffect.courseComes,
      if (learner.help && !then.help) LevelEffect.englishGoes,
      if (then.help && !learner.help) LevelEffect.englishComes,
      if (TopicLevel.ofLearner(to) != TopicLevel.ofLearner(from))
        LevelEffect.topics,
      if (pace > 0) LevelEffect.faster,
      if (pace < 0) LevelEffect.slower,
      if (german > 0) LevelEffect.moreGerman,
      if (german < 0) LevelEffect.lessGerman,
      if (corrections > 0) LevelEffect.correctsMore,
      if (corrections < 0) LevelEffect.correctsLess,
      if (sheet == true && sheetThen == false) LevelEffect.sheetOff,
      if (sheet == false && sheetThen == true) LevelEffect.sheetOn,
    ], CefrLevel.values.where(course.courseFor).lastOrNull);
  }

  final CefrLevel from, to;

  /// All that changes, the weightiest first.
  final List<LevelEffect> effects;

  /// The last level with the course; null: none has it.
  final CefrLevel? courseUpTo;

  /// So many are said: whoever reads more than this decides nothing.
  static const most = 4;

  Iterable<LevelEffect> get said => effects.take(most);
}
