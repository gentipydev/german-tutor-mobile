import 'package:flutter/foundation.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/grammar/grammar_learner.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_memory.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';

/// The learner's review cards, marks and days in memory, for the pages'
/// tests (the real one over a database: test/data/course_state_test.dart).
class FakeCourseState extends ChangeNotifier implements CourseStateRepository {
  FakeCourseState({
    this.owner = 'mia',
    Map<String, KeptCard> cards = const {},
    Map<String, PracticeDay> days = const {},
    this.words = const [],
    this.patterns = const [],
    this.now,
  }) : cards = {...cards},
       days = {...days};

  @override
  final String owner;
  final DateTime Function()? now;
  @override
  final Map<String, KeptCard> cards;
  @override
  final Map<String, PracticeDay> days;
  @override
  List<NotebookReviewWord> words;
  @override
  List<PracticePattern> patterns;

  /// How often it was asked of the backend, and sent.
  int refreshed = 0, sent = 0;

  @override
  bool get known => true;

  @override
  Future<void> warm() async {}

  @override
  Future<void> refresh() async => refreshed++;

  @override
  Future<void> keepCards(Map<String, Map<String, dynamic>> changed) async {
    for (final MapEntry(:key, :value) in changed.entries) {
      cards[key] = KeptCard(value, now?.call() ?? DateTime(2026, 12, 17, 14));
    }
    notifyListeners();
  }

  @override
  Future<void> sendKept() async => sent++;

  @override
  Future<void> saveCards(Map<String, Map<String, dynamic>> changed) async {
    await keepCards(changed);
    await sendKept();
  }

  @override
  Future<void> addPractice(String day, {int seconds = 0, int? live}) async {
    final was = days[day] ?? const PracticeDay();
    days[day] = PracticeDay(
      seconds: was.seconds + seconds,
      live: live ?? was.live,
    );
    notifyListeners();
  }

  @override
  OwnExample? ownExample(String pattern) {
    for (final p in patterns) {
      if (p.key == pattern && p.examples.isNotEmpty) {
        final e = p.examples.first;
        return (said: e.said, correct: e.correct);
      }
    }
    return null;
  }

  @override
  bool practised(String pattern) => marksOf(pattern).practised;

  @override
  PracticeMarks marksOf(String pattern) =>
      CourseStateRepository.marksIn(cards, pattern);

  @override
  DateTime? practisedAt(String pattern) => marksOf(pattern).finishedAt;

  @override
  void answered(String pattern, String mark, {required bool right}) =>
      keepCards({
        CourseStateRepository.grammarKey(pattern): marksOf(pattern)
            .answered(mark, right: right)
            .toState(),
        ..._rule(pattern, right: right),
      });

  @override
  RuleMemory memoryOf(String pattern) => RuleMemory.fromState(
    cards[CourseStateRepository.ruleKey(pattern)]?.state,
  );

  @override
  RulePractice practiceOf(String pattern) => memoryOf(pattern).practice;

  @override
  DateTime? lastPractised(String pattern) =>
      CourseStateRepository.lastIn(cards, pattern);

  @override
  void practisedRule(String pattern, {required bool right}) =>
      keepCards(_rule(pattern, right: right));

  DateTime get _now => now?.call() ?? DateTime(2026, 12, 17, 14);

  Map<String, Map<String, dynamic>> _rule(
    String pattern, {
    bool? right,
    Recall? how,
  }) {
    final key = CourseStateRepository.ruleKey(pattern);
    var memory = memoryOf(pattern);
    if (right != null) {
      memory = memory.answered(
        right: right,
        at: _now,
        today: PracticeDay.nameOf(_now),
      );
    }
    if (how != null) {
      memory = memory.recalled(how, at: _now, today: PracticeDay.nameOf(_now));
    }
    return {key: memory.into(cards[key]?.state)};
  }

  @override
  void practisedNow(String pattern, {Recall? how}) => saveCards({
    CourseStateRepository.grammarKey(pattern): marksOf(pattern)
        .finished(at: _now)
        .toState(),
    if (how != null) ..._rule(pattern, how: how),
  });

  @override
  void recalled(String pattern, String mark, Recall recall) => keepCards({
    CourseStateRepository.grammarKey(pattern): marksOf(pattern)
        .answered(mark, right: recall == Recall.knew)
        .toState(),
    ..._rule(pattern, right: recall == Recall.knew, how: recall),
  });
}
