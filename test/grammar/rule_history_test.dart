import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/course_state_repository.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/grammar/rule_groups.dart';
import 'package:german_tutor_mobile/grammar/rule_history.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';

import 'fake_grammar.dart';

/// What the page of the rules says a learner has done (2026-12-25), and the
/// short names of what is inside a group.
void main() {
  final now = DateTime(2026, 12, 25, 14);

  test('in words: never, once, often; today, days ago, on a date', () {
    for (final (history, de, en) in [
      (RuleHistory.none, 'Noch nicht geübt', 'Not practised yet'),
      (
        RuleHistory(exercises: 1, last: now),
        '1 Übung gemacht, zuletzt heute',
        '1 exercise done, last practised today',
      ),
      (
        RuleHistory(exercises: 8, last: DateTime(2026, 12, 24, 23, 59)),
        '8 Übungen gemacht, zuletzt gestern',
        '8 exercises done, last practised yesterday',
      ),
      (
        RuleHistory(exercises: 8, last: DateTime(2026, 12, 21)),
        '8 Übungen gemacht, zuletzt vor 4 Tagen',
        '8 exercises done, last practised 4 days ago',
      ),
      (
        RuleHistory(exercises: 124, last: DateTime(2026, 11, 12)),
        '124 Übungen gemacht, zuletzt am 12. November',
        '124 exercises done, last on 12 November',
      ),
      // Practised before the answers were counted.
      (
        RuleHistory(last: DateTime(2026, 12, 18)),
        'Zuletzt am 18. Dezember geübt',
        'Last practised on 18 December',
      ),
      (
        const RuleHistory(exercises: 3),
        '3 Übungen gemacht',
        '3 exercises done',
      ),
      (const RuleHistory(met: true), 'Schon geübt', 'Practised before'),
    ]) {
      expect((history.de(now: now), history.en(now: now)), (de, en));
    }
  });

  test('of a rule: what was answered anywhere, or the rounds on its card', () {
    final who =
        FakeGrammarLearner(
            marks: {
              'old': PracticeMarks(
                times: 2,
                finishedAt: DateTime(2026, 12, 18),
              ),
              'left': const PracticeMarks(right: {'a', 'b'}, missed: {'c'}),
            },
          )
          ..practice['unit'] = const RulePractice(right: 3, wrong: 2)
          ..last['unit'] = now;
    expect(RuleHistory.of(null, 'unit'), RuleHistory.none);
    expect(RuleHistory.of(who, 'never'), RuleHistory.none);
    expect(RuleHistory.of(who, 'unit'), RuleHistory(exercises: 5, last: now));
    expect(
      RuleHistory.of(who, 'old'),
      RuleHistory(last: DateTime(2026, 12, 18)),
    );
    // A round that was left early counts, too.
    expect(RuleHistory.of(who, 'left'), const RuleHistory(exercises: 3));
  });

  test('of rules together: all their exercises, and the latest day', () {
    final early = DateTime(2026, 12, 1), late = DateTime(2026, 12, 20);
    expect(RuleHistory.together(const []), RuleHistory.none);
    expect(
      RuleHistory.together([
        RuleHistory(exercises: 2, last: late),
        RuleHistory.none,
        RuleHistory(exercises: 4, last: early),
      ]),
      RuleHistory(exercises: 6, last: late),
    );
    expect(
      RuleHistory.together(const [RuleHistory(met: true), RuleHistory.none]),
      const RuleHistory(met: true),
    );
  });

  test('when last: the later of its two cards, a wrong answer as well', () {
    final round = DateTime.utc(2026, 12, 20),
        answer = DateTime.utc(2026, 12, 22);
    KeptCard card(DateTime at) => KeptCard(const {}, at);
    const rule = 'case.accusative';
    final g = CourseStateRepository.grammarKey(rule);
    final r = CourseStateRepository.ruleKey(rule);
    DateTime? last(Map<String, KeptCard> cards) =>
        CourseStateRepository.lastIn(cards, rule);
    expect(last(const {}), isNull);
    expect(last({g: card(round)}), round);
    expect(last({r: card(answer)}), answer);
    expect(last({g: card(round), r: card(answer)}), answer);
    expect(last({g: card(answer), r: card(round)}), answer);
  });

  test('every live rule has a short name in both languages, without a comma '
      'of its own; a rule the table doesn\'t know has its title', () {
    for (final rule in RuleGroup.known) {
      final de = RuleGroup.insideDe([(rule, '?')]);
      final en = RuleGroup.words.insideEn([(rule, '?')]).split(': ').last;
      for (final name in [de, en]) {
        expect(name, isNot(anyOf(contains(','), contains('?'), isEmpty)));
        expect(name.length, lessThanOrEqualTo(32), reason: rule);
      }
    }
    expect(
      RuleGroup.insideDe([('x.y', 'neu'), ('phrase.es_gibt', '')]),
      'Neu, es gibt',
    );
    expect(
      RuleGroup.verbs.insideEn([('conjugation.ending', ''), ('x.y', 'neu')]),
      'Verbs: endings, neu',
    );
  });
}
