import 'dart:convert';
import 'dart:io';

import 'package:german_tutor_mobile/grammar/grammar.dart';
import 'package:german_tutor_mobile/grammar/grammar_learner.dart';
import 'package:german_tutor_mobile/grammar/path.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart';

/// The set `grammar` as the backend serves it (written by the backend's
/// scripts/grammar_app_data.py).
Map<String, dynamic> grammarJson() =>
    jsonDecode(File('test/grammar/grammar.json').readAsStringSync())
        as Map<String, dynamic>;

GrammarSet fixtureGrammar() {
  final json = grammarJson();
  return GrammarSet.fromItems('${json['version']}', [
    for (final c in json['cards'] as List) c as Map<String, dynamic>,
  ]);
}

/// The set `grammar.v2` as the backend serves it: every card with its scene,
/// and practice for eight of them (the catalog's sample delivery; written by
/// the backend's `scripts/pieces.py app-data`).
Map<String, dynamic> stagesJson() =>
    jsonDecode(File('test/pieces/grammar_v2.json').readAsStringSync())
        as Map<String, dynamic>;

GrammarSet fixtureStages() {
  final json = stagesJson();
  return GrammarSet.fromItems('${json['version']}', [
    for (final c in json['cards'] as List) c as Map<String, dynamic>,
  ]);
}

/// The set `grammar.path` as the backend serves it (written by its
/// `scripts/pieces.py app-data`).
GrammarPath fixturePath() => GrammarPath.fromJson(
  jsonDecode(File('test/grammar/path.json').readAsStringSync())
      as Map<String, dynamic>,
);

/// A learner with these examples and marks, for tests.
class FakeGrammarLearner implements GrammarLearner {
  FakeGrammarLearner({
    this.own = const {},
    Set<String> done = const {},
    Map<String, PracticeMarks> marks = const {},
  }) : marks = {
         for (final key in done) key: const PracticeMarks(times: 1),
         ...marks,
       };

  final Map<String, OwnExample> own;

  /// What they have done of each card.
  final Map<String, PracticeMarks> marks;

  /// Every time a card was practised, in order.
  final practisedCards = <String>[];

  @override
  OwnExample? ownExample(String pattern) => own[pattern];

  /// Every answer, in order: the exercise's mark, and whether it was right.
  final answers = <(String, bool)>[];

  @override
  bool practised(String pattern) => marksOf(pattern).practised;

  @override
  PracticeMarks marksOf(String pattern) => marks[pattern] ?? PracticeMarks.none;

  @override
  void answered(String pattern, String mark, {required bool right}) {
    answers.add((mark, right));
    marks[pattern] = marksOf(pattern).answered(mark, right: right);
    practisedRule(pattern, right: right);
  }

  /// What they have practised of each rule.
  final practice = <String, RulePractice>{};

  /// Every answer that counted for a rule, in order.
  final rules = <(String, bool)>[];

  @override
  RulePractice practiceOf(String pattern) =>
      practice[pattern] ?? RulePractice.none;

  /// When they last practised a rule, where a test says so; else the day of
  /// its last right answer, or of its last round.
  final last = <String, DateTime>{};

  @override
  DateTime? lastPractised(String pattern) =>
      last[pattern] ??
      switch (practiceOf(pattern).day) {
        final day? => DateTime.parse(day),
        null => marksOf(pattern).finishedAt,
      };

  @override
  void practisedRule(String pattern, {required bool right}) {
    rules.add((pattern, right));
    practice[pattern] = practiceOf(pattern)
        .answered(right: right, today: today);
  }

  /// How each round went, as the card said it.
  final outcomes = <Recall?>[];

  @override
  void practisedNow(String pattern, {Recall? how}) {
    practisedCards.add(pattern);
    outcomes.add(how);
    marks[pattern] = marksOf(pattern).finished();
    if (how != null) _moves(pattern, how);
  }

  /// The day it is for them: a rule moves on one step a day.
  String today = '2026-12-17';

  void _moves(String pattern, Recall how) =>
      practice[pattern] = practiceOf(pattern).recalled(how, today: today);

  /// Every time the review asked a rule: with which exercise, and how it went.
  final recalls = <(String, String, Recall)>[];

  @override
  void recalled(String pattern, String mark, Recall recall) {
    recalls.add((pattern, mark, recall));
    final right = recall == Recall.knew;
    marks[pattern] = marksOf(pattern).answered(mark, right: right);
    practisedRule(pattern, right: right);
    _moves(pattern, recall);
  }
}
