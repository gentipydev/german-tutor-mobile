import 'package:flutter/foundation.dart';

/// The sheet of an exam as the backend fills it in (C8, its `ExamSheet`): what
/// a learner reaches in one part, by the exam's own criteria. The letter and
/// the talk have the same. (Its place is `lib/exam/`, where it moves; nothing
/// in here is about letters.)
@immutable
class ExamSheet {
  const ExamSheet({
    required this.exam,
    required this.part,
    required this.criteria,
    this.roughly,
    this.nextSteps = const [],
  });

  /// "dtz", and "letter" or "speaking.1".
  final String exam, part;
  final List<ExamCriterion> criteria;

  /// "ungefähr B1"; never whether they would pass.
  final String? roughly;
  final List<ExamNextStep> nextSteps;

  /// The sum of what is judged, and what could be reached in it.
  double get points => criteria.fold(0, (sum, c) => sum + (c.points ?? 0));
  double get most =>
      criteria.fold(0, (sum, c) => sum + (c.points == null ? 0 : c.most));

  /// Something isn't judged yet (the pronunciation): the sum is without it.
  bool get complete => criteria.every((c) => c.points != null);

  /// Null: it can't be read.
  static ExamSheet? fromJson(Object? json) => switch (json) {
    {
      'exam': final String exam,
      'part': final String part,
      'criteria': final List<dynamic> criteria,
    } =>
      ExamSheet(
        exam: exam,
        part: part,
        criteria: [for (final c in criteria) ?ExamCriterion.fromJson(c)],
        roughly: json['roughly'] as String?,
        nextSteps: [
          for (final step in (json['next_steps'] as List?) ?? const [])
            ?ExamNextStep.fromJson(step),
        ],
      ),
    _ => null,
  };
}

/// One of its criteria. [points] null: not judged yet.
@immutable
class ExamCriterion {
  const ExamCriterion({
    required this.key,
    required this.title,
    required this.points,
    required this.most,
    this.said,
    this.better,
  });

  final String key, title;
  final double? points;
  final double most;

  /// A sentence of the learner's own, and how it would be better.
  final String? said, better;

  static ExamCriterion? fromJson(Object? json) => switch (json) {
    {
      'key': final String key,
      'title': final String title,
      'most': final num most,
    } =>
      ExamCriterion(
        key: key,
        title: title,
        points: (json['points'] as num?)?.toDouble(),
        most: most.toDouble(),
        said: json['said'] as String?,
        better: json['better'] as String?,
      ),
    _ => null,
  };
}

/// What to practise now: [kind] says what [key] is the id of.
@immutable
class ExamNextStep {
  const ExamNextStep({
    required this.kind,
    required this.key,
    required this.line,
  });

  /// "grammar", "topic", "review" or "call".
  final String kind, key;

  /// German, one line.
  final String line;

  static ExamNextStep? fromJson(Object? json) => switch (json) {
    {
      'kind': final String kind,
      'key': final String key,
      'line': final String line,
    } =>
      ExamNextStep(kind: kind, key: key, line: line),
    _ => null,
  };
}
