import 'package:flutter/foundation.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/grammar/grammar_learner.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';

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
  PracticeMarks marksOf(String pattern) => PracticeMarks.fromState(
    cards[CourseStateRepository.grammarKey(pattern)]?.state,
  );

  @override
  DateTime? practisedAt(String pattern) =>
      cards[CourseStateRepository.grammarKey(pattern)]?.at;

  @override
  void answered(String pattern, String mark, {required bool right}) =>
      keepCards({
        CourseStateRepository.grammarKey(pattern): marksOf(pattern)
            .answered(mark, right: right)
            .toState(),
        ..._rule(pattern, right: right),
      });

  @override
  RulePractice practiceOf(String pattern) => RulePractice.fromState(
    cards[CourseStateRepository.ruleKey(pattern)]?.state,
  );

  @override
  void practisedRule(String pattern, {required bool right}) =>
      keepCards(_rule(pattern, right: right));

  Map<String, Map<String, dynamic>> _rule(
    String pattern, {
    required bool right,
  }) {
    final key = CourseStateRepository.ruleKey(pattern);
    return {
      key: practiceOf(pattern)
          .answered(
            right: right,
            today: PracticeDay.nameOf(
              now?.call() ?? DateTime(2026, 12, 17, 14),
            ),
          )
          .into(cards[key]?.state),
    };
  }

  @override
  void practisedNow(String pattern) => saveCards({
    CourseStateRepository.grammarKey(pattern): marksOf(pattern)
        .finished()
        .toState(),
  });
}
