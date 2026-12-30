import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../notebook/german_dates.dart';
import 'grammar_learner.dart';

/// What a learner has done of a rule, or of a group of rules together
/// (2026-12-25): whether they have been there at all, how many exercises they
/// did, and when last. The page of the rules says it on every row; how far a
/// rule has come is another thing (its ring).
@immutable
class RuleHistory {
  const RuleHistory({this.exercises = 0, this.last, bool met = false})
    : met = met || exercises > 0 || last != null;

  /// What [learner] has done of [rule], on its card, in a unit or in the
  /// review.
  factory RuleHistory.of(GrammarLearner? learner, String rule) {
    if (learner == null) return none;
    final practice = learner.practiceOf(rule), marks = learner.marksOf(rule);
    if (!practice.any && !marks.practised && marks.unnamed) return none;
    return RuleHistory(
      // (A card practised before 2026-12-21 has no count of its answers.)
      exercises: math.max(
        practice.answers,
        marks.right.length + marks.missed.length,
      ),
      last: learner.lastPractised(rule),
      met: true,
    );
  }

  /// The same of several rules together.
  factory RuleHistory.together(Iterable<RuleHistory> rules) => rules.fold(
    none,
    (all, rule) => RuleHistory(
      exercises: all.exercises + rule.exercises,
      last: switch ((all.last, rule.last)) {
        (final a?, final b?) => a.isAfter(b) ? a : b,
        (final a, final b) => a ?? b,
      },
      met: all.met || rule.met,
    ),
  );

  static const none = RuleHistory();

  /// They have been there.
  final bool met;

  /// Exercises answered; one asked again on another day counts again.
  final int exercises;

  /// When the last of them was; null: not known, or none yet.
  final DateTime? last;

  /// "8 Übungen gemacht, zuletzt gestern"; "Noch nicht geübt".
  String de({DateTime? now}) {
    final day = switch (last) {
      final last? => germanDay(last, now: now),
      null => null,
    };
    final done = exercises == 1 ? '1 Übung' : '$exercises Übungen';
    return switch ((met, exercises > 0, day)) {
      (false, _, _) => 'Noch nicht geübt',
      (_, true, final day?) => '$done gemacht, zuletzt $day',
      (_, true, null) => '$done gemacht',
      (_, false, final day?) => 'Zuletzt $day geübt',
      (_, false, null) => 'Schon geübt',
    };
  }

  /// "8 exercises done, last practised yesterday"; "Not practised yet".
  String en({DateTime? now}) {
    final day = switch (last) {
      final last? => englishDay(last, now: now),
      null => null,
    };
    final done = exercises == 1 ? '1 exercise' : '$exercises exercises';
    return switch ((met, exercises > 0, day)) {
      (false, _, _) => 'Not practised yet',
      // (A date is longer than "yesterday": in one line on a small phone.)
      (_, true, final day?) when day.startsWith('on ') =>
        '$done done, last $day',
      (_, true, final day?) => '$done done, last practised $day',
      (_, true, null) => '$done done',
      (_, false, final day?) => 'Last practised $day',
      (_, false, null) => 'Practised before',
    };
  }

  @override
  bool operator ==(Object other) =>
      other is RuleHistory &&
      other.met == met &&
      other.exercises == exercises &&
      other.last == last;

  @override
  int get hashCode => Object.hash(met, exercises, last);

  @override
  String toString() => 'RuleHistory($exercises, $last, met: $met)';
}
