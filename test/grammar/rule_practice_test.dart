// What is kept of a rule's practice (2026-12-21): a few numbers, small enough
// to send with the review's cards, and what they say.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/path.dart';
import 'package:german_tutor_mobile/grammar/rule_practice.dart';

RulePractice after(String answers, {String today = '2026-12-21'}) => [
  for (final a in answers.split('')) a == '1',
].fold(RulePractice.none, (p, right) => p.answered(right: right, today: today));

void main() {
  test('answers are counted, right and wrong, and the days of the right', () {
    var p = after('1101');
    expect((p.right, p.wrong, p.days, p.lately), (3, 1, 1, '1101'));
    p = p.answered(right: false, today: '2026-12-22');
    expect((p.days, p.day), (1, '2026-12-21')); // a wrong one is no such day
    p = p.answered(right: true, today: '2026-12-22');
    expect((p.days, p.day), (2, '2026-12-22'));
  });

  test('of the answers themselves only the last ten are kept', () {
    final p = after('0' * 5 + '1' * 12);
    expect((p.right, p.wrong), (12, 5));
    expect(p.lately, '1' * 10);
    // Years of practice stay a line of text.
    var long = RulePractice.none;
    for (var i = 0; i < 5000; i++) {
      long = long.answered(
        right: i.isEven,
        today: '20${10 + i ~/ 365}-01-${i % 28}',
      );
    }
    expect(jsonEncode(long.into(null)).length, lessThan(90));
  });

  test('it isn\'t going well after a wrong answer, or two of five', () {
    expect(after('').trouble, isFalse);
    expect(after('1111').trouble, isFalse);
    expect(after('10').trouble, isTrue);
    expect(after('101').trouble, isFalse);
    expect(after('10011').trouble, isTrue);
    expect(after('10011111').trouble, isFalse);
    expect(after('10011').slips, 2);
  });

  test('it is kept beside whatever else the card holds', () {
    final state = after('110').into({'due': '2026-12-25T00:00:00Z', 's': 3.1});
    expect(state['due'], '2026-12-25T00:00:00Z');
    expect(RulePractice.fromState(state), after('110'));
    expect(
      RulePractice.fromState(
        jsonDecode(jsonEncode(state)) as Map<String, dynamic>,
      ),
      after('110'),
    );
  });

  test('what can\'t be read is nothing, not a crash', () {
    for (final state in <Map<String, dynamic>?>[
      null,
      {},
      {'p': 7},
      {
        'p': {'r': 'x', 'w': -3, 'd': null, 'on': 5, 'l': '12a'},
      },
    ]) {
      expect(RulePractice.fromState(state), RulePractice.none);
    }
  });

  test('the path names each unit exercise\'s rule', () {
    final path = GrammarPath.fromJson({
      'version': 'abc',
      'exercises': {'baecker.gap.2': 'conjugation.ending', 'x': 3},
      'later': [1, 2],
    });
    expect(path.ruleOf('baecker.gap.2'), 'conjugation.ending');
    expect(path.ruleOf('x'), isNull);
    expect(path.ruleOf(null), isNull);
    expect(GrammarPath.fromJson(const {}).exercises, isEmpty);
  });
}
