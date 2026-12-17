import '../learner/learner_profile.dart';

/// Who gets what of the course, as the backend says with the start-up call
/// (`GET /v1/bootstrap` → `course`): the levels whose learners get Themen as
/// a course and the tutor page that opens on today's plan ([levels]), and the
/// levels whose live calls have a time limit and a daily allowance
/// ([limitLevels]).
///
/// Both empty ([none]): the app as it was before the course, for everyone.
/// That is also what it is until the backend has said (an older backend
/// never does): the way back needs no release.
class CourseSwitches {
  const CourseSwitches({this.levels = const {}, this.limitLevels = const {}});

  /// From the start-up call's answer (or the phone's copy of it); anything
  /// else there reads as [none].
  factory CourseSwitches.fromBootstrap(Map<String, dynamic>? bootstrap) {
    final course = bootstrap?['course'];
    if (course is! Map) return none;
    Set<String> codes(Object? list) => {
      if (list is List)
        for (final level in list)
          if (level is String) level,
    };
    return CourseSwitches(
      levels: codes(course['levels']),
      limitLevels: codes(course['limit_levels']),
    );
  }

  static const none = CourseSwitches();

  /// Levels as the backend names them ("A0" … "C2").
  final Set<String> levels, limitLevels;

  /// Whether a learner at [level] gets the course.
  bool courseFor(CefrLevel? level) =>
      level != null && levels.contains(level.wire);

  /// Whether a learner at [level] has the call limits.
  bool limitsFor(CefrLevel? level) =>
      level != null && limitLevels.contains(level.wire);

  @override
  bool operator ==(Object other) =>
      other is CourseSwitches &&
      other.levels.length == levels.length &&
      other.levels.containsAll(levels) &&
      other.limitLevels.length == limitLevels.length &&
      other.limitLevels.containsAll(limitLevels);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(levels),
    Object.hashAllUnordered(limitLevels),
  );
}
